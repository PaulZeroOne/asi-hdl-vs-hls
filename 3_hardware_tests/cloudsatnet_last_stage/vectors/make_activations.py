"""Step 1 (optional, needs: pip install onnx qonnx onnxruntime tifffile pillow).
Runs the ORIGINAL published CloudSatNet model on tiles cut from a real Landsat 7 scene
(rasterio test file RGB.byte.tif) and saves, for each tile, the activations entering the
last stage and the two logits. Output: activations.npz (already included)."""
import sys
import numpy as np, tifffile
from PIL import Image
from qonnx.core.modelwrapper import ModelWrapper
from qonnx.core.onnx_exec import execute_onnx

m = ModelWrapper("../model/cloudsatnet_qat_4bit_exsi.onnx")
img = tifffile.imread(sys.argv[1] if len(sys.argv) > 1 else "RGB.byte.tif")
S = float(m.get_initializer("Quant_20_param0"))
rng = np.random.default_rng(1)

# candidate tiles, ranked by whiteness (darkest channel): half cloudiest, half random
cand = []
for size in (40, 48, 64, 96, 128, 192, 256, 384):
    for y in range(0, img.shape[0] - size, size // 2):
        for x in range(0, img.shape[1] - size, size // 2):
            t = img[y:y + size, x:x + size]
            if (t.max(axis=2) == 0).mean() < 0.02:         # skip the empty scene border
                cand.append((t.min(axis=2).mean(), size, y, x))
cand.sort(reverse=True)
picks = [c for i in range(32) for c in (cand[i], cand[rng.integers(40, len(cand))])]
feats, logits = [], []
for _, size, y, x in picks:
    t = img[y:y + size, x:x + size]
    t = np.asarray(Image.fromarray(t).resize((512, 512), Image.BILINEAR), dtype=np.float32)
    inp = (t / 255.0).transpose(2, 0, 1)[None]
    r = execute_onnx(m, {"global_in": inp}, return_full_exec_context=True)
    f = np.rint(r["Quant_20_out0"] / S).astype(np.int64)[0]     # 6 x 8 x 8, 0..15
    feats.append(f); logits.append(r["global_out"][0])
np.savez_compressed("activations.npz", feats=np.array(feats), logits=np.array(logits))
L = np.array(logits)
np.savetxt("tiles.csv", [(p[1], p[2], p[3], round(float(p[0]), 1)) for p in picks], fmt="%g", delimiter=",", header="size,row,col,whiteness", comments="")
print("tiles", len(L), "class counts", np.bincount(L.argmax(1), minlength=2), "logit range", L.min(), L.max())
