#!/usr/bin/env bash
# =============================================================================
# Validacao ponta a ponta de POST /api/v1/measurement/ com JWT real.
# Os 8 casos do briefing da rodada 1 (contexto/desenvolvimento/tarefa-backend-rodada-1.md).
#
# Uso:
#   bash valida_measurement.sh [BASE_URL]
#   BASE_URL default: http://127.0.0.1:8000
#
# Pre-requisito: backend de pe. Na pasta VIzo/:  docker compose up -d
#
# Cria o proprio usuario, com e-mail datado, entao pode rodar quantas vezes
# quiser sem colidir. Nao apaga nada.
#
# Portavel entre Git Bash (Windows) e bash (Linux): o `python` do Windows nao
# entende caminhos MSYS (/c/...), por isso o helper `pth` converte via cygpath
# quando ele existe.
# =============================================================================
set -u

BASE="${1:-http://127.0.0.1:8000}"
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Converte um caminho para a forma que o interpretador Python local entende.
pth () { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi; }

PAYLOAD="$(pth "$AQUI/payload_measurement_v2.json")"
W="$(pth "$TMP")"

STAMP=$(date +%Y%m%d%H%M%S)
EMAIL="alicerce.r1.${STAMP}@vizo.local"
# Senha dos usuarios de teste. NAO ha senha no arquivo: por padrao uma aleatoria
# e gerada por execucao (os usuarios sao descartaveis). Para fixar uma, exporte
# VIZO_TEST_PASSWORD antes de rodar.
SENHA="${VIZO_TEST_PASSWORD:-$(python -c "import secrets,string; a=string.ascii_letters+string.digits; print('Vz'+''.join(secrets.choice(a) for _ in range(18))+'#9')")}"
if [ -z "$SENHA" ]; then echo "ERRO: nao foi possivel gerar a senha de teste."; exit 2; fi

FALHAS=0
hr () { echo ""; echo "================================================================"; echo "$1"; echo "================================================================"; }
# confere <esperado> <obtido> <rotulo>
confere () {
  if [ "$1" = "$2" ]; then echo "   OK   esperado $1, obtido $2  ($3)"
  else echo "   FALHOU   esperado $1, obtido $2  ($3)"; FALHAS=$((FALHAS+1)); fi
}
status () { grep -o '[0-9]\{3\}$' "$TMP/status" 2>/dev/null | tail -1; }
chamar () { curl -s -S -o "$TMP/$1" -w '%{http_code}' "${@:2}" > "$TMP/status"; cat "$TMP/status"; echo ""; }

echo "backend : $BASE"
echo "payload : $PAYLOAD"
echo "usuario : $EMAIL"

# --------------------------------------------------------------------------- 1
hr "CURL 1 - POST /api/v1/user/ (cadastro) -> espera 201 + public_id"
CODE=$(chamar r1.body -X POST "$BASE/api/v1/user/" -H 'Content-Type: application/json' \
  -d "{\"email\":\"$EMAIL\",\"first_name\":\"Alicerce\",\"last_name\":\"Backend\",\"password\":\"$SENHA\"}")
python -c "import json;d=json.load(open(r'$W/r1.body'));print(json.dumps(d,indent=2,ensure_ascii=False))"
confere 201 "$CODE" "cadastro"

# --------------------------------------------------------------------------- 2
hr "CURL 2 - POST /token/ (login) -> espera 200 + access, refresh, user"
CODE=$(chamar r2.body -X POST "$BASE/token/" -H 'Content-Type: application/json' \
  -d "{\"email\":\"$EMAIL\",\"password\":\"$SENHA\"}")
python - <<PY
import json
d = json.load(open(r'$W/r2.body'))
print("chaves da resposta:", sorted(d.keys()))
m = {k: (v[:28] + '...<truncado>' if k in ('access', 'refresh') else v) for k, v in d.items()}
print(json.dumps(m, indent=2, ensure_ascii=False))
open(r'$W/access.txt', 'w').write(d.get('access', ''))
PY
confere 200 "$CODE" "login"
ACCESS=$(cat "$TMP/access.txt")

# --------------------------------------------------------------------------- 3
hr "CURL 3 - POST /api/v1/measurement/ SEM Authorization -> espera 401"
CODE=$(chamar r3.body -X POST "$BASE/api/v1/measurement/" -H 'Content-Type: application/json' --data @"$PAYLOAD")
cat "$TMP/r3.body"; echo ""
confere 401 "$CODE" "auth obrigatoria"

# --------------------------------------------------------------------------- 4
hr "CURL 4 - POST /api/v1/measurement/ com Bearer + payload completo -> espera 201"
CODE=$(chamar r4.body -X POST "$BASE/api/v1/measurement/" -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $ACCESS" --data @"$PAYLOAD")
python - <<PY
import json
d = json.load(open(r'$W/r4.body'))
print("chaves da resposta:", sorted(d.keys()))
for k in ('landmarks', 'contours'):
    if isinstance(d.get(k), dict):
        d[k] = {kk: ('<%d pontos>' % len(vv) if isinstance(vv, list) and len(vv) > 2 else vv)
                for kk, vv in d[k].items()}
print(json.dumps(d, indent=2, ensure_ascii=False))
PY
confere 201 "$CODE" "captura nova"

# --------------------------------------------------------------------------- 5
hr "CURL 5 - mesmo client_capture_id de novo (idempotencia) -> espera 200"
CODE=$(chamar r5.body -X POST "$BASE/api/v1/measurement/" -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $ACCESS" --data @"$PAYLOAD")
python - <<PY
import json
a = json.load(open(r'$W/r4.body')); b = json.load(open(r'$W/r5.body'))
print("id do curl 4:", a.get('id'), "| id do curl 5:", b.get('id'),
      "-> MESMA LINHA" if a.get('id') == b.get('id') else "-> DUPLICOU (ERRO)")
print("created_at inalterado:", a.get('created_at') == b.get('created_at'))
PY
confere 200 "$CODE" "idempotencia"

# --------------------------------------------------------------------------- 6
hr "CURL 6 - GET /api/v1/measurement/ com Bearer -> espera a medicao na lista"
CODE=$(chamar r6.body -X GET "$BASE/api/v1/measurement/" -H "Authorization: Bearer $ACCESS")
python -c "import json;print(json.dumps(json.load(open(r'$W/r6.body')),indent=2,ensure_ascii=False))"
confere 200 "$CODE" "listagem"
python -c "
import json,sys
d=json.load(open(r'$W/r6.body'))
sys.exit(0 if d.get('count')==1 else 1)" \
  && echo "   OK   count == 1 (so as medicoes do proprio titular)" \
  || { echo "   FALHOU   count != 1"; FALHAS=$((FALHAS+1)); }

# --------------------------------------------------------------------------- 7
hr "CURL 7 - POST sem o campo landmarks -> espera 400, nao 500"
python - <<PY
import json, uuid
d = json.load(open(r'$PAYLOAD'))
del d['landmarks']
d['client_capture_id'] = str(uuid.uuid4())
json.dump(d, open(r'$W/sem_landmarks.json', 'w'))
print("removido 'landmarks'; novo client_capture_id:", d['client_capture_id'])
PY
CODE=$(chamar r7.body -X POST "$BASE/api/v1/measurement/" -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $ACCESS" --data @"$TMP/sem_landmarks.json")
cat "$TMP/r7.body"; echo ""
confere 400 "$CODE" "payload incompleto"

# --------------------------------------------------------------------------- 8
hr "CURL 8 - GET /api/v1/measurement/?uuid=<client_capture_id> -> espera a medicao"
UUID=$(python -c "import json;print(json.load(open(r'$PAYLOAD'))['client_capture_id'])")
echo "uuid consultado: $UUID"
CODE=$(chamar r8.body -X GET "$BASE/api/v1/measurement/?uuid=$UUID" -H "Authorization: Bearer $ACCESS")
python - <<PY
import json
d = json.load(open(r'$W/r8.body'))
print("count:", d.get('count'), " <- resposta PAGINADA: a medicao esta em results[0]")
for r in d.get('results', []):
    print("chaves de results[0]:", sorted(r.keys()))
    break
PY
confere 200 "$CODE" "consulta por uuid"

# ---------------------------------------------------------------------------
hr "RESUMO"
if [ "$FALHAS" -eq 0 ]; then
  echo "TODAS AS VERIFICACOES PASSARAM"
else
  echo "$FALHAS VERIFICACAO(OES) FALHARAM"
fi
echo "usuario de teste criado: $EMAIL"
exit "$FALHAS"
