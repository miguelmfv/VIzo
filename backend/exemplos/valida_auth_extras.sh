#!/usr/bin/env bash
# =============================================================================
# Verificacoes complementares ao valida_measurement.sh:
#   A  refresh com rotacao (ROTATE_REFRESH_TOKENS)
#   B  o refresh antigo sobrevive a rotacao (nao ha blacklist)
#   C  401 vs 403 para token invalido / prefixo errado
#   D  isolamento real entre titulares, e idempotencia POR USUARIO
#   E  uuid malformado nao virar 500
#   F  cada campo obrigatorio ausente -> 400
#   G  tipos errados -> 400
#
# Uso:
#   bash valida_auth_extras.sh [BASE_URL]
#   BASE_URL default: http://127.0.0.1:8000
#
# Cria dois usuarios proprios, com e-mail datado. Nao apaga nada.
# =============================================================================
set -u

BASE="${1:-http://127.0.0.1:8000}"
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

pth () { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
PAYLOAD="$(pth "$AQUI/payload_measurement_v2.json")"
W="$(pth "$TMP")"

STAMP=$(date +%Y%m%d%H%M%S)
# Senha dos usuarios de teste. NAO ha senha no arquivo: por padrao uma aleatoria
# e gerada por execucao (os usuarios sao descartaveis). Para fixar uma, exporte
# VIZO_TEST_PASSWORD antes de rodar.
SENHA="${VIZO_TEST_PASSWORD:-$(python -c "import secrets,string; a=string.ascii_letters+string.digits; print('Vz'+''.join(secrets.choice(a) for _ in range(18))+'#9')")}"
if [ -z "$SENHA" ]; then echo "ERRO: nao foi possivel gerar a senha de teste."; exit 2; fi
EMAIL1="titular1.r1.${STAMP}@vizo.local"
EMAIL2="titular2.r1.${STAMP}@vizo.local"

FALHAS=0
hr () { echo ""; echo "================================================================"; echo "$1"; echo "================================================================"; }
confere () {
  if [ "$1" = "$2" ]; then echo "   OK   esperado $1, obtido $2  ($3)"
  else echo "   FALHOU   esperado $1, obtido $2  ($3)"; FALHAS=$((FALHAS+1)); fi
}
chamar () { curl -s -S -o "$TMP/$1" -w '%{http_code}' "${@:2}"; echo ""; }

# ---------------------------------------------------------------- preparacao
echo "backend: $BASE"
for E in "$EMAIL1" "$EMAIL2"; do
  curl -s -S -o /dev/null -X POST "$BASE/api/v1/user/" -H 'Content-Type: application/json' \
    -d "{\"email\":\"$E\",\"first_name\":\"Titular\",\"last_name\":\"Teste\",\"password\":\"$SENHA\"}"
done
curl -s -S -o "$TMP/t1.json" -X POST "$BASE/token/" -H 'Content-Type: application/json' \
  -d "{\"email\":\"$EMAIL1\",\"password\":\"$SENHA\"}"
curl -s -S -o "$TMP/t2.json" -X POST "$BASE/token/" -H 'Content-Type: application/json' \
  -d "{\"email\":\"$EMAIL2\",\"password\":\"$SENHA\"}"
ACCESS1=$(python -c "import json;print(json.load(open(r'$W/t1.json'))['access'])")
ACCESS2=$(python -c "import json;print(json.load(open(r'$W/t2.json'))['access'])")
REFRESH1=$(python -c "import json;print(json.load(open(r'$W/t1.json'))['refresh'])")
echo "titular 1: $EMAIL1"
echo "titular 2: $EMAIL2"

# o titular 1 grava a medicao do payload de exemplo
curl -s -S -o /dev/null -X POST "$BASE/api/v1/measurement/" -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $ACCESS1" --data @"$PAYLOAD"

# ---------------------------------------------------------------- A
hr "A - POST /token/refresh/ -> espera 200 com access E refresh NOVOS"
CODE=$(chamar ra.body -X POST "$BASE/token/refresh/" -H 'Content-Type: application/json' \
  -d "{\"refresh\":\"$REFRESH1\"}")
confere 200 "$CODE" "refresh"
python - <<PY
import json, sys
d = json.load(open(r'$W/ra.body'))
antigo = json.load(open(r'$W/t1.json'))['refresh']
print("chaves da resposta:", sorted(d.keys()))
ok = 'refresh' in d and d['refresh'] != antigo
print(("   OK   " if ok else "   FALHOU   ") + "veio um refresh NOVO (ROTATE_REFRESH_TOKENS)")
sys.exit(0 if ok else 1)
PY
[ $? -eq 0 ] || FALHAS=$((FALHAS+1))

# ---------------------------------------------------------------- B
hr "B - o refresh ANTIGO ainda vale depois da rotacao? (nao ha blacklist)"
CODE=$(chamar rb.body -X POST "$BASE/token/refresh/" -H 'Content-Type: application/json' \
  -d "{\"refresh\":\"$REFRESH1\"}")
confere 200 "$CODE" "refresh antigo segue valido - esperado, pois token_blacklist nao esta instalado"
echo "   NOTA: nao existe revogacao de token no servidor. 'Logout' hoje e so descartar no cliente."

# ---------------------------------------------------------------- C
hr "C - token invalido -> espera 401 (nunca 403)"
CODE=$(chamar rc.body -X GET "$BASE/api/v1/measurement/" -H "Authorization: Bearer token.completamente.invalido")
cat "$TMP/rc.body"; echo ""
confere 401 "$CODE" "token invalido"

hr "C2 - prefixo 'JWT' em vez de 'Bearer' -> espera 401"
CODE=$(chamar rc2.body -X GET "$BASE/api/v1/measurement/" -H "Authorization: JWT $ACCESS1")
cat "$TMP/rc2.body"; echo ""
confere 401 "$CODE" "AUTH_HEADER_TYPES e somente Bearer"

# ---------------------------------------------------------------- D
hr "D - ISOLAMENTO: o titular 2 nao ve a medicao do titular 1"
UUID=$(python -c "import json;print(json.load(open(r'$PAYLOAD'))['client_capture_id'])")

echo "--- lista do titular 2 (espera count 0) ---"
CODE=$(chamar rd1.body -X GET "$BASE/api/v1/measurement/" -H "Authorization: Bearer $ACCESS2")
cat "$TMP/rd1.body"; echo ""
confere 200 "$CODE" "lista do titular 2"
python -c "import json,sys;sys.exit(0 if json.load(open(r'$W/rd1.body')).get('count')==0 else 1)" \
  && echo "   OK   count == 0" || { echo "   FALHOU   count != 0"; FALHAS=$((FALHAS+1)); }

echo "--- busca pelo uuid ALHEIO (espera 200 com count 0, NAO 403) ---"
CODE=$(chamar rd2.body -X GET "$BASE/api/v1/measurement/?uuid=$UUID" -H "Authorization: Bearer $ACCESS2")
cat "$TMP/rd2.body"; echo ""
confere 200 "$CODE" "uuid alheio devolve vazio, nao 403 - nao confirma a existencia do registro"

echo "--- o MESMO client_capture_id pelo titular 2 (espera 201, linha propria) ---"
CODE=$(chamar rd3.body -X POST "$BASE/api/v1/measurement/" -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $ACCESS2" --data @"$PAYLOAD")
confere 201 "$CODE" "idempotencia e por (user, client_capture_id), nao por UUID global"

# ---------------------------------------------------------------- E
hr "E - uuid malformado -> espera 200 com lista vazia, nao 500"
CODE=$(chamar re.body -X GET "$BASE/api/v1/measurement/?uuid=nao-e-um-uuid" -H "Authorization: Bearer $ACCESS1")
cat "$TMP/re.body"; echo ""
confere 200 "$CODE" "uuid malformado"

# ---------------------------------------------------------------- F
hr "F - cada campo obrigatorio ausente -> espera 400 em todos"
for campo in app capture session pose expression ratios landmarks contours client_capture_id captured_at; do
  python - <<PY
import json, uuid
d = json.load(open(r'$PAYLOAD'))
d.pop('$campo', None)
if '$campo' != 'client_capture_id':
    d['client_capture_id'] = str(uuid.uuid4())
json.dump(d, open(r'$W/sem_campo.json', 'w'))
PY
  CODE=$(curl -s -S -o "$TMP/rf.body" -w '%{http_code}' -X POST "$BASE/api/v1/measurement/" \
    -H 'Content-Type: application/json' -H "Authorization: Bearer $ACCESS1" --data @"$TMP/sem_campo.json")
  printf '  sem %-18s -> HTTP %s  %s\n' "$campo" "$CODE" "$(head -c 110 "$TMP/rf.body")"
  [ "$CODE" = "400" ] || { echo "   FALHOU   sem $campo deveria dar 400"; FALHAS=$((FALHAS+1)); }
done

echo ""
echo "--- payload {} vazio -> espera 400 com o mapa inteiro ---"
CODE=$(chamar rf2.body -X POST "$BASE/api/v1/measurement/" -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $ACCESS1" -d '{}')
python -c "import json;print(json.dumps(json.load(open(r'$W/rf2.body')),indent=2))"
confere 400 "$CODE" "payload vazio"

# ---------------------------------------------------------------- G
hr "G - tipos errados: landmarks como lista, smiling_probability 1.7 -> espera 400"
python - <<PY
import json, uuid
d = json.load(open(r'$PAYLOAD'))
d['landmarks'] = [1, 2, 3]
d['expression']['smiling_probability'] = 1.7
d['client_capture_id'] = str(uuid.uuid4())
json.dump(d, open(r'$W/tipos.json', 'w'))
PY
CODE=$(chamar rg.body -X POST "$BASE/api/v1/measurement/" -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $ACCESS1" --data @"$TMP/tipos.json")
cat "$TMP/rg.body"; echo ""
confere 400 "$CODE" "DictField recusa lista; FloatField respeita o limite [0,1]"
echo "   NOTA: erro de campo aninhado vem ANINHADO -> {\"expression\": {\"smiling_probability\": [...]}}"

# ----------------------------------------------------------------
hr "RESUMO"
if [ "$FALHAS" -eq 0 ]; then
  echo "TODAS AS VERIFICACOES PASSARAM"
else
  echo "$FALHAS VERIFICACAO(OES) FALHARAM"
fi
echo "usuarios de teste criados: $EMAIL1 , $EMAIL2"
exit "$FALHAS"
