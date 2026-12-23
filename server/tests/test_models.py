"""The model adapters must build exactly the job dicts the pipeline built before them: the cache key comes from these
fields, so any change would make every picture be drawn again. Also: every model has an adapter and a role.
The pipeline needs numpy, so run it in the vision environment:
  PYTHONPATH=. envs/vision/.venv/bin/python tests/test_models.py"""
try:
    import numpy  # noqa: F401
except ImportError:
    import pytest
    pytest.skip("run it in the vision environment", allow_module_level=True)
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from pipeline import models as M  # noqa: E402
from pipeline.core import MODELS, load_config  # noqa: E402

P, G, K, MASK = Path("/x/top_idm_in.png"), Path("/g/prepared.png"), Path("/x/layer_open.png"), Path("/x/m.png")


def test_garment_jobs_as_before():
    # chain.render_step, before the adapters: a top
    old = [{"person": str(P), "garments": [str(G)], "slot": "top", "description": "a shirt", "seed": s, "item": 3} for s in (123, 42)]
    assert M.get("idm", "garment").jobs(P, G, "top", [123, 42], 3, description="a shirt") == old
    # a layer: drawn as "top", with the opening kept
    old = [{"person": str(P), "garments": [str(G)], "slot": "top", "description": "a shirt", "keep_mask": str(K), "seed": 7, "item": 0}]
    assert M.get("idm", "garment").jobs(P, G, "top", [7], 0, description="a shirt", keep_mask=K) == old
    # trousers and shoes: no text
    for name, slot in (("fastfit", "bottom"), ("fashn", "bottom"), ("omnitry", "shoe"), ("fastfit", "shoe")):
        assert M.get(name, "garment").jobs(P, G, slot, [2026], 1) == [{"person": str(P), "garments": [str(G)], "slot": slot, "seed": 2026, "item": 1}]


def test_fit_goes_only_to_a_drawer_that_can_draw_it():
    base = {"person": str(P), "garments": [str(G)], "slot": "bottom", "seed": 1, "item": 0}
    fastfit, fashn = M.get("fastfit", "garment"), M.get("fashn", "garment")
    assert fastfit.jobs(P, G, "bottom", [1], 0, fit="regular") == [base], "regular keeps the old cache key"
    assert fastfit.jobs(P, G, "bottom", [1], 0, fit="slim") == [{**base, "params": {"fit": "slim"}}]
    assert fashn.jobs(P, G, "bottom", [1], 0, fit="slim") == [base] and not fashn.draws_fit


def test_inpaint_jobs_as_before():
    base = {"person": str(P), "garments": [str(P)], "slot": "sleeves", "mask": str(MASK), "description": "bare forearms"}
    assert M.get("flux_fill", "inpaint").jobs(P, MASK, "bare forearms", [123], 2) == [{**base, "seed": 123, "item": 2}]
    assert M.get("flux_fill", "inpaint").jobs(P, MASK, "bare forearms", [123], 2, strength=0.9) == [{**base, "seed": 123, "item": 2, "strength": 0.9}]


def test_watch_and_upscale_jobs_as_before():
    cut = Path("/w/clean.png")
    assert M.get("insert_anything", "watch").jobs(P, cut, MASK, [2026], 4) == [
        {"person": str(P), "garments": [str(cut)], "ref_rgba": str(cut), "mask": str(MASK), "slot": "watch", "seed": 2026, "item": 4}]
    assert M.get("sd_upscale", "upscale").jobs(P, MASK) == [{"person": str(P), "garments": [str(MASK)], "slot": "person", "seed": 42}]


def test_every_model_has_an_adapter_and_roles_are_checked():
    assert set(M.ADAPTERS) == set(MODELS)
    for name, role, error in (("idm", "watch", TypeError), ("no-such-model", "garment", KeyError)):
        try:
            M.get(name, role)
        except error:
            continue
        raise AssertionError(f"{name} as {role} should raise {error.__name__}")


def test_config_names_a_model_for_every_job():
    cfg = load_config()
    for key in ("top", "layer", "bottom", "footwear"):
        assert M.garment_drawers(cfg["render"][f"{key}_models"])
    assert M.inpainter(cfg).name and M.watch_drawer(cfg).name and M.upscaler(cfg).name
    # the flags that replaced model names in the chain
    assert M.get("fastfit", "garment").sees_whole_body and not M.get("omnitry", "garment").sees_whole_body
    assert M.get("fashn", "garment").redraws_hem and not M.get("fastfit", "garment").redraws_hem


if __name__ == "__main__":
    for name, f in list(globals().items()):
        if name.startswith("test_"):
            f()
    print("ok")
