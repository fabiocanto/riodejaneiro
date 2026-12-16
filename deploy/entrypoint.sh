#!/bin/bash
# Entrypoint do container "builder" (VPS Hostinger) do site carrapeta/radarcarioca.
# Atualiza o código deste repositório, instala dependências, agenda o cron nos mesmos
# horários do .github/workflows e já roda uma coleta/publicação inicial.
# Este arquivo faz parte do repositório e é buscado a cada reinício do container, então
# atualizar os scripts aqui (e dar push) já vale para o próximo restart do container.
set -u

APP_DIR=/opt/app
STATE_DIR=/data
SITE_DIR=/site

mkdir -p "$STATE_DIR/baseline" "$STATE_DIR/raw" "$SITE_DIR" /var/log/site

echo "[$(date -u +%FT%TZ)] preparando ambiente..."
apt-get update -qq
apt-get install -y -qq --no-install-recommends cron rsync openssl curl ca-certificates libatomic1 >/tmp/apt.log 2>&1 \
  || { echo "ERRO no apt-get:"; tail -20 /tmp/apt.log; }

cd "$APP_DIR"
pip install --no-cache-dir -q -r requirements.txt
python -m playwright install --with-deps chromium >/tmp/playwright-install.log 2>&1 \
  && echo "[$(date -u +%FT%TZ)] navegador do Playwright instalado." \
  || { echo "ERRO instalando o navegador do Playwright:"; tail -30 /tmp/playwright-install.log; }

bash deploy/link_state.sh

# cron nos mesmos horários UTC do .github/workflows (47 8 = atualizar ; 7 9 e 7 19 = notícias)
cat > /etc/cron.d/site <<CRON
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
47 8 * * * root /opt/app/deploy/cron_run.sh atualizar >> /var/log/site/atualizar.log 2>&1
7 9 * * * root /opt/app/deploy/cron_run.sh noticias >> /var/log/site/noticias.log 2>&1
7 19 * * * root /opt/app/deploy/cron_run.sh noticias >> /var/log/site/noticias.log 2>&1
CRON
chmod 0644 /etc/cron.d/site
/usr/sbin/cron

echo "[$(date -u +%FT%TZ)] cron agendado. Rodando a primeira coleta/publicação agora..."
cd "$APP_DIR" && ./deploy/run_atualizar.sh >> /var/log/site/atualizar.log 2>&1
echo "[$(date -u +%FT%TZ)] primeira rodada terminou (ver /var/log/site/atualizar.log). Container segue de pé para o cron."

touch /var/log/site/noticias.log
tail -n +1 -F /var/log/site/atualizar.log /var/log/site/noticias.log
