"""Confere o ritmo e a espera por recusa do common.get (sem tocar na internet).

Sobe um servidor local e aponta common.APL para ele, porque o ritmo só vale para o
servidor da Câmara. Os tempos são encurtados para o teste rodar rápido.
"""
import sys, os, time, threading
from http.server import BaseHTTPRequestHandler, HTTPServer

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'pipeline'))
import common

CODIGO = [200]
BATIDAS = []


class H(BaseHTTPRequestHandler):
    def do_GET(self):
        BATIDAS.append(time.monotonic())
        c = CODIGO[0]
        self.send_response(c)
        self.send_header('Content-Type', 'text/plain')
        self.end_headers()
        self.wfile.write(b'ok')

    def log_message(self, *a):
        pass


srv = HTTPServer(('127.0.0.1', 0), H)
base = 'http://127.0.0.1:%d/' % srv.server_address[1]
threading.Thread(target=srv.serve_forever, daemon=True).start()

common.APL = base
common.PAUSA_APL = 0.3
common.ESPERAS_RECUSA = (1, 2)
common.ESPERA_MAX_TOTAL = 3

s = common.sessao()

# 1) pedidos ao servidor da Câmara saem espaçados, mesmo vindo de várias linhas ao mesmo tempo
BATIDAS.clear()
CODIGO[0] = 200
ths = [threading.Thread(target=lambda: common.get(s, base + 'x')) for _ in range(6)]
t0 = time.monotonic()
[t.start() for t in ths]
[t.join() for t in ths]
assert len(BATIDAS) == 6, BATIDAS
folgas = [b - a for a, b in zip(sorted(BATIDAS), sorted(BATIDAS)[1:])]
assert all(f >= common.PAUSA_APL - 0.05 for f in folgas), folgas
print('ritmo ok: 6 pedidos, menor intervalo %.2fs (mínimo %.2fs)' % (min(folgas), common.PAUSA_APL))

# 2) recusa: espera, respeita o teto total e desiste em vez de ficar sem fim
BATIDAS.clear()
CODIGO[0] = 403
common._espera_gasta[0] = 0.0
t0 = time.monotonic()
try:
    common.get(s, base + 'y')
    raise AssertionError('deveria ter falhado com 403')
except RuntimeError as e:
    assert 'HTTP 403' in str(e), e
gasto = time.monotonic() - t0
assert common.ESPERA_MAX_TOTAL <= gasto <= common.ESPERA_MAX_TOTAL + 40, gasto
print('recusa ok: desistiu em %.1fs, dentro do teto de %ss + tentativas normais' % (gasto, common.ESPERA_MAX_TOTAL))

# 3) gasto o teto, cada pedido seguinte falha na hora: uma coleta com centenas de
#    documentos não pode levar horas só repetindo tentativas contra um servidor que recusa
BATIDAS.clear()
t0 = time.monotonic()
try:
    common.get(s, base + 'z')
    raise AssertionError('deveria ter falhado')
except RuntimeError as e:
    assert 'desistiu de esperar' in str(e), e
gasto = time.monotonic() - t0
assert gasto < 2, 'pedido seguinte deveria falhar na hora, levou %.1fs' % gasto
assert len(BATIDAS) == 1, 'deveria ter batido no servidor uma vez só: %d' % len(BATIDAS)
print('desistência ok: pedido seguinte falhou em %.2fs, com 1 acesso ao servidor' % gasto)

# 4) outros servidores não passam pelo ritmo nem pela espera longa
BATIDAS.clear()
outro = base.replace('http://127.0.0.1', 'http://localhost')
t0 = time.monotonic()
try:
    common.get(s, outro + 'w')
except RuntimeError:
    pass
assert time.monotonic() - t0 < 40, 'servidor fora da Câmara não deveria esperar minutos'
print('fora da Câmara ok: segue como antes')

srv.shutdown()
print('ritmo: todos os testes passaram')
