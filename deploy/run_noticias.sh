#!/bin/bash
# Equivalente ao job "noticias" do .github/workflows/noticias.yml.
# Não recoleta os dados pesados da Câmara/Prefeitura — só tenta atualizar as notícias.
# Se a coleta de notícias vier incompleta, a seção de notícias mantém o que já estava
# (baseline/noticias.json) e o resto do site segue igual. O site só deixa de ser
# republicado se a geração ou o teste no navegador falharem.
set -u
cd /opt/app
echo "=== $(date -u +%FT%TZ) noticias: início ==="

mkdir -p raw
python pipeline/collect_noticias.py raw || echo "coleta de notícias deu erro (seguindo com as últimas boas)"
python pipeline/validate_noticias.py raw baseline raw/relatorio_noticias.md
cat raw/relatorio_noticias.md 2>/dev/null

rm -rf /tmp/_site_new
python pipeline/build.py raw /tmp/_site_new
if [ $? -ne 0 ]; then
  echo "=== $(date -u +%FT%TZ) noticias: GERAÇÃO DO SITE FALHOU — site mantém última versão boa ==="
  exit 1
fi

python tests/smoke.py /tmp/_site_new
if [ $? -ne 0 ]; then
  echo "=== $(date -u +%FT%TZ) noticias: TESTE NO NAVEGADOR (smoke) FALHOU — site mantém última versão boa ==="
  exit 1
fi

rsync -a --delete /tmp/_site_new/ /site/
python pipeline/update_baseline.py raw baseline
echo "=== $(date -u +%FT%TZ) noticias: OK — site republicado ==="
