"""Step 0. Downloads the published CloudSatNet model (it has no licence, so it is not copied here)."""
import hashlib
import os
import urllib.request

COMMIT = "704721e483e460d1cd99af0e18781718d9ca84f0"
URL = f"https://raw.githubusercontent.com/fastmachinelearning/qonnx_model_zoo/{COMMIT}/models/CloudSatNet/cloudsatnet_qat_4bit_exsi.onnx"
SHA = "45b305007fc814181be403cadf537fb2e04e2af1c55b2e4ae0d54ddded372f32"

data = urllib.request.urlopen(URL).read()
assert hashlib.sha256(data).hexdigest() == SHA, "not the expected file"
os.makedirs("../model", exist_ok=True)
with open("../model/cloudsatnet_qat_4bit_exsi.onnx", "wb") as f:
    f.write(data)
print("saved ../model/cloudsatnet_qat_4bit_exsi.onnx, checksum OK")
