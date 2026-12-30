// Reads one movement of moves.bin (written by Tools/exercise3d/pack.py): every bone stands relative to the one it hangs on.
const METRES = 4000, TURN = 4096;

export function read(bytes, bones, parents) {
  const length = new DataView(bytes).getUint32(0, true);
  const move = JSON.parse(new TextDecoder().decode(new Uint8Array(bytes, 4, length)));
  const raw = new Uint8Array(bytes, 4 + length), half = raw.length / 2, n = move.n;
  const order = [];
  while (order.length < bones.length) {
    parents.forEach((p, i) => { if (!order.includes(i) && (p < 0 || order.includes(p))) order.push(i); });
  }
  const own = new Int32Array(half);
  for (let at = 0; at < half; at++) {
    const z = raw[at] | raw[half + at] << 8, d = z >>> 1 ^ -(z & 1);
    own[at] = at % n ? own[at - 1] + d : d;
  }
  move.bones = bones;
  move.frames = Array.from({ length: n }, (_, f) => {
    const out = new Array(bones.length * 7);
    for (const i of order) {
      const v = k => own[(i * 7 + k) * n + f], o = i * 7, p = parents[i] * 7;
      let x = v(0) / METRES, y = v(1) / METRES, z = v(2) / METRES, a = v(3) / TURN, b = v(4) / TURN, c = v(5) / TURN, d = v(6) / TURN;
      const size = Math.hypot(a, b, c, d);
      a /= size; b /= size; c /= size; d /= size;
      if (p >= 0) {
        const [px, py, pz, qx, qy, qz, qw] = out.slice(p, p + 7);
        const tx = 2 * (qy * z - qz * y), ty = 2 * (qz * x - qx * z), tz = 2 * (qx * y - qy * x);
        [x, y, z] = [px + x + qw * tx + qy * tz - qz * ty, py + y + qw * ty + qz * tx - qx * tz, pz + z + qw * tz + qx * ty - qy * tx];
        [a, b, c, d] = [qw * a + qx * d + qy * c - qz * b, qw * b - qx * c + qy * d + qz * a,
                        qw * c + qx * b - qy * a + qz * d, qw * d - qx * a - qy * b - qz * c];
      }
      [x, y, z, a, b, c, d].forEach((value, k) => { out[o + k] = value; });
    }
    return out;
  });
  return move;
}
