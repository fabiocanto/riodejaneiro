#!/bin/bash
# Chamado pelo cron da VPS: atualiza o código a partir do GitHub, religa os dados
# persistentes e roda a tarefa pedida (atualizar | noticias).
# uso: deploy/cron_run.sh atualizar|noticias
set -u
cd "${APP_DIR:-/opt/app}"
# tira só os links (não os dados do volume) antes de atualizar o código
rm -f baseline raw
git fetch -q --depth 1 origin main && git reset -q --hard origin/main \
  || echo "[$(date -u +%FT%TZ)] AVISO: não consegui atualizar o código; seguindo com a versão atual."
bash deploy/link_state.sh
exec bash "deploy/run_$1.sh"
