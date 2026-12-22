#!/usr/bin/env python3
"""Download Insert Anything (LoRA for FLUX.1-Fill-dev, MIT) and FLUX.1-Redux-dev (reads the reference photo; FLUX.1 [dev]
non-commercial licence, gated: accept it on Hugging Face once). Publishers' repos, pinned revisions, verified. Resumable.

FLUX.1-Fill-dev itself is already in omnitry/weights."""
import hashlib, json, os
from pathlib import Path
os.environ.pop("HF_TOKEN", None)
from huggingface_hub import HfApi, snapshot_download

HERE = Path(__file__).resolve().parent
PARTS = [("WensongSong/Insert-Anything", "5ed275df6449e9fde88a30e4b411662b879bc14c", "insert-anything/weights/lora", "MIT", ["*.safetensors", "README.md"]),
         ("black-forest-labs/FLUX.1-Redux-dev", "11deb8ffd0f117b9901605b34e2afaf33deb431f", "insert-anything/weights/FLUX.1-Redux-dev", "FLUX.1 [dev] non-commercial",
          ["model_index.json", "feature_extractor/*", "image_embedder/*", "image_encoder/*", "LICENSE.md", "README.md"])]
for repo, rev, folder, licence, patterns in PARTS:
    w = HERE / folder
    snapshot_download(repo, revision=rev, local_dir=w, allow_patterns=patterns)
    files = {}
    for s in HfApi().model_info(repo, revision=rev, files_metadata=True).siblings:
        p = w / s.rfilename
        if p.exists():
            files[s.rfilename] = h = hashlib.file_digest(open(p, "rb"), "sha256").hexdigest()
            assert p.stat().st_size == s.size and (not s.lfs or s.lfs.sha256 == h), f"{s.rfilename} is damaged"
    (w / "lock.json").write_text(json.dumps({"source": repo, "revision": rev, "licence": licence, "files": files}, indent=1))
    print("VERIFIED", repo, len(files), "files")
print("ALL VERIFIED")
