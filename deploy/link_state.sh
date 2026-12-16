#!/bin/bash
# Liga as pastas baseline/ e raw/ do código ao volume persistente da VPS (/data).
# Roda no início do container e depois de cada "git reset" do cron: o reset recria
# baseline/ como pasta comum (vinda do git), e sem este passo o robô passaria a usar
# e gravar a "última versão boa" num lugar que some na próxima atualização do código.
#
# Também traz do git o que é CONFIGURAÇÃO mantida à mão (não dado coletado):
#  - canon.json: lista oficial de vereadores. Só é trocada se a do git for a do volume
#    com nomes novos acrescentados no fim (ex.: suplente que assumiu), porque os votos
#    guardados usam a posição de cada nome na lista.
#  - vereadores_extra.json: partido, gabinete, foto etc.
set -u
APP_DIR=${APP_DIR:-/opt/app}
STATE_DIR=${STATE_DIR:-/data}
cd "$APP_DIR"
mkdir -p "$STATE_DIR/baseline" "$STATE_DIR/raw"

if [ -d baseline ] && [ ! -L baseline ]; then
  if [ ! -f "$STATE_DIR/baseline/canon.json" ]; then
    cp -r baseline/. "$STATE_DIR/baseline/"
    echo "[$(date -u +%FT%TZ)] baseline inicial copiada da semente do repositório."
  else
    python3 - "$APP_DIR/baseline/canon.json" "$STATE_DIR/baseline/canon.json" <<'PY'
import json, shutil, sys
git_p, vol_p = sys.argv[1:3]
g = json.load(open(git_p, encoding='utf-8'))
v = json.load(open(vol_p, encoding='utf-8'))
if g == v or v[:len(g)] == g:
    pass  # iguais, ou a VPS já tem tudo o que está no git
elif g[:len(v)] == v:
    shutil.copy(git_p, vol_p)
    print('canon.json: acrescentados do repositório:', g[len(v):])
else:
    print('AVISO canon.json: a lista do repositório não é a da VPS com nomes acrescentados no fim; mantida a da VPS.')
PY
    [ -f baseline/vereadores_extra.json ] && cp baseline/vereadores_extra.json "$STATE_DIR/baseline/"
  fi
  rm -rf baseline
fi
[ -L baseline ] || ln -s "$STATE_DIR/baseline" baseline
[ -d raw ] && [ ! -L raw ] && rm -rf raw
[ -L raw ] || ln -s "$STATE_DIR/raw" raw
chmod +x deploy/*.sh
