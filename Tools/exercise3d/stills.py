"""Draws the small picture of every movement for the lists: python3 Tools/exercise3d/stills.py
Opens the app's own page in Chrome without a window, takes one picture of each movement and writes
Exercise3D/stills/<movement>.webp. Run it after export.py. Needs Google Chrome and Pillow."""
import http.server
import io
import json
import pathlib
import shutil
import subprocess
import sys
import tempfile
import threading

from PIL import Image, ImageChops

FOLDER = pathlib.Path(__file__).resolve().parents[2] / "Exercise3D"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
FLOOR, SIDE, MOMENT = (233, 234, 236), 192, .42

DRAW = """
  const names = Object.keys(places);
  window.stills = async () => {
    renderer.setAnimationLoop(null);
    for (const name of names) {
      await window.forge.show(name, true);
      figure.pose(%s);
      renderer.render(scene, camera);
      const picture = await new Promise(done => renderer.domElement.toBlob(done, 'image/png'));
      await fetch('still/' + name, { method: 'POST', body: picture });
    }
    await fetch('done', { method: 'POST', body: '' });
  };
  window.stills().catch(error => fetch('done', { method: 'POST', body: String(error) }));
""" % MOMENT


def tight(picture):
    """The square round figure and equipment; the pale shadow on the floor does not count."""
    picture = picture.convert("RGB")
    apart = ImageChops.difference(picture, Image.new("RGB", picture.size, FLOOR)).convert("L").point(lambda v: 255 if v > 48 else 0)
    left, top, right, bottom = apart.getbbox() or (0, 0, *picture.size)
    half = max(right - left, bottom - top) * .53
    x, y = (left + right) / 2, (top + bottom) / 2
    square = Image.new("RGB", (round(2 * half),) * 2, FLOOR)
    square.paste(picture, (round(half - x), round(half - y)))
    return square.resize((SIDE, SIDE), Image.LANCZOS)


def main():
    target = FOLDER / "stills"
    names = set(json.loads((FOLDER / "moves.json").read_text()))
    finished, trouble, made = threading.Event(), [], {}
    script = (FOLDER / "app.js").read_text()
    end = "  tell('ready',"
    assert script.count(end) == 1
    script = script.replace(end, DRAW + end)

    class Page(http.server.SimpleHTTPRequestHandler):
        def __init__(self, *a):
            super().__init__(*a, directory=str(FOLDER))

        def do_GET(self):
            if self.path != "/app.js":
                return super().do_GET()
            data = script.encode()
            self.send_response(200)
            self.send_header("Content-Type", "text/javascript")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def do_POST(self):
            data = self.rfile.read(int(self.headers.get("Content-Length") or 0))
            name = self.path.rsplit("/", 1)[-1]
            if name == "done":
                trouble.extend([data.decode()] if data else [])
                finished.set()
            elif name in names:
                made[name] = tight(Image.open(io.BytesIO(data)))
            self.send_response(200)
            self.send_header("Content-Length", "0")
            self.end_headers()

        def log_message(self, *a):
            pass

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Page)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as profile:
        chrome = subprocess.Popen([CHROME, "--headless=new", f"--user-data-dir={profile}", "--no-first-run", "--use-angle=metal",
                                   "--force-device-scale-factor=1", "--window-size=640,727", "--remote-debugging-port=0",
                                   f"http://127.0.0.1:{server.server_port}/index.html"],
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        ended = finished.wait(1200)
        chrome.terminate()
        chrome.wait()
    if trouble or not ended or set(made) != names:
        sys.exit(f"stopped after {len(made)} of {len(names)}: {trouble}")
    shutil.rmtree(target, ignore_errors=True)
    target.mkdir()
    for name, picture in made.items():
        picture.save(target / f"{name}.webp", quality=78, method=6)
    size = sum(p.stat().st_size for p in target.iterdir())
    print(f"{len(made)} pictures, {size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
