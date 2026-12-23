"""Every model behind an interface for the job it does. The pipeline asks for a job (draw a garment, inpaint, draw the
watch, upscale), never for a model by name, so a new model is one adapter class here plus one runner file.

Each adapter turns the job's arguments into its runner's job dicts and runs them with core.run_model (one process per
batch, results cached by content). Which adapter does a job is set in config/pipeline.yaml (render.*_models, models.*).

Keep job dicts exactly as they are: the cache key is built from them (slot, seed, description, params, strength and the
files), so a changed key makes every picture be drawn again. tests/test_models.py pins them."""
from .core import MODELS, run_model


class Model:
    """One model, run as its own process. name is its key in core.MODELS."""
    name = ""

    def run(self, jobs, cfg, work):
        """[(output path, meta) or None] in the order of jobs."""
        return run_model(self.name, jobs, cfg, work)


# --- Drawing a garment on a person close-up -------------------------------------------------------------------------

class GarmentDrawer(Model):
    """Draws one garment (top, bottom, shoe) on a close-up of the person."""
    sees_whole_body = False  # for shoes: needs the whole body, not a close-up, to find the feet
    redraws_hem = False      # drawing trousers, it also redraws the hem of the top (the paste-back must undo that)
    reads_text = False       # uses the garment's description
    draws_fit = False        # can draw trousers slim, straight or loose ("params": {"fit": ...})

    def jobs(self, person, garment, slot, seeds, item, description=None, keep_mask=None, fit=None):
        job = {"person": str(person), "garments": [str(garment)], "slot": slot}
        if description is not None:
            job["description"] = description
        if keep_mask is not None:
            job["keep_mask"] = str(keep_mask)
        if self.draws_fit and fit not in (None, "regular"):  # regular adds nothing, so its cache key stays as it was
            job["params"] = {"fit": fit}
        return [{**job, "seed": s, "item": item} for s in seeds]


class IdmVton(GarmentDrawer):
    name, reads_text = "idm", True


class FastFit(GarmentDrawer):
    name, sees_whole_body, draws_fit = "fastfit", True, True


class FashnVton(GarmentDrawer):
    name, redraws_hem = "fashn", True


class OmniTry(GarmentDrawer):
    name = "omnitry"


# --- Repainting part of a picture from a text ------------------------------------------------------------------------

class Inpainter(Model):
    """Repaints the white part of a mask from a text. strength below 1 starts from the picture, partly noised."""

    def jobs(self, picture, mask, prompt, seeds, item, strength=None, slot="sleeves"):
        job = {"person": str(picture), "garments": [str(picture)], "slot": slot, "mask": str(mask), "description": prompt}
        return [{**job, "seed": s, "item": item, **({"strength": strength} if strength is not None else {})} for s in seeds]


class FluxFill(Inpainter):
    name = "flux_fill"


# --- Putting the owner's watch on the wrist ---------------------------------------------------------------------------

class WatchDrawer(Model):
    """Draws the watch from its cut-out photo into the wrist area of a close-up."""

    def jobs(self, close_up, cutout, wrist_mask, seeds, item):
        return [{"person": str(close_up), "garments": [str(cutout)], "ref_rgba": str(cutout), "mask": str(wrist_mask),
                 "slot": "watch", "seed": s, "item": item} for s in seeds]


class InsertAnything(WatchDrawer):
    name = "insert_anything"


# --- Enlarging the finished picture -----------------------------------------------------------------------------------

class Upscaler(Model):
    """Redraws fine detail while enlarging; the mask keeps the face out."""

    def jobs(self, picture, mask, item=None):
        return [{"person": str(picture), "garments": [str(mask)], "slot": "person", "seed": 42}]


class SdUpscale(Upscaler):
    name = "sd_upscale"


ADAPTERS = {a.name: a for a in (IdmVton(), FastFit(), FashnVton(), OmniTry(), FluxFill(), InsertAnything(), SdUpscale())}
ROLES = {"garment": GarmentDrawer, "inpaint": Inpainter, "watch": WatchDrawer, "upscale": Upscaler}
assert set(ADAPTERS) == set(MODELS), "every model in core.MODELS needs an adapter here, and the other way round"


def get(name, role):
    """The adapter called name, checked to do role ("garment", "inpaint", "watch", "upscale")."""
    a = ADAPTERS.get(name)
    if a is None:
        raise KeyError(f"no model called {name}; known: {sorted(ADAPTERS)}")
    if not isinstance(a, ROLES[role]):
        raise TypeError(f"{name} cannot do the {role} job")
    return a


def garment_drawers(names):
    return [get(n, "garment") for n in names]


def inpainter(cfg):
    return get(cfg["models"]["inpaint"], "inpaint")


def watch_drawer(cfg):
    return get(cfg["models"]["watch"], "watch")


def upscaler(cfg):
    return get(cfg["models"]["upscale"], "upscale")
