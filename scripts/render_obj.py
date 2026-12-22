"""Rendu de contrôle d'un OBJ : rasterisation simple avec z-buffer (numpy + PIL)."""
import sys
import numpy as np
from PIL import Image, ImageDraw


def load(path):
    vs, fs = [], []
    with open(path) as fh:
        for line in fh:
            if line.startswith("v "):
                vs.append([float(x) for x in line.split()[1:4]])
            elif line.startswith("f "):
                fs.append([int(p.split("/")[0]) - 1 for p in line.split()[1:4]])
    return np.array(vs), np.array(fs)


def rot(yaw, pitch):
    cy, sy, cp, sp = np.cos(yaw), np.sin(yaw), np.cos(pitch), np.sin(pitch)
    ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    rx = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]])
    return rx @ ry


def render(vs, fs, yaw, pitch, size=700):
    v = (vs - (vs.max(0) + vs.min(0)) / 2) @ rot(yaw, pitch).T
    scale = (size * 0.44) / np.abs(v[:, :2]).max()
    px = v[:, 0] * scale + size / 2
    py = -v[:, 1] * scale + size / 2
    pz = v[:, 2]
    tri = v[fs]
    n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    n[n[:, 2] < 0] *= -1  # éclairage des deux faces
    light = np.array([0.35, 0.55, 0.76])
    shade = 0.22 + 0.78 * np.clip(n @ light, 0, 1)
    img = np.full((size, size, 3), (24, 27, 31), np.float32)
    zb = np.full((size, size), -1e9, np.float32)
    base = np.array([196, 168, 140], np.float32)
    for i, (a, b, c) in enumerate(fs):
        xs, ys, zs = px[[a, b, c]], py[[a, b, c]], pz[[a, b, c]]
        x0, x1 = int(max(xs.min(), 0)), int(min(xs.max() + 1, size - 1))
        y0, y1 = int(max(ys.min(), 0)), int(min(ys.max() + 1, size - 1))
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        d = (ys[1] - ys[2]) * (xs[0] - xs[2]) + (xs[2] - xs[1]) * (ys[0] - ys[2])
        if abs(d) < 1e-9:
            continue
        w0 = ((ys[1] - ys[2]) * (gx - xs[2]) + (xs[2] - xs[1]) * (gy - ys[2])) / d
        w1 = ((ys[2] - ys[0]) * (gx - xs[2]) + (xs[0] - xs[2]) * (gy - ys[2])) / d
        w2 = 1 - w0 - w1
        z = w0 * zs[0] + w1 * zs[1] + w2 * zs[2]
        sub = zb[y0:y1 + 1, x0:x1 + 1]
        m = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02) & (z > sub)
        sub[m] = z[m]
        img[y0:y1 + 1, x0:x1 + 1][m] = base * shade[i]
    return Image.fromarray(img.clip(0, 255).astype(np.uint8))


def main():
    path, out, title = sys.argv[1], sys.argv[2], sys.argv[3]
    vs, fs = load(path)
    views = [("profil", np.pi / 2, 0.0), ("trois quarts", 0.7, 0.35), ("dessus", np.pi / 2, np.pi / 2)]
    size = 700
    sheet = Image.new("RGB", (size * 3, size + 60), (24, 27, 31))
    draw = ImageDraw.Draw(sheet)
    for k, (name, yaw, pitch) in enumerate(views):
        sheet.paste(render(vs, fs, yaw, pitch, size), (k * size, 60))
        draw.text((k * size + 16, 36), name, fill=(170, 175, 180))
    draw.text((16, 10), f"{title}  -  {len(vs)} sommets, {len(fs)} triangles", fill=(235, 235, 235))
    sheet.save(out)
    print(out, len(vs), len(fs))


main()
