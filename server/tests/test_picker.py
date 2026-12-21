"""The choice among several tries. It needs OpenCV, so run it in the vision environment:
  PYTHONPATH=. envs/vision/.venv/bin/python tests/test_picker.py"""
try:
    import cv2  # noqa: F401
except ImportError:
    import pytest
    pytest.skip("run it in the vision environment", allow_module_level=True)
import numpy as np

from pipeline.checks.checks import best_try, dark_share  # noqa: E402


def garment(value):
    im = np.full((400, 400, 3), 255, np.uint8)
    im[100:300, 100:300] = value
    return im


def test_light_shoe_drawn_black_and_dark_garment_kept():
    m, own = dark_share(garment(225))
    mask = np.zeros((400, 400), bool)
    mask[100:300, 100:300] = True
    assert own == 0
    assert dark_share(garment(225), mask, m)[1] == 0
    assert dark_share(garment(40), mask, m)[1] == 1
    black, _ = dark_share(garment(20))
    assert dark_share(garment(20), mask, black)[1] == 0


def test_patch_loses_only_against_a_similar_clean_try():
    assert best_try([(0.60, 0.20), (0.58, 0.02)], 0.5) == (0.58, 0.02)
    assert best_try([(0.60, 0.04), (0.58, 0.02)], 0.5) == (0.60, 0.04)
    assert best_try([(0.90, 0.20), (0.58, 0.02)], 0.5) == (0.90, 0.20)


if __name__ == "__main__":
    test_light_shoe_drawn_black_and_dark_garment_kept()
    test_patch_loses_only_against_a_similar_clean_try()
    print("ok")
