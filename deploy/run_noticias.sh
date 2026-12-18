#!/bin/bash
# Equivalente ao job "noticias" do .github/workflows/noticias.yml.
# Não recoleta os dados pesados da Câmara/Prefeitura — só tenta atualizar as notícias.
# Se a coleta de notícias vier incompleta, a seção de notícias mantém o que já estava
# (baseline/noticias.json) e o resto do site segue igual. O site só deixa de ser
# republicado se a geração ou o teste no navegador falharem.
set -u
cd /opt/app
echo "=== $(date -u +%FT%TZ) noticias: início ==="

# O feed de notícias da Câmara (www.camara.rio) manda a cadeia de certificados incompleta,
# igual aos servidores de dados. Sem este pacote, o Python recusa a conexão e o feed da
# Câmara falha em TODA rodada. Só exporta se o pacote foi montado de verdade: apontar para
# um arquivo inexistente faria todos os outros feeds (que funcionam) falharem também.
pipeline/montar_certificados.sh /tmp/ca-camara.pem > /tmp/certs_noticias.log 2>&1
echo "--- certificados (diagnóstico) ---"
cat /tmp/certs_noticias.log
if [ -s /tmp/ca-camara.pem ]; then
  export REQUESTS_CA_BUNDLE=/tmp/ca-camara.pem
  export CURL_CA_BUNDLE=/tmp/ca-camara.pem
else
  echo "AVISO: pacote não foi montado; seguindo com os certificados padrão."
fi
echo "--- fim certificados ---"

# Pasta de trabalho própria e vazia: raw/ na VPS é persistente e pode guardar a coleta de
# uma rodada "atualizar" que falhou ou reprovou. Sem isto, o build usaria esses dados não
# conferidos e o update_baseline.py os gravaria como "última versão boa".
RAW=/tmp/raw_noticias
rm -rf /tmp/raw_noticias && mkdir -p /tmp/raw_noticias
python pipeline/collect_noticias.py "$RAW" || echo "coleta de notícias deu erro (seguindo com as últimas boas)"
python pipeline/validate_noticias.py "$RAW" baseline "$RAW/relatorio_noticias.md"
cat "$RAW/relatorio_noticias.md" 2>/dev/null

rm -rf /tmp/_site_new
python pipeline/build.py "$RAW" /tmp/_site_new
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
python pipeline/update_baseline.py "$RAW" baseline
echo "=== $(date -u +%FT%TZ) noticias: OK — site republicado ==="
