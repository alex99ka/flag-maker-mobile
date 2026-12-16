#!/usr/bin/env bash
# From the PC, repo root: copies server/ and the engine (Flag Maker at ENGINE_REF) to homelab and rebuilds.
# Only with Alex's OK. .env and data/ on the server are never touched.
set -euo pipefail
HOST=${HOST:-alex@192.168.1.227}; KEY=${KEY:-$HOME/.ssh/pi5}; DIR=docker/flag-maker-mobile
REF=$(cat server/ENGINE_REF); ENGINE_REPO=${ENGINE_REPO:-"../Flag Maker"}
ssh -i "$KEY" "$HOST" "mkdir -p $DIR/data && test -f $DIR/.env" || { echo "Create ~/$DIR/.env first (README)"; exit 1; }
git archive HEAD:server | ssh -i "$KEY" "$HOST" "tar -x -C $DIR"
git -C "$ENGINE_REPO" archive "$REF" app ':(exclude)app/tests' ':(exclude)app/tools/*.exe' | ssh -i "$KEY" "$HOST" "rm -rf $DIR/engine && mkdir $DIR/engine && tar -x -C $DIR/engine"
# The 3D screen's quote: a read-only copy of Gift Factory's rates and spools from this PC, refreshed on every deploy.
# shortcut: as fresh as the last deploy; add a sync job if prices start changing often.
LOCAL=$(cygpath "${LOCALAPPDATA:-}" 2>/dev/null || echo "${LOCALAPPDATA:-}")
if [ -f "$LOCAL/GiftFactory/rates.json" ]; then
  (cd "$LOCAL/GiftFactory" && tar -cf - rates.json $([ -f spools.json ] && echo spools.json)) | ssh -i "$KEY" "$HOST" "mkdir -p $DIR/data/GiftFactory && tar -x -C $DIR/data/GiftFactory"
fi
# Once: the PC's "my defaults" seed the phone's; after that the phone's "save as my defaults" owns data/defaults.json.
if [ -f "$LOCAL/InterviewFlagMaker/settings.json" ] && ssh -i "$KEY" "$HOST" "test ! -f $DIR/data/defaults.json"; then
  python -c "import json,sys;print(json.dumps(json.load(open(sys.argv[1],encoding='utf8')).get('defaults',{})))" "$LOCAL/InterviewFlagMaker/settings.json" | ssh -i "$KEY" "$HOST" "cat > $DIR/data/defaults.json"
fi
ssh -i "$KEY" "$HOST" "cd $DIR && docker compose up -d --build && sleep 5 && curl -fsS http://127.0.0.1:8030/health"
