"""Tests run against the engine in server/engine (as on the server) or, on the PC, Flag Maker's own app/ folder."""

import os
from pathlib import Path

here = Path(__file__).resolve().parent
if not (here / "engine" / "app").exists():
    os.environ.setdefault("ENGINE_DIR", str(here.parents[1] / "Flag Maker" / "app"))
