# flag-maker-mobile (מייקר דגלים): context

The phone app for Flag Maker's names flag. Built from `app-shell` (the make-an-app standard): Flutter
(Android + Web/iPad + Windows) and `server/` (FastAPI in Docker on homelab). Plan and phases:
`C:\claude projects\3d\Flag Maker\docs\phone-app-plan.md`. Design: https://claude.ai/artifact/1pHnebvpQDvwVGP6ohNwRm

- **The phone is a client only.** The server makes everything (live 2D preview, 3D spin pictures, the Bambu 3MF)
  with Flag Maker's own engine (`server/engine`, fetched at `server/ENGINE_REF`). The phone gets pictures only:
  no 3MF or model download, no printing. The 3MF goes from the server to the CRM.
- **Auth:** every `/api` route takes a Firebase ID token (JWT, `Authorization: Bearer`), checked by
  `app/firebase.py` (signature, project, expiry, verified email, allowlist in Firestore `config/access`).
- **CRM:** the server uses the PC's existing `X-Studio-Key` (`CRM_KEY` in `.env`). Never create a new key
  (`POST /studio/flagmaker-key` revokes the PC's). Reached on the CRM's Docker network (`print-studio_default`).
- **Same flag on PC and phone:** a version sent from either opens on the other (the recipe keeps all Options;
  `flags.from_recipe` applies the PC's `set_options` migrations). Bambu on the server = the PC's version (Dockerfile ARG).
- `lib/core/` = the standard from app-shell; keep it. Improvements to the core go back to app-shell.
- Decisions already made (don't re-ask): names flag only but all its desktop settings; allowlist = Alex only;
  undo/redo kept on the phone; name "מייקר דגלים", microphone-flag icon; navigation list → settings + live preview
  → 3D → send.
- No commit, release or homelab deploy without Alex's word. homelab user is `alex`; the CRM is
  `~/docker/print-studio`; this app goes to `~/docker/flag-maker-mobile` (port 8030, Funnel `:8443/flag-maker`).
- Keep green: `flutter analyze`, `flutter test`, `firestore-tests`, `server` pytest.
