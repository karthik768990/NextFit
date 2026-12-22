"""docs/architecture.md must name every module, model runner and API route. Fails when the map is out of date."""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MAP = (ROOT / "docs" / "architecture.md").read_text()


def missing(names):
    return sorted(n for n in names if n not in MAP)


def test_every_server_module_is_on_the_map():
    files = [p for d in ("api", "worker", "pipeline", "deploy") for p in (ROOT / "server" / d).rglob("*.py")
             if p.name != "__init__.py" and "__pycache__" not in p.parts]
    assert not missing(p.name for p in files), "add these to docs/architecture.md"


def test_every_app_file_is_on_the_map():
    files = [p for p in (ROOT / "app" / "lib").rglob("*.dart") if not p.name.endswith(".g.dart")]
    assert not missing(p.name for p in files), "add these to docs/architecture.md"


def test_every_model_is_on_the_map():
    core = (ROOT / "server" / "pipeline" / "core.py").read_text()
    models = re.findall(r'"(\w+)": \("(\w+\.py)"', core)
    assert models, "MODELS not found in pipeline/core.py"
    assert not missing(f"`{m}`" for m, _ in models) and not missing(r for _, r in models), "add the model to docs/architecture.md"


def test_every_route_is_on_the_map():
    api = (ROOT / "server" / "api" / "main.py").read_text()
    routes = re.findall(r'@app\.(get|post|put|delete)\("([^"]+)"\)', api)
    assert routes
    assert not missing(f"{m.upper()} {r}" for m, r in routes), "add the route to docs/architecture.md"
