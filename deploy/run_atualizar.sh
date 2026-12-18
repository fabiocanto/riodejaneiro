#!/bin/bash
# Equivalente ao job "atualizar" do .github/workflows/atualizar.yml.
# Se qualquer coleta falhar ou a trava de qualidade (validate.py) reprovar,
# ESTE SCRIPT SAI SEM TOCAR em /site: o site publicado continua a última versão boa.
set -u
cd /opt/app
echo "=== $(date -u +%FT%TZ) atualizar: início ==="

export REQUESTS_CA_BUNDLE=/tmp/ca-camara.pem
export CURL_CA_BUNDLE=/tmp/ca-camara.pem
pipeline/montar_certificados.sh /tmp/ca-camara.pem > /tmp/certs.log 2>&1
echo "--- certificados (diagnóstico) ---"
cat /tmp/certs.log
echo "--- fim certificados ---"

mkdir -p raw
# raw/ é persistente na VPS: apaga a coleta da rodada anterior, para que um coletor que
# falhe hoje não deixe para trás arquivos velhos que pareçam desta rodada.
rm -f raw/presenca.json raw/props.json raw/props_estat.json raw/votos.json raw/votos_debug.json \
      raw/relatorio.md raw/prefeitura_ok raw/noticias_ok
cp baseline/canon.json raw/canon.json
cp baseline/votos_cache.json raw/votos_cache.json 2>/dev/null || true

python pipeline/collect_presenca.py raw/presenca.json 2> raw/erro_presenca.log
rc_presenca=$?
python pipeline/collect_props.py baseline/canon.json raw/props.json raw/props_estat.json 2> raw/erro_props.log
rc_props=$?
python pipeline/collect_votos.py baseline/canon.json raw/votos_cache.json raw/votos.json 2> raw/erro_votos.log
rc_votos=$?
if [ -f raw/votos_debug.json ]; then
  echo "--- votos descartados nesta rodada: motivos (diagnóstico) ---"
  python3 -c "
import json, collections
d = json.load(open('raw/votos_debug.json', encoding='utf-8'))
c = collections.Counter()
for item in d:
    ms = item.get('motivo') or ['sem motivo']
    for m in ms:
        chave = m.split(':', 1)[0] if ':' in m else m
        c[chave] += 1
for k, n in c.most_common(10):
    print('MOTIVO_DESCARTE: %d x %s' % (n, k))
print('MOTIVO_DESCARTE: total nesta amostra (max 150):', len(d))
"
  echo "--- fim motivos de descarte ---"
fi
# Prefeitura é melhor-esforço: problema aqui não deve travar a publicação da Câmara.
python pipeline/collect_prefeitura.py raw 2> raw/erro_prefeitura.log
python pipeline/validate_prefeitura.py raw baseline raw/relatorio_prefeitura.md || true

if [ "$rc_presenca" -ne 0 ] || [ "$rc_props" -ne 0 ] || [ "$rc_votos" -ne 0 ]; then
  echo "=== $(date -u +%FT%TZ) atualizar: COLETA FALHOU (presenca=$rc_presenca props=$rc_props votos=$rc_votos) — site mantém última versão boa ==="
  cat raw/erro_presenca.log raw/erro_props.log raw/erro_votos.log 2>/dev/null
  exit 1
fi

python pipeline/validate.py raw baseline raw/relatorio.md
rc_validate=$?
if [ "$rc_validate" -ne 0 ]; then
  echo "=== $(date -u +%FT%TZ) atualizar: TRAVA DE QUALIDADE REPROVOU — site mantém última versão boa ==="
  echo "--- motivo(s) (seção Erros do relatório) ---"
  awk '/^## Erros/{f=1; next} /^## /{f=0} f && NF' raw/relatorio.md | sed 's/^/ERRO_VALIDACAO: /'
  echo "--- fim dos motivos ---"
  exit 1
fi

rm -rf /tmp/_site_new
python pipeline/build.py raw /tmp/_site_new
if [ $? -ne 0 ]; then
  echo "=== $(date -u +%FT%TZ) atualizar: GERAÇÃO DO SITE FALHOU — site mantém última versão boa ==="
  exit 1
fi

python tests/smoke.py /tmp/_site_new
if [ $? -ne 0 ]; then
  echo "=== $(date -u +%FT%TZ) atualizar: TESTE NO NAVEGADOR (smoke) FALHOU — site mantém última versão boa ==="
  exit 1
fi

# só agora, com tudo validado e testado, troca o site publicado
rsync -a --delete /tmp/_site_new/ /site/
python pipeline/update_baseline.py raw baseline
echo "=== $(date -u +%FT%TZ) atualizar: OK — site publicado com dados novos ==="
