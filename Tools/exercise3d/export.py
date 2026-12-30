"""Copies the turnable figure and chosen animations from the animation kit into Exercise3D/.

usage: python3 Tools/exercise3d/export.py <kit folder> <library page> [exercise number ...]   (no numbers: every exercise)
The kit itself is not part of the repository."""
import base64, gzip, json, os, re, shutil, sys

import pack

HERE = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(HERE, "Exercise3D")
CATALOG = os.path.join(HERE, "Packages/StrandTraining/Sources/StrandTraining/Resources/exercise-catalog.json")


def constant(page, name):
    return json.JSONDecoder().raw_decode(page[page.index(name + "=") + len(name) + 1:])[0]


def main(kit, page_path, wanted):
    page = open(page_path).read()
    rows, moves = constant(page, ",ROWS"), constant(page, ",DATA")
    by_title = {row[0].lower(): row[1] for row in rows if not row[6]}
    shutil.rmtree(os.path.join(OUT, "moves"), ignore_errors=True)
    index, places, body, worst, bones = {}, {}, bytearray(), (0, 0), constant(page, ",BONES")
    for exercise in json.load(open(CATALOG))["exercises"]:
        if wanted and exercise["sourceId"] not in wanted:
            continue
        move = by_title.get(exercise["title"].lower())
        if move is None or move not in moves or not exercise.get("mediaId"):
            print("no animation:", exercise["sourceId"], exercise["title"])
            continue
        index[exercise["mediaId"]] = move
        if move in places:
            continue
        packed, errors = pack.pack(base64.b64decode(moves[move]), bones)
        worst = tuple(max(a, b) for a, b in zip(worst, errors))
        places[move] = [len(body), len(packed)]
        body += packed
    with open(os.path.join(OUT, "moves.bin"), "wb") as f:
        f.write(body)
    json.dump(places, open(os.path.join(OUT, "moves.json"), "w"), separators=(",", ":"), sort_keys=True)
    print(f"largest error {worst[0] * 1000:.2f} mm, {worst[1] * 57.2958:.2f} degrees")
    json.dump(index, open(os.path.join(OUT, "index.json"), "w"), indent=1, sort_keys=True)
    json.dump({"bones": bones, "parents": pack.parents(bones), "rest": constant(page, "const REST")}, open(os.path.join(OUT, "bones.json"), "w"))
    shutil.copy(os.path.join(kit, "figure.json"), OUT)
    with open(os.path.join(OUT, "figure.bin.gz"), "wb") as f:
        f.write(gzip.compress(open(os.path.join(kit, "figure.bin"), "rb").read(), 9, mtime=0))
    for source, target in (("lib/three.module.js", "three.js"), ("lib/RoomEnvironment.js", "RoomEnvironment.js"),
                           ("lib/OrbitControls.js", "orbit.js"), ("viewer.js", "viewer.js")):
        text = open(os.path.join(kit, source)).read()
        text = text.replace("three/addons/environments/RoomEnvironment.js", "./RoomEnvironment.js")
        text = re.sub(r"from\s*'three'", "from './three.js'", text)
        open(os.path.join(OUT, target), "w").write(text)
    size = sum(os.path.getsize(os.path.join(d, f)) for d, _, names in os.walk(OUT) for f in names)
    print(len(index), "exercises,", round(size / 1e6, 1), "MB")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], set(sys.argv[3:]))
