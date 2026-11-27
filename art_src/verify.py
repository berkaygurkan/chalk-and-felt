import bpy, numpy as np, os
for f in ("table.png", "table_blue.png", "cue.png"):
    im = bpy.data.images.load(os.path.join(r"C:\Users\pc\oyun\bilardo\art", f)); im.colorspace_settings.name = 'Non-Color'
    W, H = im.size; a = np.array(im.pixels[:], dtype=np.float32).reshape(H, W, 4)[::-1]
    print(f, W, H, "ch", im.channels, "alpha0 corner", a[0, 0, 3], "min/max alpha", a[..., 3].min(), a[..., 3].max(),
          "center", (a[H//2 if f=="cue.png" else 588, W//2 if f!="cue.png" else 700, :3]*255).round().tolist(),
          "bbox", (np.where(a[..., 3] > 0.99)[1].min(), np.where(a[..., 3] > 0.99)[1].max(), np.where(a[..., 3] > 0.99)[0].min(), np.where(a[..., 3] > 0.99)[0].max()))
