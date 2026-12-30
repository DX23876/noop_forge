// The turnable exercise figure. The app keeps this page open and asks for one exercise after the other with
// forge.show(<animation>, <free>), so the figure itself is read and prepared only once.
import { THREE, decode, studio, Figure } from './viewer.js';
import { OrbitControls } from './orbit.js';
import { read } from './moves.js';

const tell = (kind, detail) => {
  const text = String(detail ?? '');
  window.webkit?.messageHandlers?.forge3d?.postMessage({ kind, detail: text });
  window.forge3dAndroid?.post(kind, text);
};
const started = performance.now();

const unzip = async name => {
  const answer = await fetch(name);
  if (!answer.ok) throw new Error(`${name}: ${answer.status}`);
  return new Response(answer.body.pipeThrough(new DecompressionStream('gzip'))).arrayBuffer();
};

try {
  const [header, figureBytes, { bones, parents, rest }, index, places] = await Promise.all([
    fetch('figure.json').then(a => a.json()), unzip('figure.bin.gz'), fetch('bones.json').then(a => a.json()),
    fetch('index.json').then(a => a.json()), fetch('moves.json').then(a => a.json()),
  ]);
  const renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
  renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  document.body.append(renderer.domElement);

  const scene = studio(renderer), figure = new Figure(decode(header, figureBytes), header);
  scene.add(figure.group);
  const camera = new THREE.PerspectiveCamera(30, 1, .05, 40), orbit = new OrbitControls(camera, renderer.domElement);
  Object.assign(orbit, { enableDamping: true, enablePan: false, minDistance: .35, maxDistance: 9, maxPolarAngle: 1.62 });

  const box = new THREE.Box3(), point = new THREE.Vector3();
  // Weights in the hands reach further than the body: their corners, which must stay in the picture as well.
  const HELD = new Set(['bar', 'ez', 'hbar', 'db', 'kb']);
  let held = [];
  let exercise = null, free = false, playing = false, awake = true, wanted = 0, fresh = false;
  let time = 0, last = 0, drawn = 0, still = 0, touched = 0;
  const wake = () => { still = 0; };

  // All movements lie in one file; it is read once, each movement only when it is asked for.
  let packed = null;
  const movement = async name => {
    const place = places[name];
    if (!place) throw new Error(`${name}: no movement`);
    packed ??= fetch('moves.bin').then(answer => { if (!answer.ok) throw new Error(`moves.bin: ${answer.status}`); return answer.arrayBuffer(); });
    let bytes;
    try { bytes = await packed; } catch (error) { packed = null; throw error; }
    const part = new Response(bytes.slice(place[0], place[0] + place[1])).body.pipeThrough(new DecompressionStream('gzip'));
    return read(await new Response(part).arrayBuffer(), bones, parents);
  };

  function look() {
    if (!exercise || !innerWidth || !innerHeight) return;
    Object.assign(orbit, { minPolarAngle: 0, maxPolarAngle: 1.62 });
    const [x, y, z] = exercise.cam, aim = exercise.aim ?? .7, shift = exercise.ay || 0;
    if (Math.hypot(x, y - aim, z) < 2.2) { orbit.target.set(0, aim, -shift); camera.position.set(x, y, z - shift); }
    else {
      const centre = box.getCenter(new THREE.Vector3()), radius = box.getSize(new THREE.Vector3()).length() / 2;
      const away = new THREE.Vector3(x, y - aim, z).normalize(), half = Math.tan(camera.fov * Math.PI / 360);
      orbit.target.copy(centre);
      const right = new THREE.Vector3(0, 1, 0).cross(away).normalize(), up = away.clone().cross(right);
      let distance = radius / half / Math.min(1, camera.aspect) * .98 + .1;
      for (const corner of held) {
        point.copy(corner).sub(centre);
        distance = Math.max(distance, point.dot(away) + 1.04 * Math.max(Math.abs(point.dot(up)), Math.abs(point.dot(right)) / camera.aspect) / half);
      }
      camera.position.copy(centre).addScaledVector(away, distance);
    }
    orbit.update();
    // The first moments of a scroll arrive here as a drag too, they must not tilt the figure beside text.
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
  for (const kind of ['pointerdown', 'pointermove']) renderer.domElement.addEventListener(kind, () => { touched = performance.now(); });
  size();

  async function show(name, isFree) {
    const mine = ++wanted;
    try {
      if (exercise?.name3d !== name) {
        const move = await movement(name);
        if (mine !== wanted) return;
        figure.load(move);
        move.name3d = name;
        exercise = move;
        time = 0;
        box.makeEmpty();
        held = [];
        for (const at of [0, .25, .5, .75]) {
          figure.pose(at);
          figure.group.updateMatrixWorld(true);
          figure.bones.forEach((bone, i) => { for (const p of rest[i]) box.expandByPoint(bone.localToWorld(point.fromArray(p))); });
          for (const [part, group] of figure.dyn) {
            if (HELD.has(part.t)) group.traverse(mesh => {
              if (!mesh.geometry) return;
              mesh.geometry.computeBoundingBox();
              const { min, max } = mesh.geometry.boundingBox;
              for (const x of [min.x, max.x]) for (const y of [min.y, max.y]) for (const z of [min.z, max.z]) held.push(mesh.localToWorld(new THREE.Vector3(x, y, z)));
            });
          }
        }
        box.expandByScalar(.03);
      }
      free = isFree;
      orbit.enableZoom = free;
      renderer.domElement.style.touchAction = free ? 'none' : 'pan-y';
      look();
      fresh = true;
    } catch (error) { tell('failed', error); }
  }

  // A phone that cannot keep up gets a coarser picture, at most twice and then for good: every change of the
  // picture size is a hitch of its own.
  let sum = 0, count = 0, worst = 0, step = 0;
  const pace = gap => {
    if (gap > 400) return;
    sum += gap;
    worst = Math.max(worst, gap);
    if (++count < 90) return;
    tell('pace', `${(1000 * count / sum).toFixed(0)} fps, longest ${worst.toFixed(0)} ms, step ${step}`);
    if (sum / count > 24 && step < 2) {
      step += 1;
      renderer.setPixelRatio(Math.min(devicePixelRatio, step === 1 ? 1.6 : 1.25));
    }
    sum = count = worst = 0;
  };

  function frame(now) {
    const gap = now - last;
    last = now;
    if (!exercise) return;
    orbit.update();
    // A resting picture is not drawn again.
    if (!playing && !fresh && ++still > 3) return;
    // Beside text half the pictures are enough and cost half the battery; a finger on the figure gets all of them.
    const calm = !free && now - touched > 1500;
    if (calm && !fresh && now - drawn < 25) return;
    if (playing) {
      if (!calm && !fresh) pace(gap);
      time += Math.min(.1, (now - drawn) / 1000) / (exercise.dur || 3.4);
    }
    drawn = now;
    figure.pose(time);
    renderer.render(scene, camera);
    if (fresh) { fresh = false; tell('shown', exercise.name3d); }
  }

  window.forge = {
    show, reset: look,
    play: on => { playing = on; wake(); },
    // Out of sight nothing runs at all.
    sleep: on => {
      if (awake === !on) return;
      awake = !on;
      last = drawn = performance.now();
      wake();
      renderer.setAnimationLoop(awake ? frame : null);
    },
  };
  // The figure is drawn once out of sight: what the graphics chip has to prepare for it is then done before
  // the first exercise is on the screen.
  figure.load(await movement(Object.values(index)[0]));
  figure.pose(0);
  renderer.render(scene, camera);
  renderer.setAnimationLoop(frame);
  tell('ready', `${(performance.now() - started).toFixed(0)} ms`);
} catch (error) {
  tell('failed', error);
}
