"""Lets the render batch use the vault: `vault_cli read PATH` to stdout, `vault_cli write PATH` from stdin."""
import sys
from pathlib import Path

from . import vault

if __name__ == "__main__":
    mode, path = sys.argv[1], Path(sys.argv[2])
    if mode == "read":
        sys.stdout.buffer.write(vault.read(path))
    else:
        vault.write(path, sys.stdin.buffer.read())
