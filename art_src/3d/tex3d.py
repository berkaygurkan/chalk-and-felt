# Procedural texture generation (numpy) -> PNG via bpy images. Run inside Blender.
import bpy, numpy as np, os
TEX = os.path.join(os.path.dirname(os.path.abspath(__file__)), "tex")
os.makedirs(TEX, exist_ok=True)

def save_png(name, arr, srgb=True):
    h, w = arr.shape[:2]
    a = np.ones((h, w, 4), dtype=np.float32)
    a[..., :arr.shape[2]] = arr
    img = bpy.data.images.new(name, w, h, alpha=False)
    img.filepath_raw = os.path.join(TEX, name + ".png")
    img.file_format = 'PNG'
    img.colorspace_settings.name = 'sRGB' if srgb else 'Non-Color'
    img.pixels.foreach_set(np.ascontiguousarray(a[::-1]).reshape(-1))
    img.update()
    img.save()
    return img

def srgb_hex(h):
    h = h.lstrip('#'); return np.array([int(h[i:i+2], 16) / 255 for i in (0, 2, 4)], dtype=np.float32)

def tile_noise(N, rng, octaves=((2, .5), (4, .3), (8, .2))):
    y, x = np.mgrid[0:N, 0:N] / N
    out = np.zeros((N, N), dtype=np.float32)
    for f, a in octaves:
        for _ in range(3):
            kx, ky = rng.integers(-f, f + 1, 2); ph = rng.random() * 6.283
            out += a * np.sin(2 * np.pi * (kx * x + ky * y) + ph) / 3
    return out

def cloth_textures(N=1024, cells=48, base="#1f7a4a", suffix=""):
    rng = np.random.default_rng(7)
    y, x = np.mgrid[0:N, 0:N]
    cs = N / cells
    i = (x // cs).astype(int); j = (y // cs).astype(int)
    fx = (x % cs) / cs; fy = (y % cs) / cs
    warp = np.sin(np.pi * fx) ** 0.8
    weft = np.sin(np.pi * fy) ** 0.8
    par = ((i + j) % 2) == 0
    h = np.where(par, 0.35 + 0.65 * warp, 0.35 + 0.65 * weft).astype(np.float32)
    cell_var = rng.normal(0, 0.035, (cells, cells)).astype(np.float32)[j % cells, i % cells]
    fib = rng.normal(0, 0.03, (N, N)).astype(np.float32)
    # tileable fine fiber blur
    fib = (fib + np.roll(fib, 1, 0) + np.roll(fib, 1, 1)) / 3
    big = tile_noise(N, rng) * 0.05
    shade = 0.82 + 0.18 * h + cell_var + fib * 0.6 + big
    col = srgb_hex(base)[None, None, :] * shade[..., None]
    col = np.clip(col, 0, 1)
    alb = save_png("cloth_albedo"+suffix, col)
    # normal map from height
    hh = h + fib * 0.5
    gx = (np.roll(hh, -1, 1) - np.roll(hh, 1, 1)) * 1.6
    gy = (np.roll(hh, -1, 0) - np.roll(hh, 1, 0)) * 1.6
    n = np.stack([-gx, gy, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    nm = save_png("cloth_normal"+suffix, n * 0.5 + 0.5, srgb=False)
    return alb, nm

def wood_texture(name, dark, light, N=1024, rings=16, seed=3, fine=0.5):
    """Straight-grain dark mahogany. Grain runs along U (x of image); variation mostly per row (v), tiny warp."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:N, 0:N] / N
    warp = tile_noise(N, rng, ((1, .6), (2, .5), (3, .35), (5, .15))) * 0.04
    def rowsmooth(sm):
        r = rng.random(N).astype(np.float32)
        for _ in range(sm): r = (np.roll(r, 1) + r + np.roll(r, -1)) / 3
        return (r - r.mean()) / (r.std() + 1e-6)
    lines = 0.5 * rowsmooth(1) + 0.35 * rowsmooth(3) + 0.15 * rowsmooth(12)
    yi = ((y + warp * 0.05) * N).astype(int) % N
    g = lines[yi]
    umod = 0.5 + 0.5 * np.sin(2 * np.pi * (2 * x + 7 * y + 3 * warp))
    g = g * (0.75 + 0.25 * umod)
    fig = np.exp(-((((y * 3 + warp) % 1.0) - 0.5) ** 2) / 0.02) * (0.5 + 0.5 * np.sin(2 * np.pi * (x + 0.3)))
    t = np.clip(0.4 + 0.15 * g + 0.06 * fig, 0, 1)
    d = srgb_hex(dark); l = srgb_hex(light)
    col = d[None, None, :] * (1 - t[..., None]) + l[None, None, :] * t[..., None]
    return save_png(name, np.clip(col, 0, 1))

def leather_texture(N=256, suffix=""):
    rng = np.random.default_rng(11)
    y, x = np.mgrid[0:N, 0:N] / N
    nz = rng.normal(0, 1, (N, N)).astype(np.float32)
    nz = (nz + np.roll(nz, 1, 0) + np.roll(nz, 1, 1)) / 3
    # v = 1 at top of liner (lighter), 0 at the bottom (nearly black)
    v = 1 - y  # image row 0 is bottom in Blender; handled by flipping below
    grad = 0.2 + 0.8 * np.clip(v, 0, 1) ** 1.6
    base = srgb_hex("#3a2418")[None, None, :]
    col = base * (grad[..., None] * (0.85 + 0.15 * nz[..., None]))
    return save_png("leather_liner"+suffix, np.clip(col, 0, 1))


def darken(img, name, k):
    px = np.array(img.pixels[:], dtype=np.float32).reshape(img.size[1], img.size[0], 4)
    px[..., :3] *= k
    h, w = px.shape[:2]
    o = bpy.data.images.new(name, w, h, alpha=False)
    o.filepath_raw = os.path.join(TEX, name + ".png"); o.file_format = 'PNG'
    o.colorspace_settings.name = 'sRGB'
    o.pixels.foreach_set(np.ascontiguousarray(px).reshape(-1)); o.save(); o.pack(); return o

def net_texture(N=128, cord="#8a6a48", back="#0d0907", cord_w=0.25, suffix=""):
    """Pocket net tile = ONE cell (UV 0..1 = one cell, ~2.8 cm). Two diagonal cord sets (diamond mesh),
    cord width = cord_w of the cell, near-black gaps. Returns (albedo, normal). Tileable, power-of-two."""
    SS = 4; M = N * SS
    y, x = (np.mgrid[0:M, 0:M] + 0.5) / M
    def dist(c):
        f = c % 1.0; return np.minimum(f, 1 - f)
    d = np.minimum(dist(x + y), dist(x - y))
    half = cord_w / 2
    h = np.clip(1 - d / half, 0, 1) ** 0.6
    g = (d < half).astype(np.float32)
    def down(a): return a.reshape(N, SS, N, SS).mean((1, 3))
    h = down(h.astype(np.float32)); g = down(g)
    rng = np.random.default_rng(5)
    nz = rng.normal(0, 1, (N, N)).astype(np.float32); nz = (nz + np.roll(nz, 1, 0) + np.roll(nz, 1, 1)) / 3
    fiber = 0.92 + 0.08 * nz
    c = srgb_hex(cord)[None, None, :]; b = srgb_hex(back)[None, None, :]
    col = (b * (1 - g[..., None]) + c * g[..., None] * (0.85 + 0.15 * h[..., None])) * fiber[..., None]
    alb = save_png("pocket_net"+suffix, np.clip(col, 0, 1))
    hh = h + 0.05 * nz
    gx = (np.roll(hh, -1, 1) - np.roll(hh, 1, 1)) * 2.2
    gy = (np.roll(hh, -1, 0) - np.roll(hh, 1, 0)) * 2.2
    n = np.stack([-gx, gy, np.ones_like(gx)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    nm = save_png("pocket_net_normal"+suffix, n * 0.5 + 0.5, srgb=False)
    return alb, nm
