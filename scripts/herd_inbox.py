"""Gemeinsamer Schreibweg für herd-inbox, herd-watch und herd-zug."""
import fcntl
import json
from pathlib import Path

from herd_events import now


def append(path, von, text, *, herd="", slice="", art=""):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a", encoding="utf-8") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        row = dict(ts=now(), von=von, herd=herd, slice=slice, art=art, text=text)
        f.write(json.dumps(row, ensure_ascii=False) + "\n")
        # close() leert den Puffer, bevor die Sperre mit der Datei freigegeben wird.
