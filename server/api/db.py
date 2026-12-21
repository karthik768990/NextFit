"""SQLite store. The API and the worker are separate processes and share this file."""
import json
import sqlite3
import time
from contextlib import contextmanager

from .settings import DATA

SCHEMA = """
CREATE TABLE IF NOT EXISTS items(
  id TEXT PRIMARY KEY, slot TEXT NOT NULL, description TEXT NOT NULL DEFAULT '', file TEXT NOT NULL, photo_hash TEXT NOT NULL,
  detected TEXT NOT NULL DEFAULT '{}', details TEXT NOT NULL DEFAULT '{}', active INTEGER NOT NULL DEFAULT 1,
  saved INTEGER NOT NULL DEFAULT 0, updated REAL NOT NULL);
CREATE TABLE IF NOT EXISTS mannequin(id TEXT PRIMARY KEY, suffix TEXT NOT NULL, created REAL NOT NULL, current INTEGER NOT NULL DEFAULT 1);
CREATE TABLE IF NOT EXISTS shoes_ready(mannequin TEXT, photo_hash TEXT, PRIMARY KEY(mannequin, photo_hash));
CREATE TABLE IF NOT EXISTS jobs(
  id TEXT PRIMARY KEY, kind TEXT NOT NULL, hash TEXT NOT NULL, date TEXT NOT NULL, inputs TEXT NOT NULL,
  status TEXT NOT NULL, note TEXT NOT NULL DEFAULT '', attempts INTEGER NOT NULL DEFAULT 0, not_before REAL NOT NULL DEFAULT 0,
  created REAL NOT NULL, started REAL, finished REAL, seconds REAL, peak_vram REAL, models TEXT NOT NULL DEFAULT '{}');
CREATE INDEX IF NOT EXISTS jobs_status ON jobs(status, date);
CREATE INDEX IF NOT EXISTS jobs_hash ON jobs(hash);
CREATE TABLE IF NOT EXISTS renders(hash TEXT PRIMARY KEY, created REAL NOT NULL, last_used REAL NOT NULL);
CREATE TABLE IF NOT EXISTS notes(key TEXT PRIMARY KEY, text TEXT NOT NULL, at REAL NOT NULL);
"""
OPEN = ("queued", "waiting", "running")


@contextmanager
def connect():
    con = sqlite3.connect(DATA / "nextfit.db", timeout=30, isolation_level=None)
    con.row_factory = sqlite3.Row
    con.execute("PRAGMA journal_mode=WAL")
    con.execute("PRAGMA busy_timeout=30000")
    con.execute("BEGIN IMMEDIATE")
    try:
        yield con
        con.execute("COMMIT")
    except BaseException:
        con.execute("ROLLBACK")
        raise
    finally:
        con.close()


def init():
    con = sqlite3.connect(DATA / "nextfit.db", timeout=30)
    con.executescript(SCHEMA)
    con.close()


def note(con, key, text):
    """Warnings the app shows. An empty text clears the note."""
    if text:
        con.execute("INSERT OR REPLACE INTO notes VALUES(?,?,?)", (key, text, time.time()))
    else:
        con.execute("DELETE FROM notes WHERE key=?", (key,))


def item_json(row):
    return {"id": row["id"], "slot": row["slot"], "description": row["description"], "active": bool(row["active"]),
            "detected": json.loads(row["detected"]), "details": json.loads(row["details"]), "updated": row["updated"]}
