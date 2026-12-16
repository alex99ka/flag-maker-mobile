"""The Flag Maker routes. The engine is real (preview, build); Bambu and the CRM are replaced, except in
check_server_engine (engine repo), which runs the real Bambu."""

import json
import os
import time

os.environ.setdefault("GOOGLE_CLOUD_PROJECT", "demo-flag-maker")
os.environ.setdefault("GITHUB_REPO", "alex99ka/flag-maker-mobile")
os.environ["RUN_JOBS"] = "0"

import pytest
from fastapi.testclient import TestClient

from app import firebase, flags, main

ALEX = {"uid": "u1", "email": "alex@example.com", "email_verified": True}


@pytest.fixture
def client(tmp_path, monkeypatch):
    monkeypatch.setenv("DATA_DIR", str(tmp_path))
    monkeypatch.setenv("CRM_URL", "http://crm.test")
    monkeypatch.setenv("CRM_KEY", "k")
    main._calls.clear()
    main.app.dependency_overrides[firebase.current_user] = lambda: ALEX
    yield TestClient(main.app)
    main.app.dependency_overrides.clear()


def wait(client, build_id, until):
    for _ in range(600):
        b = client.get(f"/api/builds/{build_id}").json()
        if b["state"] in until:
            return b
        time.sleep(0.1)
    raise AssertionError(b)


@pytest.mark.parametrize("path", ["/api/schema", "/api/requests", "/api/builds/ab", "/api/versions/v1"])
def test_every_api_route_needs_a_token(tmp_path, monkeypatch, path):
    monkeypatch.setenv("DATA_DIR", str(tmp_path))
    assert TestClient(main.app).get(path).status_code in (401, 403)


def test_a_bad_token_is_401(monkeypatch):
    def bad(*_a, **_k):
        raise firebase.auth.InvalidIdTokenError("bad")

    monkeypatch.setattr(firebase.auth, "verify_id_token", bad)
    r = TestClient(main.app).post("/api/preview", json={"options": {}}, headers={"Authorization": "Bearer x.y.z"})
    assert r.status_code == 401


def test_schema_has_every_section_and_valid_defaults(client):
    s = client.get("/api/schema").json()
    assert [x["id"] for x in s["sections"]] == ["names", "sizes", "position", "handle", "print"]
    keys = {f["key"] for x in s["sections"] for f in x["fields"]}
    assert set(s["defaults"]) == keys and s["defaults"]["mode"] == "joined"
    flags.options(s["defaults"])  # the defaults pass the phone's own checks


@pytest.mark.parametrize("bad", [
    {"nope": 1}, {"font_mm": 30}, {"font_mm": True}, {"heart": "yes"}, {"first": "א" * 41},
    {"mode": "square"}, {"export_part": "handle_test_x"}, {"more_names": ["a"] * 5}, {"logo_width": "200"},
])
def test_untrusted_settings_are_refused(client, bad):
    r = client.post("/api/preview", json={"options": bad})
    assert r.status_code == 422, bad


def test_live_preview_is_a_png(client):
    r = client.post("/api/preview", json={"options": {"first": "אלכס", "second": "אביטל", "logo_width": 200}})
    assert r.status_code == 200
    import base64
    assert base64.b64decode(r.json()["png"])[:8] == b"\x89PNG\r\n\x1a\n" and r.json()["width_mm"] >= 200


def test_a_design_the_engine_refuses_says_why(client):
    long = "אלכסנדר אלכסנדר"
    r = client.post("/api/preview", json={"options": {"first": long, "second": long}})
    assert r.status_code == 422 and r.json()["detail"]["code"] == "M1" and r.json()["detail"]["message"]


def test_build_then_send_once(client, monkeypatch, tmp_path):
    bid = client.post("/api/builds", json={"options": {"first": "דנה", "second": "יואב"}}).json()["id"]
    b = wait(client, bid, ("built", "failed"))
    assert b["state"] == "built", b
    jpg = client.get(f"/api/builds/{bid}/spin.jpg")
    assert jpg.status_code == 200 and jpg.content[:2] == b"\xff\xd8"

    def fake_export(g, o, path, bambu, work):
        assert o.export_color == "all"
        path.write_bytes(b"3mf")
        path.with_suffix(".png").write_bytes(b"png")
        path.with_suffix(".json").write_text(json.dumps({"options": {}}), encoding="utf8")

    sent, pushes = {}, []
    monkeypatch.setattr(flags, "_notify", lambda *a: pushes.append(a))
    monkeypatch.setattr(flags, "export", fake_export)
    monkeypatch.setattr(flags.crm_link, "send", lambda cfg, rid, files, note, est: sent.update(cfg=cfg, rid=rid, files=files, note=note, est=est) or {"n": 3, "id": "v3"})
    assert client.post(f"/api/builds/{bid}/send", json={"request_id": "r1", "note": "היי", "title": "דנה & יואב"}).status_code == 200
    b = wait(client, bid, ("sent", "send_failed"))
    assert b["state"] == "sent" and b["version"] == 3, b
    assert sent["cfg"] == {"url": "http://crm.test", "key": "k"} and sent["rid"] == "r1" and sent["note"] == "היי"
    assert sent["est"] is None  # no Gift Factory rates on the server: no made-up prices
    recipe = json.loads(sent["files"]["recipe"].read_text(encoding="utf8"))
    assert recipe["crm_request"] == "r1" and recipe["made_on"] == "phone"
    assert set(sent["files"]) == {"preview", "model", "recipe", "spin", "spin_asm"}
    assert [p[1:3] for p in pushes] == [("גרסה 3 עלתה ל-CRM", "דנה & יואב")] and pushes[0][0]  # to the sender
    assert client.post(f"/api/builds/{bid}/send", json={"request_id": "r1"}).status_code == 409  # once


def test_build_ids_cannot_reach_other_files(client):
    for bad in ["..", "..%2F..%2Fetc", "ABC", "x"]:
        assert client.get(f"/api/builds/{bad}").status_code in (404, 405)


def test_a_crm_version_reopens_like_on_the_pc():
    old = flags.from_recipe({"options": {"first": "שירה", "second": "אלמוג"}})
    assert old["cone_lock"] == "clip" and old["first"] == "שירה"  # before 5.10.0: the plain hole
    assert flags.from_recipe({"options": {"cone_lock": "keyed"}})["cone_lock"] == "ratchet"
    flags.options(old)


def test_crm_down_is_a_clear_error(client, monkeypatch):
    def down(_cfg):
        raise flags.crm_link.CrmError("Could not reach the CRM")

    monkeypatch.setattr(flags.crm_link, "open_requests", down)
    r = client.get("/api/requests")
    assert r.status_code == 502 and r.json()["detail"]["code"] == "B2"


def test_previews_are_rate_limited(client, monkeypatch):
    monkeypatch.setattr(flags, "preview", lambda _o: {"png": ""})
    codes = [client.post("/api/preview", json={"options": {}}).status_code for _ in range(21)]
    assert codes[:20] == [200] * 20 and codes[20] == 429


def test_save_as_my_defaults_keeps_names_per_design(client, tmp_path):
    before = client.get("/api/schema").json()["defaults"]
    wider = before["names_width"] + 1
    r = client.put("/api/defaults", json={"options": {"names_width": wider, "first": "דנה"}})
    assert r.status_code == 200 and r.json()["defaults"]["names_width"] == wider
    after = client.get("/api/schema").json()["defaults"]
    assert after["names_width"] == wider and after["first"] == before["first"]  # names are never a default
    saved = json.loads((tmp_path / "defaults.json").read_text(encoding="utf8"))
    assert "first" not in saved and "export_part" not in saved
    assert client.put("/api/defaults", json={"options": {"names_width": 99999}}).status_code == 422  # checked like a design


def test_versions_list_and_a_crm_without_the_route(client, monkeypatch):
    rows = [{"id": "v2", "n": 2, "hasRecipe": True}, {"id": "v1", "n": 1, "hasRecipe": False}]
    calls = []
    monkeypatch.setattr(flags.crm_link, "_call", lambda cfg, m, path, **kw: calls.append(path) or json.dumps(rows).encode())
    assert client.get("/api/requests/r1/versions").json() == rows and calls == ["/fm/requests/r1/versions"]
    assert client.get("/api/requests/r..1/versions").status_code == 404

    def old_crm(*a, **kw):
        raise flags.crm_link.CrmError("The CRM answered 405: Method Not Allowed")

    monkeypatch.setattr(flags.crm_link, "_call", old_crm)
    monkeypatch.setattr(flags.crm_link, "open_requests", lambda cfg: [{"id": "r1", "latestVersion": 5, "latestVersionId": "v5"}, {"id": "r2", "latestVersion": 0}])
    only = client.get("/api/requests/r1/versions").json()
    assert [(v["id"], v["n"], v["hasRecipe"]) for v in only] == [("v5", 5, True)]  # the last one, until the CRM lists them
    r = client.get("/api/requests/r2/versions")
    assert r.status_code == 502 and "עוד לא" in r.json()["detail"]["message"]


def test_the_build_carries_a_quote_only_with_gift_factory_rates(client, tmp_path):
    (tmp_path / "GiftFactory").mkdir()
    (tmp_path / "GiftFactory" / "rates.json").write_text("{}", encoding="utf8")
    bid = client.post("/api/builds", json={"options": {"first": "דנה"}}).json()["id"]
    b = wait(client, bid, ("built", "failed"))
    assert b["state"] == "built" and b["estimate"]["printMinutes"] >= 1 and b["estimate"]["grams"] > 0, b
