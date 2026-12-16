"""The Flag Maker engine for the phone: the names-flag settings, a live 2D
preview, the 3D build (spin pictures) and sending a version to the CRM.

The engine is Flag Maker's own app/ folder at the commit in ENGINE_REF,
so the PC and the phone make the same flag. The phone only ever gets
pictures: the 3MF goes from here to the CRM and nowhere else.
"""

import base64
import json
import logging
import os
import shutil
import sys
import threading
import time
import uuid
from concurrent.futures import ThreadPoolExecutor
from dataclasses import asdict, fields, replace
from pathlib import Path

ENGINE = Path(os.environ.get("ENGINE_DIR") or Path(__file__).resolve().parents[1] / "engine" / "app")
sys.path.insert(0, str(ENGINE))

import business  # noqa: E402  (engine modules, importable only after the path above)
import crm_link  # noqa: E402
from bambu_backend import detect_bambu, export  # noqa: E402
from cone_lock import LOCKS  # noqa: E402
from font_library import FontLibrary  # noqa: E402
from generator import SIZES, Generator, Options  # noqa: E402
from handle import STYLES  # noqa: E402
from part_selection import ONE_BODY  # noqa: E402
from part_selection import choices as part_choices  # noqa: E402
from preview import render_preview  # noqa: E402
from print_settings import PATTERNS  # noqa: E402
from version import VERSION as ENGINE_VERSION  # noqa: E402
from viewer3d import scene  # noqa: E402

log = logging.getLogger(__name__)


class FlagError(Exception):
    """A design the engine refuses (names too long, a height the handle can't take...): the user fixes it."""


def data() -> Path:
    return Path(os.environ.get("DATA_DIR", "."))


# The INTERVIEW names flags. 'joined' (one-piece) is the type in use; the others stay for old designs.
MODES = {"joined": "אינטרוויו - גוף אחד", "continuous": "אינטרוויו - נפרד, מסגרת רציפה", "open": "אינטרוויו - נפרד, חיבור פתוח"}
COLOURS = {"all": "כל הצבעים", "white": "לבן", "black": "שחור", "red": "אדום"}


def _num(key, label, lo=None, hi=None, step=None, unit="mm", percent=False):
    return dict(key=key, kind="number", label=label, min=lo, max=hi, step=step, unit=unit, percent=percent)


def _choice(key, label, options):
    return dict(key=key, kind="choice", label=label, choices=[{"value": k, "label": v} for k, v in options.items()])


def _bool(key, label):
    return dict(key=key, kind="bool", label=label)


def _size(key, label):
    return _num(key, label, SIZES[key][1], SIZES[key][2], 0.5)


def fonts() -> dict:
    return {e["id"]: e["label"] for e in FontLibrary(data() / "fonts").entries()}


def schema() -> list[dict]:
    """The settings screen, section by section. The phone builds its form from this, so ranges live in one place."""
    return [
        dict(id="names", title="שמות ואותיות", fields=[
            _choice("mode", "סוג הדגל", MODES),
            dict(key="first", kind="text", label="שם ראשון", max_length=40),
            dict(key="second", kind="text", label="שם שני", max_length=40),
            dict(key="more_names", kind="names", label="שמות נוספים", max_items=4, max_length=40),
            _choice("layout", "שורות", {"one": "אחת", "two": "שתיים"}),
            _choice("font_id", "פונט", fonts()),
            _choice("font_weight", "עובי", {w: str(w) for w in (400, 500, 600, 700, 800, 900)}),
            _num("font_mm", "גובה אות מועדף", 8, 18, 0.5),
            _bool("heart", "לב בין השמות"),
            _num("heart_scale", "גודל הלב", 0.25, 3, 0.05, "%", True),
        ]),
        dict(id="sizes", title="מידות הדגל", fields=[
            _size("logo_width", "לוגו: רוחב"), _size("logo_height", "לוגו: גובה"), _size("logo_depth", "לוגו: עומק"),
            _size("names_width", "שמות: רוחב"), _size("names_height", "שמות: גובה"), _size("names_depth", "שמות: עומק"),
        ]),
        dict(id="position", title="מיקום ומרווחים", fields=[
            _choice("logo_position", "הלוגו", {"top": "מעל השמות", "bottom": "מתחת לשמות"}),
            _num("name_offset_mm", "הזזת השמות למעלה/למטה", step=0.5),
            _num("heart_offset_mm", "הזזת הלב למעלה/למטה", step=0.5),
            _num("name_gap_mm", "מרווח בין השמות ללב", step=0.5),
            _num("name_edge_follow", "קצה הלוחית (0 ישר, 100 לפי השמות)", 0, 1, 0.05, "%", True),
        ]),
        dict(id="handle", title="ידית וחרוט", fields=[
            _choice("cone_lock", "החרוט מתאים ל", {"ratchet": "דגל חדש (קליק)", "clip": "דגל שכבר הודפס (לשוניות)"}),
            _num("cone_tightness", "הידוק החרוט", 0, 1.2, 0.05),
            _num("cone_allowance", "תוספת להדפסה", 0, 2, 0.1),
            _bool("auto_flag_height", "גובה הדגל אוטומטי"),
            _num("flag_height", "גובה הדגל על הידית", 80, 200, 1),
            _bool("auto_cone_length", "קיצור חרוט אוטומטי"),
            _num("sleeve_length", "אורך החרוט", 5, 100, 1),
            _choice("handle_style", "סוג הידית", STYLES),
            _num("handle_height", "גובה הידית", 190, 240, 5),
            _num("transmitter_insertion", "מדריך הכנסת משדר", 12, 24, 1),
            _num("handle_clearance", "מרווח הפתח", 0, 0.8, 0.05),
        ]),
        dict(id="print", title="הדפסה", fields=[
            dict(key="export_part", kind="choice", label="מה להדפיס", choices_by_mode={m: [{"value": k, "label": v} for k, v in part_choices(m).items()] for m in MODES}),
            _choice("export_color", "צבעים", COLOURS),
            _num("infill_percent", "מילוי", 0, 100, 5, "%"),
            _choice("infill_pattern", "תבנית מילוי", PATTERNS),
            _num("outline_mm", "עובי המתאר", 1, 5, 0.25),
            _num("magnet_diameter_extra", "מגנט: תוספת קוטר", step=0.05),
            _num("magnet_depth_extra", "מגנט: תוספת עומק", step=0.05),
        ]),
    ]


KINDS = {f.name: f.type for f in fields(Options)}
assert set(LOCKS) == {"ratchet", "clip"}, "cone_lock choices changed in the engine: update the schema"


def defaults() -> dict:
    """Options() plus Alex's saved defaults (data/defaults.json, from the PC's "Save as my defaults")."""
    base = asdict(Options(mode="joined"))
    try:
        base.update({k: v for k, v in json.loads((data() / "defaults.json").read_text(encoding="utf8")).items() if k in base})
    except (OSError, ValueError):
        pass
    return base


# Per design, never part of "my defaults" (as on the PC's "Save current sizes as my defaults").
PER_DESIGN = ("first", "second", "more_names", "export_part", "export_parts", "export_color", "full_system", "cone_lock")


def save_defaults(changes: dict) -> dict:
    """The phone's "save as my defaults": the sizes and settings, checked like a design, to data/defaults.json."""
    saved = {k: v for k, v in asdict(options(changes)).items() if k not in PER_DESIGN}
    p = data() / "defaults.json"
    tmp = p.with_suffix(".tmp")
    tmp.write_text(json.dumps(saved, ensure_ascii=False, indent=1), encoding="utf8")
    os.replace(tmp, p)
    return from_recipe({})


def editable() -> dict[str, dict]:
    return {f["key"]: f for s in schema() for f in s["fields"]}


def options(changes: dict) -> Options:
    """The phone's settings → Options. A trust boundary: only schema fields, checked types and ranges."""
    base, spec = defaults(), editable()
    for key, value in changes.items():
        f = spec.get(key)
        if f is None:
            raise FlagError(f"שדה לא מוכר: {key}")
        kind = f["kind"]
        if kind == "number":
            if isinstance(value, bool) or not isinstance(value, (int, float)):
                raise FlagError(f"{f['label']}: צריך מספר")
            if (f["min"] is not None and value < f["min"]) or (f["max"] is not None and value > f["max"]):
                raise FlagError(f"{f['label']}: מחוץ לטווח {f['min']}–{f['max']}")
            value = float(value)
        elif kind == "bool":
            if not isinstance(value, bool):
                raise FlagError(f"{f['label']}: צריך כן/לא")
        elif kind == "text":
            if not isinstance(value, str) or len(value) > f["max_length"]:
                raise FlagError(f"{f['label']}: טקסט ארוך מדי")
            value = value.strip()
        elif kind == "names":
            if not isinstance(value, list) or len(value) > f["max_items"] or any(not isinstance(v, str) or len(v) > f["max_length"] for v in value):
                raise FlagError(f"{f['label']}: רשימה לא תקינה")
            value = tuple(v.strip() for v in value)
        elif kind == "choice":
            listed = f["choices"] if "choices" in f else f["choices_by_mode"].get(changes.get("mode", base["mode"]), [])
            if value not in [c["value"] for c in listed]:
                raise FlagError(f"{f['label']}: בחירה לא תקינה")
        base[key] = value
    return Options(**base)


def from_recipe(recipe: dict) -> dict:
    """A CRM version's recipe → the phone's settings. Same migrations as the PC's set_options, so a version opens alike on both."""
    d = recipe.get("options") or {}
    base = defaults()
    base.update({k: v for k, v in d.items() if k in base})
    if "first" in d and "cone_lock" not in d:
        base["cone_lock"] = "clip"  # saved before 5.10.0: its printed flags have the plain hole
    if base["cone_lock"] == "keyed":
        base["cone_lock"] = "ratchet"  # 5.10.0's keyed cone was replaced by the click-in one
    if base["mode"] not in MODES:
        base["mode"] = "joined"
    if base["export_part"] == "auto":
        base["export_part"] = "full" if base["full_system"] else "name"  # as the PC resolves it
    # shortcut: the PC's "Custom selection" of parts has no phone control; such a version reopens as the full system.
    if base["export_part"] not in part_choices(base["mode"]):
        base["export_part"] = "full"
    return {k: (list(base[k]) if isinstance(base[k], (list, tuple)) else base[k]) for k in editable()}


# Two engines: the live preview never waits behind a 15 s build.
_preview_lock, _build_lock = threading.Lock(), threading.Lock()
_engines: dict[str, Generator] = {}


def _engine(which: str) -> Generator:
    if which not in _engines:
        _engines[which] = Generator(data() / "fonts")
    return _engines[which]


def preview(changes: dict) -> dict:
    o = options(changes)
    with _preview_lock:
        g = _engine("preview")
        try:
            layout = g.layout(o)
        except ValueError as e:
            raise FlagError(str(e)) from None
        png = render_preview(g, layout)
    lo = layout["options"]
    return {
        "png": base64.b64encode(png).decode(),
        "width_mm": round(max(lo.logo_width, layout["width"]), 1),
        "effective_font_mm": round(layout["effective_font_mm"], 1),
    }


# Builds: one at a time (CPU), kept a day in data/builds/<id>.
_worker = ThreadPoolExecutor(max_workers=1)
BUILD_DAYS = 1


def _dir(build_id: str) -> Path:
    if not build_id or not all(c in "0123456789abcdef" for c in build_id):
        raise FlagError("מזהה בנייה לא תקין")
    return data() / "builds" / build_id


_state_lock = threading.Lock()  # the worker writes while the phone polls: never read a half-written file


def _state(d: Path, **kw) -> dict:
    p = d / "state.json"
    with _state_lock:
        state = json.loads(p.read_text(encoding="utf8")) if p.exists() else {}
        if kw:
            state.update(kw)
            p.write_text(json.dumps(state, ensure_ascii=False), encoding="utf8")
    return state


def _clean() -> None:
    root = data() / "builds"
    for d in root.glob("*") if root.exists() else []:
        if time.time() - d.stat().st_mtime > BUILD_DAYS * 86400:
            shutil.rmtree(d, ignore_errors=True)


def start_build(changes: dict) -> str:
    o = options(changes)
    _clean()
    build_id = uuid.uuid4().hex
    d = _dir(build_id)
    d.mkdir(parents=True)
    (d / "options.json").write_text(json.dumps(asdict(o), ensure_ascii=False), encoding="utf8")
    _state(d, state="building", at=time.time())
    _worker.submit(_build, d, o)
    return build_id


def _estimate(g: Generator, layout: dict) -> dict | None:
    """Price and time from Gift Factory's real rates (a copy in data/GiftFactory); None without them, never made-up numbers."""
    gf = data() / "GiftFactory"
    if not (gf / "rates.json").exists():
        return None
    e = business.estimate(business.grams(g.parts(layout), layout["options"].infill_percent), home=gf)
    e["sliced"] = False
    return e


def _build(d: Path, o: Options) -> None:
    try:
        with _build_lock:
            g = _engine("build")
            layout = g.layout(o)
            try:
                estimate = _estimate(g, layout)
            except Exception:  # noqa: BLE001  the pictures matter more than the quote
                log.exception("estimate failed")
                estimate = None
            (d / "spin.jpg").write_bytes(crm_link.spin(*scene(g.parts(layout), layout["options"])))
            try:
                # The flag on the microphone, as the PC's Send to CRM renders it.
                lo = layout["options"]
                full = g.layout(replace(lo, export_parts=("joined", "insert", "handle") if lo.mode in ONE_BODY else ("fixed", "name", "insert", "handle")))
                (d / "spin_asm.jpg").write_bytes(crm_link.spin(*scene(g.parts(full), full["options"])))
            except Exception:  # noqa: BLE001  a height the handle can't take: the plate view still goes
                log.info("no assembled view for %s", d.name)
        _state(d, state="built", estimate=estimate)
    except ValueError as e:
        _state(d, state="failed", code="M1", error=str(e))
    except Exception as e:  # noqa: BLE001
        log.exception("build failed")
        _state(d, state="failed", code="M2", error=str(e)[-500:])


def build(build_id: str) -> dict:
    d = _dir(build_id)
    if not d.exists():
        raise KeyError(build_id)
    return _state(d) | {"assembled": (d / "spin_asm.jpg").exists()}


def picture(build_id: str, assembled: bool) -> Path:
    p = _dir(build_id) / ("spin_asm.jpg" if assembled else "spin.jpg")
    if not p.exists():
        raise KeyError(build_id)
    return p


def crm() -> dict:
    return {"url": os.environ.get("CRM_URL", "").rstrip("/"), "key": os.environ.get("CRM_KEY", "")}


def start_send(build_id: str, request_id: str, note: str, uid: str = "", title: str = "") -> None:
    d = _dir(build_id)
    if _state(d).get("state") not in ("built", "send_failed"):
        raise FlagError("אפשר לשלוח רק דגל שנבנה, פעם אחת")
    _state(d, state="sending", step="bambu")
    _worker.submit(_send, d, request_id, note, uid, title)


def _notify(uid: str, title: str, body: str, data: dict) -> None:
    """A push to the phone that sent it (the user may have left the screen). Never fails the send."""
    if not uid:
        return
    try:
        from . import firebase, jobs

        doc = firebase.db().document(f"users/{uid}").get()
        jobs.send_to([(uid, doc.to_dict() or {})], "versions", title, body, data)
    except Exception:  # noqa: BLE001
        log.exception("push failed")


def _send(d: Path, request_id: str, note: str, uid: str = "", title: str = "") -> None:
    try:
        o = replace(Options(**{k: tuple(v) if isinstance(v, list) and KINDS.get(k) in (tuple, "tuple") else v
                               for k, v in json.loads((d / "options.json").read_text(encoding="utf8")).items()}), export_color="all")  # the client always gets the whole design
        path = d / "design.3mf"
        with _build_lock:
            g = _engine("build")
            export(g, o, path, detect_bambu(), d / "work")
            recipe = path.with_suffix(".json")
            r = json.loads(recipe.read_text(encoding="utf8"))
            r.update(crm_request=request_id, made_on="phone")
            recipe.write_text(json.dumps(r, ensure_ascii=False, indent=2), encoding="utf8")
            estimate = _estimate(g, g.layout(o))
        _state(d, step="upload")
        v = crm_link.send(crm(), request_id, dict(preview=path.with_suffix(".png"), model=path, recipe=recipe, spin=d / "spin.jpg", spin_asm=d / "spin_asm.jpg"), note, estimate)
        _state(d, state="sent", step=None, version=v.get("n"), version_id=v.get("id"))
        _notify(uid, f"גרסה {v.get('n')} עלתה ל-CRM", title, {"route": "/request", "id": request_id})
    except crm_link.CrmError as e:
        _state(d, state="send_failed", code="B2", error=str(e))
        _notify(uid, "השליחה ל-CRM נכשלה", f"{title} (קוד B2)", {"route": "/request", "id": request_id})
    except Exception as e:  # noqa: BLE001
        log.exception("send failed")
        _state(d, state="send_failed", code="B1", error=str(e)[-500:])
        _notify(uid, "השליחה ל-CRM נכשלה", f"{title} (קוד B1)", {"route": "/request", "id": request_id})
    finally:
        shutil.rmtree(d / "work", ignore_errors=True)


def requests_open() -> list[dict]:
    return crm_link.open_requests(crm())


def versions(request_id: str) -> list[dict]:
    """A request's versions, newest first: {id, n, state, note, source, createdAt, hasRecipe}."""
    try:
        return json.loads(crm_link._call(crm(), "GET", f"/fm/requests/{request_id}/versions", timeout=crm_link.QUICK))
    except crm_link.CrmError as e:
        # A CRM without the list route answers 404, or 405 (the same path takes POST): offer the last version alone.
        if not any(f"answered {c}" in str(e) for c in (404, 405)):
            raise
        r = next((x for x in requests_open() if x.get("id") == request_id), None)
        if not r or not r.get("latestVersionId"):
            raise crm_link.CrmError("ה-CRM עוד לא מחזיר את רשימת הגרסאות (עדכון CRM ממתין)") from None
        return [{"id": r["latestVersionId"], "n": r.get("latestVersion"), "hasRecipe": True,
                 "note": "הגרסה האחרונה (שאר הגרסאות יופיעו אחרי עדכון ה-CRM)"}]


def version(version_id: str) -> dict:
    return from_recipe(crm_link.recipe(crm(), version_id))


def health() -> dict:
    return {"engine": ENGINE_VERSION, "bambu": bool(detect_bambu()), "crm": bool(crm()["url"] and crm()["key"])}
