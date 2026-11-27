import bpy, sys, numpy as np
a = sys.argv[sys.argv.index("--")+1:]
src, x, y, w, h, s, out = a[0], int(a[1]), int(a[2]), int(a[3]), int(a[4]), int(a[5]), a[6]
im = bpy.data.images.load(src); im.colorspace_settings.name = 'Non-Color'
try: im.alpha_mode = 'STRAIGHT'
except Exception: pass
W, H = im.size
arr = np.array(im.pixels[:], dtype=np.float32).reshape(H, W, 4)[::-1]
c = arr[y:y+h, x:x+w]
bgc = np.array([0.5, 0.5, 0.5], np.float32)
rgb = c[..., :3]*c[..., 3:4] + bgc*(1-c[..., 3:4])
c = np.concatenate([rgb, np.ones((h, w, 1), np.float32)], -1)
c = np.repeat(np.repeat(c, s, 0), s, 1)
o = bpy.data.images.new("c", w*s, h*s, alpha=True); o.colorspace_settings.name = 'Non-Color'
o.pixels.foreach_set(np.ascontiguousarray(c[::-1]).ravel()); o.filepath_raw = out; o.file_format = 'PNG'; o.save()
