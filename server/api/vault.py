"""Encrypts the body photo and the backups. The key is on this server: this protects copied files, not against an administrator."""
import os

from cryptography.fernet import Fernet, InvalidToken

from .settings import DATA


def _key():
    f = DATA / "vault.key"
    if not f.exists():
        fd = os.open(f, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "wb") as out:
            out.write(Fernet.generate_key())
    return Fernet(f.read_bytes())


def write(path, data: bytes):
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_bytes(_key().encrypt(data))
    os.replace(tmp, path)


def read(path) -> bytes:
    try:
        return _key().decrypt(path.read_bytes())
    except InvalidToken:
        raise RuntimeError(f"{path.name} was not encrypted with this server's key") from None
