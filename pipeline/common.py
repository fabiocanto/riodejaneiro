import re, unicodedata, time, threading, requests
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry

APL = "https://aplicnt.camara.rj.gov.br/APL/Legislativos/"
UA = "riodejaneiro-dados/1.0 (+https://github.com/fabiocanto/riodejaneiro; leitura de dados publicos)"

# Ritmo com o servidor de proposições e votações da Câmara (aplicnt). Ele passou a recusar
# (HTTP 403) quando a coleta sai sempre do mesmo endereço, como acontece desde que o site
# saiu do GitHub e foi para a VPS. Antes a coleta disparava 5 a 8 pedidos ao mesmo tempo,
# sem nenhuma pausa. Agora os pedidos a ESSE servidor saem em fila, um por vez, com um
# intervalo mínimo entre eles, e uma recusa faz o robô esperar minutos antes de insistir.
# Os outros servidores (camara.rio, Prefeitura, feeds de notícias) não passam por isto.
PAUSA_APL = 1.0                      # segundos entre dois pedidos ao servidor da Câmara
ESPERAS_RECUSA = (60, 180, 300)      # espera, em segundos, depois de cada recusa
ESPERA_MAX_TOTAL = 900               # teto de espera por recusa na coleta inteira (15 min),
                                     # para que um bloqueio prolongado não deixe a rodada sem fim


def sessao():
    s = requests.Session()
    s.headers['User-Agent'] = UA
    # 429 fica fora da lista: quem trata "pedimos rápido demais" é o get() abaixo, que
    # espera minutos. Aqui a repetição é rápida e só serve para erro passageiro de servidor.
    r = Retry(total=3, connect=2, read=2, backoff_factor=1.5, status_forcelist=(500, 502, 503, 504), allowed_methods=("GET",))
    s.mount('https://', HTTPAdapter(max_retries=r, pool_maxsize=16))
    return s


_trava_ritmo = threading.Lock()
_ultimo_pedido = [0.0]
_trava_recusa = threading.Lock()
_espera_gasta = [0.0]


def _esperar_a_vez(url):
    """Segura o pedido até completar PAUSA_APL desde o anterior ao mesmo servidor."""
    if not url.startswith(APL):
        return
    with _trava_ritmo:
        falta = PAUSA_APL - (time.monotonic() - _ultimo_pedido[0])
        if falta > 0:
            time.sleep(falta)
        _ultimo_pedido[0] = time.monotonic()


def _espera_por_recusa(n):
    """Quanto esperar depois da n-ésima recusa, respeitando o teto da coleta inteira. 0 = desistir."""
    with _trava_recusa:
        restante = ESPERA_MAX_TOTAL - _espera_gasta[0]
        if restante <= 0:
            return 0
        espera = min(ESPERAS_RECUSA[min(n, len(ESPERAS_RECUSA) - 1)], restante)
        _espera_gasta[0] += espera
        return espera


def get(s, url, tries=4, timeout=(10, 45)):
    """GET com tentativas; devolve texto. Levanta erro se não conseguir (a coleta então falha e não publica)."""
    last = None
    recusas = 0
    tentativa = 0
    while tentativa < tries:
        _esperar_a_vez(url)
        try:
            r = s.get(url, timeout=timeout)
            if r.status_code == 200:
                return decodificar(r.content)
            last = 'HTTP %s' % r.status_code
            # 403/429 do servidor da Câmara = pedimos rápido demais ou o endereço está
            # bloqueado. Insistir na hora só piora; espera-se minutos, sem gastar tentativa.
            if r.status_code in (403, 429) and url.startswith(APL):
                espera = _espera_por_recusa(recusas)
                if espera:
                    print('RITMO: servidor da Câmara recusou (%s); esperando %ds' % (last, espera), flush=True)
                    recusas += 1
                    time.sleep(espera)
                    continue
                # Esperamos o que havia para esperar e o servidor continua recusando.
                # Insistir agora só alonga a rodada: desiste deste pedido na hora. A coleta
                # conta a falha, a trava reprova e o site segue na última versão boa.
                raise RuntimeError('falha ao baixar %s: %s (servidor recusando; o robô desistiu de esperar)' % (url, last))
        except requests.RequestException as e:
            last = str(e)
        tentativa += 1
        if tentativa < tries:
            time.sleep(3 * tentativa)
    raise RuntimeError('falha ao baixar %s: %s' % (url, last))


def decodificar(b):
    try:
        return b.decode('utf-8')
    except UnicodeDecodeError:
        return b.decode('cp1252', errors='replace')


def norm_name(s):
    s = ''.join(c for c in unicodedata.normalize('NFD', s) if unicodedata.category(c) != 'Mn')
    s = re.sub(r'^(VEREADOR(?:A)?\s+)', '', s.strip().upper())
    return re.sub(r'\s+', ' ', s)
# coletores testados em 14/11/2026
# tentativa 09:30Z
