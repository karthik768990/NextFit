"""Keeps one ingest helper process alive, one request at a time, and stops it after ten idle minutes."""
import json
import os
import select
import subprocess
import threading
import time

from .settings import DATA, SERVER, VISION_PY


class Helper:
    def __init__(self, idle_s=600):
        self.lock, self.p, self.last, self.idle = threading.Lock(), None, 0.0, idle_s
        threading.Thread(target=self._reaper, daemon=True).start()

    def _reaper(self):
        while True:
            time.sleep(30)
            if self.p and time.time() - self.last > self.idle and self.lock.acquire(blocking=False):
                try:
                    self.stop()
                finally:
                    self.lock.release()

    def stop(self):
        if self.p:
            self.p.kill()
            self.p.wait()
            self.p = None

    def __call__(self, op, timeout=240, **args):
        with self.lock:
            self.last = time.time()
            if not self.p or self.p.poll() is not None:
                with open(DATA / "ingest.log", "a") as err:
                    self.p = subprocess.Popen([VISION_PY, "-m", "worker.ingest_service"], cwd=SERVER, text=True, bufsize=1,
                                              stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=err, env={**os.environ, "CUDA_VISIBLE_DEVICES": ""})
            try:
                self.p.stdin.write(json.dumps({"op": op, **args}) + "\n")
                self.p.stdin.flush()
                if not select.select([self.p.stdout], [], [], timeout)[0]:
                    raise TimeoutError(f"no answer in {timeout} s")
                res = json.loads(self.p.stdout.readline())
            except (OSError, ValueError, TimeoutError) as e:
                self.stop()
                raise RuntimeError(f"the photo helper stopped: {e}") from e
            finally:
                self.last = time.time()
            if not res.pop("ok"):
                raise RuntimeError(res["error"])
            return res
