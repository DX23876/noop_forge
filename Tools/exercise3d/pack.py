"""How a movement is stored in Exercise3D/moves.bin: every bone relative to the one it hangs on, as differences from picture to
picture, low bytes first, then the high bytes. Exercise3D/moves.js reads it back."""
import gzip, json, struct
import numpy as np

METRES, TURN, STILL = 4000, 4096, 1

def parents(bones):
    at = {b: i for i, b in enumerate(bones)}
    def up(b):
        if b == "sp0": return None
        if b == "head": return "sp5"
        side = b[-1]
        for a, p in (("gird", "sp5"), ("arm0", "gird"+side), ("fore0", "arm2"+side), ("hand", "fore8"+side), ("thigh", "sp0"),
                     ("shin", "thigh"+side), ("foot", "shin"+side), ("toe", "foot"+side)):
            if b.startswith(a): return p
        if b.startswith("sp"): return f"sp{int(b[2:])-1}"
        return f"{b[:-2]}{int(b[-2])-1}{side}"
    return [-1 if up(b) is None else at[up(b)] for b in bones]

def mul(a, b):
    ax, ay, az, aw = np.moveaxis(a, -1, 0); bx, by, bz, bw = np.moveaxis(b, -1, 0)
    return np.stack([aw*bx+ax*bw+ay*bz-az*by, aw*by-ax*bz+ay*bw+az*bx, aw*bz+ax*by-ay*bx+az*bw, aw*bw-ax*bx-ay*by-az*bz], -1)
def turn(q, v):
    u, w = q[..., :3], q[..., 3:]
    t = 2*np.cross(u, v); return v + w*t + np.cross(u, t)
def conj(q): return q*np.array([-1, -1, -1, 1])

def order(par):
    out = []
    while len(out) < len(par):
        out += [i for i, p in enumerate(par) if i not in out and (p < 0 or p in out)]
    return out

def encode(frames, par):
    """frames [n, bones, 7]; each bone against its already rounded parent, so that errors do not add up."""
    n, k, _ = frames.shape; p, q = frames[..., :3], frames[..., 3:]; q = q/np.linalg.norm(q, axis=-1, keepdims=True)
    P, Q = np.zeros_like(p), np.zeros_like(q); out = np.zeros((n, k, 7), np.int32)
    for i in order(par):
        if par[i] < 0: lp, lq = p[:, i], q[:, i]
        else: c = conj(Q[:, par[i]]); lp, lq = turn(c, p[:, i]-P[:, par[i]]), mul(c, q[:, i])
        s = np.ones(n)
        s[0] = -1 if lq[0, 3] < 0 else 1
        for f in range(1, n): s[f] = s[f-1]*(-1 if (lq[f]@lq[f-1]) < 0 else 1)
        lq = lq*s[:, None]
        out[:, i, :3], out[:, i, 3:] = np.rint(lp*METRES), np.rint(lq*TURN)
        # A joint that does not move wavers by a rounding step; still it costs nothing.
        for c in range(7):
            if np.ptp(out[:, i, c]) <= STILL: out[:, i, c] = np.rint(np.median(out[:, i, c]))
        a, b = out[:, i, :3]/METRES, out[:, i, 3:]/TURN; b = b/np.linalg.norm(b, axis=-1, keepdims=True)
        P[:, i], Q[:, i] = (a, b) if par[i] < 0 else (P[:, par[i]]+turn(Q[:, par[i]], a), mul(Q[:, par[i]], b))
    d = np.concatenate([out[:1], np.diff(out, axis=0)]).transpose(1, 2, 0).reshape(-1)
    assert abs(d).max() < 32767
    raw = ((d << 1) ^ (d >> 31)).astype("<u2").tobytes()
    return raw[0::2]+raw[1::2], P, Q


def pack(data, bones):
    """The library's gzip of whole-body numbers as the app's gzip, and the largest error in metres and radians."""
    data = gzip.decompress(data)
    length = struct.unpack_from("<I", data)[0]
    head = data[4:4 + length]
    n = json.loads(head)["n"]
    frames = np.frombuffer(data[4 + length:], "<i2").reshape(n, len(bones), 7) / np.array([8000] * 3 + [32000] * 4)
    raw, places, turns = encode(frames, parents(bones))
    size = np.linalg.norm(frames[..., 3:], axis=-1, keepdims=True)
    same = np.clip(np.abs((turns * frames[..., 3:] / size).sum(-1)), 0, 1)
    errors = np.linalg.norm(places - frames[..., :3], axis=-1).max(), (2 * np.arccos(same)).max()
    return gzip.compress(struct.pack("<I", length) + head + raw, 9, mtime=0), errors
