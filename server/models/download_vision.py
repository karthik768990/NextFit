#!/usr/bin/env python3
"""Download the small vision models at pinned revisions and verify them. Resumable.
  envs/vision/.venv/bin/python models/download_vision.py"""
import hashlib, json, os, urllib.request
from pathlib import Path
os.environ.pop("HF_TOKEN", None)
from huggingface_hub import HfApi, snapshot_download
W = Path(__file__).resolve().parent / "vision"
HF = {"ZhengPeng7/BiRefNet_HR": ("076862d288157a5a3bd2b3febeb47d0c76a042e9", "birefnet-hr", "MIT"),
      "facebook/dinov2-base": ("f9e44c814b77203eaa57a6bdbbd535f21ede1415", "dinov2-base", "Apache-2.0"),
      "patrickjohncyh/fashion-clip": ("7e3ba62ce16b379a1ab479346b66f192e76f51b7", "fashion-clip", "MIT"),
      "ZhengPeng7/BiRefNet_lite": ("2ae66b9b0d60c56f52edeb37328a1fa5e425bfcc", "birefnet-lite", "MIT")}
URL = {"fbcnn_color.pth": ("https://github.com/jiaxi-jiang/FBCNN/releases/download/v1.0/fbcnn_color.pth", 287755111, "Apache-2.0"),
       "RealESRGAN_x2plus.pth": ("https://github.com/xinntao/Real-ESRGAN/releases/download/v0.2.1/RealESRGAN_x2plus.pth", 67061725, "BSD-3-Clause"),
       "RealESRGAN_x4plus.pth": ("https://github.com/xinntao/Real-ESRGAN/releases/download/v0.1.0/RealESRGAN_x4plus.pth", 67040989, "BSD-3-Clause")}
def sha(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        while b := f.read(1 << 24): h.update(b)
    return h.hexdigest()
lock = {}
for repo, (rev, name, lic) in HF.items():
    snapshot_download(repo, revision=rev, local_dir=W / name, allow_patterns=["*.json", "*.py", "model.safetensors", "README.md", "merges.txt"])
    files = {}
    for s in HfApi().model_info(repo, revision=rev, files_metadata=True).siblings:
        p = W / name / s.rfilename
        if p.exists():
            files[s.rfilename] = h = sha(p)
            assert p.stat().st_size == s.size and (not s.lfs or s.lfs.sha256 == h), f"{repo}/{s.rfilename} is damaged"
    lock[name] = {"source": repo, "revision": rev, "licence": lic, "files": files}
for name, (url, size, lic) in URL.items():
    p = W / name
    if not p.exists():
        tmp = p.with_suffix(".part"); urllib.request.urlretrieve(url, tmp); tmp.rename(p)
    assert p.stat().st_size == size, f"{name} has the wrong size"
    lock[name] = {"source": url, "licence": lic, "files": {name: sha(p)}}
(W / "vision.lock.json").write_text(json.dumps(lock, indent=1)); print("ALL VERIFIED", list(lock))
