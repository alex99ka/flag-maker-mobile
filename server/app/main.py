"""The home server: /health, /report, the background jobs (jobs.py) and the
Flag Maker engine for the phone (flags.py). Every /api route needs a
Firebase ID token (JWT) of an allowed, verified account."""

import asyncio
import logging
import os
import time
from collections import defaultdict, deque
from contextlib import asynccontextmanager
from typing import Annotated, Any

from fastapi import Depends, FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field

from . import firebase, flags, jobs, telegram

logging.basicConfig(level=logging.INFO)
APP = os.environ.get("APP_NAME") or "האפליקציה"


@asynccontextmanager
async def lifespan(_: FastAPI):
    tasks = []
    if os.environ.get("RUN_JOBS", "1") == "1":
        tasks = [asyncio.create_task(jobs.every_minute())]
    yield
    for t in tasks:
        t.cancel()


app = FastAPI(lifespan=lifespan, docs_url=None, redoc_url=None)
# The web app calls from its Hosting origin; tokens, not cookies, so no credentials.
app.add_middleware(
    CORSMiddleware,
    allow_origins=[o for o in os.environ.get("WEB_ORIGINS", "").split(",") if o] or ["*"],
    allow_methods=["GET", "POST"],
    allow_headers=["Authorization", "Content-Type"],
)


@app.middleware("http")
async def safety_headers(request, call_next):
    response = await call_next(request)
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["Referrer-Policy"] = "no-referrer"
    response.headers["Cache-Control"] = "no-store"
    return response


@app.get("/health")
def health() -> dict:
    """For Uptime Kuma and the app's diagnostics screen. No secrets."""
    return {"ok": True, "telegram": telegram.configured(), **flags.health()}


class Report(BaseModel):
    text: str = Field(max_length=4000)
    email: str | None = None
    version: str = Field(default="", max_length=50)
    platform: str = Field(default="", max_length=20)
    errors: list[str] = Field(default_factory=list, max_length=20)
    diagnostics: list[str] = Field(default_factory=list, max_length=30)


User = Annotated[dict, Depends(firebase.current_user)]


@app.post("/report")
def report(r: Report, user: User) -> dict:
    """Settings › "דיווח על בעיה" → the builder's Telegram."""
    telegram.send(
        f"🐞 {APP} · {user.get('email')} · {r.version} {r.platform}\n{r.text}\n\n"
        + "\n".join(r.diagnostics)
        + ("\n\nשגיאות:\n" + "\n".join(r.errors) if r.errors else "")
    )
    return {"ok": True}


# shortcut: in-memory limits, reset on restart; enough for one user on one server process.
_calls: dict[tuple[str, str], deque] = defaultdict(deque)
LIMITS = {"preview": (20, 10), "build": (30, 3600), "send": (20, 3600)}  # (calls, seconds)


def limit(user: dict, kind: str) -> None:
    n, seconds = LIMITS[kind]
    q, now = _calls[(user.get("uid", ""), kind)], time.time()
    while q and now - q[0] > seconds:
        q.popleft()
    if len(q) >= n:
        raise HTTPException(429, {"code": "S3", "message": "יותר מדי בקשות. מחכים רגע ומנסים שוב."})
    q.append(now)


def refused(e: flags.FlagError) -> HTTPException:
    return HTTPException(422, {"code": "M1", "message": str(e)})


def crm_failed(e: Exception) -> HTTPException:
    return HTTPException(502, {"code": "B2", "message": str(e)})


class Design(BaseModel):
    options: dict[str, Any] = Field(default_factory=dict, max_length=80)


class Send(BaseModel):
    request_id: str = Field(min_length=1, max_length=100)
    note: str = Field(default="", max_length=1000)
    title: str = Field(default="", max_length=200)  # for the push when it's up


@app.get("/api/schema")
def schema(_: User) -> dict:
    """The settings form and its defaults (Options + Alex's saved defaults)."""
    return {"engine": flags.ENGINE_VERSION, "sections": flags.schema(), "defaults": flags.from_recipe({})}


@app.post("/api/preview")
def preview(d: Design, user: User) -> dict:
    limit(user, "preview")
    try:
        return flags.preview(d.options)
    except flags.FlagError as e:
        raise refused(e) from None


@app.post("/api/builds")
def start_build(d: Design, user: User) -> dict:
    limit(user, "build")
    try:
        return {"id": flags.start_build(d.options)}
    except flags.FlagError as e:
        raise refused(e) from None


@app.get("/api/builds/{build_id}")
def build(build_id: str, _: User) -> dict:
    try:
        return flags.build(build_id)
    except (KeyError, flags.FlagError):
        raise HTTPException(404, {"code": "M3", "message": "הבנייה לא נמצאה (נשמרת יום אחד). בונים שוב."}) from None


@app.get("/api/builds/{build_id}/spin.jpg")
def spin(build_id: str, _: User, assembled: bool = False) -> FileResponse:
    """Pictures only: the 3MF never leaves the server except to the CRM."""
    try:
        return FileResponse(flags.picture(build_id, assembled), media_type="image/jpeg")
    except (KeyError, flags.FlagError):
        raise HTTPException(404, {"code": "M3", "message": "התמונות לא נמצאו. בונים שוב."}) from None


@app.post("/api/builds/{build_id}/send")
def send(build_id: str, s: Send, user: User) -> dict:
    limit(user, "send")
    try:
        flags.start_send(build_id, s.request_id, s.note, user.get("uid", ""), s.title)
    except (KeyError, flags.FlagError) as e:
        raise HTTPException(409, {"code": "M4", "message": str(e)}) from None
    return {"ok": True}


@app.get("/api/requests")
def requests_open(_: User) -> list[dict]:
    try:
        return flags.requests_open()
    except flags.crm_link.CrmError as e:
        raise crm_failed(e) from None


@app.get("/api/requests/{request_id}/versions")
def versions(request_id: str, _: User) -> list[dict]:
    """To choose which version to keep editing (the PC's or the phone's)."""
    if not request_id.isalnum() or len(request_id) > 100:
        raise HTTPException(404, {"code": "M3", "message": "בקשה לא תקינה"})
    try:
        return flags.versions(request_id)
    except flags.crm_link.CrmError as e:
        raise crm_failed(e) from None


@app.put("/api/defaults")
def save_defaults(d: Design, user: User) -> dict:
    """The current sizes and settings become the new designs' defaults (names and parts stay per design)."""
    limit(user, "build")
    try:
        return {"defaults": flags.save_defaults(d.options)}
    except flags.FlagError as e:
        raise refused(e) from None


@app.get("/api/versions/{version_id}")
def version(version_id: str, _: User) -> dict:
    """A CRM version (made on the PC or the phone) back into the settings form."""
    if not version_id.replace("-", "").isalnum() or len(version_id) > 100:
        raise HTTPException(404, {"code": "M3", "message": "גרסה לא תקינה"})
    try:
        return {"options": flags.version(version_id)}
    except flags.crm_link.CrmError as e:
        raise crm_failed(e) from None
