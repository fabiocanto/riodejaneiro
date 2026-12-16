# Vereadores do Rio — o que cada um faz

Site em português simples, só com dados oficiais da Câmara Municipal do Rio de Janeiro
([camara.rio](https://www.camara.rio)): faltas por mês, propostas apresentadas e votos.
Cada número tem um link para a fonte. O site não dá nota nem opina.

## Como o site se atualiza sozinho

O site fica em **https://radarcarioca.com.br**, servido por uma VPS da Hostinger (projeto Docker `radarcarioca`,
arquivos em `deploy/`). O contêiner `builder` roda os dados **todo dia às 05:47 (Brasília)** — fora da janela
(0h–4h) em que os servidores da Câmara costumam ficar fora do ar — e as notícias às 06:07 e 16:07.
Antes de cada rodada ele baixa a versão mais nova deste repositório. O contêiner `web` (Caddy) serve o site com HTTPS automático.

1. **Coleta de novo** na Câmara (`pipeline/collect_*.py`): faltas mensais, listas de proposições e transcrições de votações nominais.
2. **Trava de qualidade** (`pipeline/validate.py`): compara com a última versão boa guardada na VPS (`baseline/`).
   Reprova, e **nada é publicado**, se, por exemplo: faltar algum mês que já existia; o último mês vier com poucos vereadores;
   alguma lista de propostas encolher mais de 0,5% ou crescer mais de 10% de uma vez; as moções não baterem com o maior número oficial;
   mais de 3% das propostas ficarem sem autor reconhecido; as votações já publicadas vierem diferentes (>2%) ou sumirem;
   aparecer um vereador desconhecido; o total de faltas não bater (`Total = Faltas − Abonadas`).
3. **Gera o site** (`pipeline/build.py`) e **abre num navegador de verdade** (`tests/smoke.py`): todos os nomes de `baseline/canon.json`, abas, busca, nenhum erro.
4. **Publica** e grava a coleta como nova "última versão boa".

Se qualquer passo falhar, o site continua exatamente como estava. O motivo aparece nos logs do projeto no Docker Manager da Hostinger.
O fluxo `.github/workflows/uptime.yml` confere a cada 2 horas se o site responde e abre um aviso (issue) se cair.
Os fluxos antigos do GitHub (`atualizar.yml`, `noticias.yml`) estão desligados.

## Quando o robô bloquear

Abra a execução em *Actions*, leia o relatório. Se a Câmara só mudou o jeito de publicar e o dado novo está certo,
ajuste os limites no topo de `pipeline/validate.py` (ou rode à mão marcando **aceitar**, que só relaxa a comparação de votos).
Um vereador novo (suplente que assume) precisa ser acrescentado em `baseline/canon.json`.

## Regras de agrupamento das propostas

Estão em `pipeline/classify.py` (igual para todos os vereadores) e descritas no próprio site em "Como agrupamos".
Rua e bairro são extraídos do texto da proposta por `pipeline/ext.py` (aproximado).

## Testes

```
pip install -r requirements.txt && python -m playwright install chromium
python tests/test_parsers.py
python pipeline/build.py <pasta com presenca.json, props.json, votos.json> _site && python tests/smoke.py _site
```
