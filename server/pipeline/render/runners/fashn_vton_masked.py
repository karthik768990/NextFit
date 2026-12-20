"""FASHN VTON v1.5 with its official masked mode (segmentation_free=False). Otherwise the same as fashn_vton.py."""
import importlib.util
from pathlib import Path

from common import main

# Loaded under another name: "fashn_vton" must stay free for the model's own package.
_s = importlib.util.spec_from_file_location("fashn_runner", Path(__file__).with_name("fashn_vton.py"))
base = importlib.util.module_from_spec(_s)
_s.loader.exec_module(base)


def infer(pipe, *args):
    return base.infer(lambda **k: pipe(**k, segmentation_free=False), *args)


if __name__ == "__main__":
    main(base.load, infer, ["top", "bottom"], base.STEPS)
