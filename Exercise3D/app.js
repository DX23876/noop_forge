// The turnable exercise figure. The app opens index.html#<animation>?<options>, everything is read from the app itself.
import { THREE, decode, studio, Figure } from './viewer.js';
import { OrbitControls } from './orbit.js';

const tell = (kind, detail) => window.webkit?.messageHandlers?.forge3d?.postMessage({ kind, detail: String(detail ?? '') });
const options = new URLSearchParams(location.hash.slice(1));
const free = options.get('free') === '1';
let playing = options.get('play') !== '0';

const unzip = async name => {
  const answer = await fetch(name);
  if (!answer.ok) throw new Error(`${name}: ${answer.status}`);
  return new Response(answer.body.pipeThrough(new DecompressionStream('gzip'))).arrayBuffer();
};

try {
  const [header, figureBytes, moveBytes] = await Promise.all([
    fetch('figure.json').then(a => a.json()), unzip('figure.bin.gz'), unzip(`moves/${options.get('move')}.gz`),
  ]);
  const renderer = new THREE.WebGLRenderer({ antialias: true });
  renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  document.body.append(renderer.domElement);

  const scene = studio(renderer), figure = new Figure(decode(header, figureBytes), header);
  scene.add(figure.group);
  figure.detail.value = 1;
  const camera = new THREE.PerspectiveCamera(30, 1, .05, 40), orbit = new OrbitControls(camera, renderer.domElement);
  Object.assign(orbit, { enableDamping: true, enablePan: false, enableZoom: free, minDistance: .35, maxDistance: 9, maxPolarAngle: 1.62 });
  // Beside text a sideways drag turns the figure and an upward drag still scrolls the page.
  if (!free) renderer.domElement.style.touchAction = 'pan-y';

  const { bones, rest } = await fetch('bones.json').then(a => a.json());
  const view = new DataView(moveBytes), length = view.getUint32(0, true);
  const exercise = JSON.parse(new TextDecoder().decode(new Uint8Array(moveBytes, 4, length)));
  const numbers = new Int16Array(moveBytes.slice(4 + length)), width = bones.length * 7;
  exercise.bones = bones;
  exercise.frames = Array.from({ length: exercise.n }, (_, i) =>
    Array.from({ length: width }, (_, k) => numbers[i * width + k] / (k % 7 < 3 ? 8000 : 32000)));
  figure.load(exercise);

  const box = new THREE.Box3(), point = new THREE.Vector3();
  for (const at of [0, .25, .5, .75]) {
    figure.pose(at);
    figure.group.updateMatrixWorld(true);
    figure.bones.forEach((bone, i) => { for (const p of rest[i]) box.expandByPoint(bone.localToWorld(point.fromArray(p))); });
  }
  box.expandByScalar(.03);

  let time = 0, last = 0, still = 0;
  const wake = () => { still = 0; };
  function look() {
    if (!free) Object.assign(orbit, { minPolarAngle: 0, maxPolarAngle: 1.62 });
    const [x, y, z] = exercise.cam, aim = exercise.aim ?? .7, shift = exercise.ay || 0;
    if (Math.hypot(x, y - aim, z) < 2.2) { orbit.target.set(0, aim, -shift); camera.position.set(x, y, z - shift); }
    else {
      const centre = box.getCenter(new THREE.Vector3()), radius = box.getSize(new THREE.Vector3()).length() / 2;
      const away = new THREE.Vector3(x, y - aim, z).normalize(), half = Math.tan(camera.fov * Math.PI / 360);
      orbit.target.copy(centre);
      camera.position.copy(centre).addScaledVector(away, radius / half / Math.min(1, camera.aspect) * .98 + .1);
    }
    orbit.update();
    // The first moments of a scroll arrive here as a drag too, they must not tilt the figure.
    if (!free) orbit.minPolarAngle = orbit.maxPolarAngle = orbit.getPolarAngle();
    wake();
  }
  function size() {
    if (!innerWidth || !innerHeight) return;
    renderer.setSize(innerWidth, innerHeight);
    camera.aspect = innerWidth / innerHeight;
    camera.updateProjectionMatrix();
    look();
  }
  addEventListener('resize', size);
  orbit.addEventListener('change', wake);
  size();

  // A phone that cannot keep up gets a coarser picture first and loses the shadow last.
  let sum = 0, count = 0, step = 0;
  const pace = gap => {
    if (gap > 400 || step > 2) return;
    sum += gap;
    if (++count < 45) return;
    if (sum / count > 40) {
      step += 1;
      renderer.setPixelRatio(step === 1 ? Math.min(devicePixelRatio, 1.5) : 1);
      if (step === 3) {
        renderer.shadowMap.enabled = false;
        scene.traverse(o => { for (const m of [o.material ?? []].flat()) m.needsUpdate = true; });
      }
    }
    tell('pace', `${(1000 * count / sum).toFixed(0)} fps, step ${step}`);
    sum = count = 0;
  };

  window.forge = { play: on => { playing = on; wake(); }, reset: look };
  let first = true;
  renderer.setAnimationLoop(now => {
    const gap = now - last;
    last = now;
    orbit.update();
    // A resting picture is not drawn again.
    if (!playing && ++still > 3) return;
    if (playing) { pace(gap); time += Math.min(.1, gap / 1000) / (exercise.dur || 3.4); }
    figure.pose(time);
    renderer.render(scene, camera);
    if (first) { first = false; tell('ready'); }
  });
} catch (error) {
  tell('failed', error);
}
