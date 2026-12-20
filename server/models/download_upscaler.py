#!/usr/bin/env python3
"""Download the Stable Diffusion x4 upscaler (publisher's repo, pinned revision) and verify it. Resumable."""
import hashlib, json, os
from pathlib import Path
os.environ.pop("HF_TOKEN", None)
from huggingface_hub import HfApi, snapshot_download
R, V = "stabilityai/stable-diffusion-x4-upscaler", "572c99286543a273bfd17fac263db5a77be12c4c"
W = Path(__file__).resolve().parent / "sd-x4-upscaler"
snapshot_download(R, revision=V, local_dir=W, allow_patterns=["*.json", "*.txt", "*.fp16.safetensors", "README.md"])
files = {}
for s in HfApi().model_info(R, revision=V, files_metadata=True).siblings:
    p = W / s.rfilename
    if p.exists():
        files[s.rfilename] = h = hashlib.file_digest(open(p, "rb"), "sha256").hexdigest()
        assert p.stat().st_size == s.size and (not s.lfs or s.lfs.sha256 == h), f"{s.rfilename} is damaged"
(W / "lock.json").write_text(json.dumps({"source": R, "revision": V, "licence": "OpenRAIL++-M", "files": files}, indent=1)); print("ALL VERIFIED")
