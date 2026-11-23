#!/usr/bin/env bash
# =============================================================================
# Realinha as senhas do MySQL com o que esta no .env, SEM apagar o volume.
#
# Uso (a partir de VIzo/):
#   bash db/corrigir-credenciais.sh           # so age se a conexao estiver quebrada
#   bash db/corrigir-credenciais.sh --force   # reaplica mesmo se estiver tudo ok
#   bash db/corrigir-credenciais.sh --check   # so diagnostica, nao muda nada
#
# POR QUE ISSO E NECESSARIO
#   A imagem oficial do MySQL so le MYSQL_USER / MYSQL_PASSWORD /
#   MYSQL_ROOT_PASSWORD, e so executa db/init/*.sql, na PRIMEIRA inicializacao,
#   quando o datadir ainda esta vazio. Depois que o volume mysql_data existe,
#   trocar essas variaveis no .env nao muda nada dentro do banco: o Django passa
#   a enviar a senha nova para um usuario que continua com a senha antiga e o
#   backend morre em loop com
#       (1045, "Access denied for user 'vizo_user_db'@'172.23.0.x'")
#   Aquele IP e o proprio container do backend na rede vizo_network -- o MySQL
#   so esta dizendo de onde veio a tentativa. O problema nunca e o IP.
#
# O QUE O SCRIPT FAZ
#   1. garante o db de pe e testa as credenciais do .env;
#   2. se falharem, para backend e db;
#   3. sobe um mysqld temporario no MESMO volume, sem rede, com --init-file
#      aplicando ALTER USER em root@localhost, root@'%' (se existir) e no
#      usuario da aplicacao, mais o GRANT no banco;
#   4. derruba o temporario, sobe o compose de novo e testa de novo.
#
# Nao apaga dados. O SQL temporario, que contem as senhas em texto puro, e
# removido no final, inclusive se o script for interrompido.
#
# Portavel entre Git Bash (Windows) e bash (Linux): usa `docker cp` em vez de
# bind mount, justamente para nao depender de conversao de caminho.
# =============================================================================
set -u

MODO="${1:-}"
case "$MODO" in
  ""|--force|--check) ;;
  *) echo "Uso: bash db/corrigir-credenciais.sh [--force|--check]" >&2; exit 2 ;;
esac

# Roda sempre a partir da pasta do compose, de onde quer que seja chamado.
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$RAIZ" || exit 1

[ -f .env ] || { echo "ERRO: .env nao encontrado em $RAIZ" >&2; exit 1; }
command -v docker >/dev/null 2>&1 || { echo "ERRO: docker nao esta no PATH" >&2; exit 1; }

ler_env() { grep -m1 "^$1=" .env | cut -d= -f2- | tr -d '\r'; }

DB_USUARIO="$(ler_env MYSQL_USER)"
DB_SENHA="$(ler_env MYSQL_PASSWORD)"
DB_ROOT="$(ler_env MYSQL_ROOT_PASSWORD)"
DB_NOME="$(ler_env MYSQL_DATABASE)"

for par in DB_USUARIO DB_SENHA DB_ROOT DB_NOME; do
  [ -n "${!par}" ] || { echo "ERRO: variavel correspondente a $par esta vazia no .env" >&2; exit 1; }
done

# Escapa para literal SQL: barra invertida primeiro, depois aspa simples.
escapar_sql() { local s="$1"; s="${s//\/\\}"; printf '%s' "${s//\'/\'\'}"; }

testar_conexao() {
  # Aspas simples no sh -c: quem expande $U e $P e o shell DE DENTRO do
  # container, nao este aqui -- a senha nao vai parar na linha de comando do host.
  docker compose exec -T -e U="$DB_USUARIO" -e P="$DB_SENHA" db sh -c 'mysql -u"$U" -p"$P" -N -e "SELECT 1"' >/dev/null 2>&1
}

echo "==> Garantindo o servico db de pe..."
docker compose up -d --wait db >/dev/null 2>&1 || docker compose up -d db >/dev/null 2>&1

if testar_conexao; then
  echo "    OK: '$DB_USUARIO' ja autentica com a senha do .env."
  [ "$MODO" = "--force" ] || { echo "Nada a fazer."; exit 0; }
  echo "    --force: reaplicando mesmo assim."
else
  echo "    FALHOU: '$DB_USUARIO' nao autentica com a senha do .env."
  echo "    Causa tipica: o volume mysql_data foi criado com senhas antigas."
fi

if [ "$MODO" = "--check" ]; then
  echo "--check: nenhuma alteracao feita."
  exit 1
fi

# Descobre o volume montado em /var/lib/mysql, em vez de chutar o nome.
CID="$(docker compose ps -aq db 2>/dev/null | head -1)"
VOLUME=""
if [ -n "$CID" ]; then
  VOLUME="$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/var/lib/mysql"}}{{.Name}}{{end}}{{end}}' "$CID" 2>/dev/null)"
fi
[ -n "$VOLUME" ] || { echo "ERRO: nao consegui descobrir o volume de dados do db." >&2; exit 1; }
echo "==> Volume de dados: $VOLUME"

IMAGEM="$(docker inspect -f '{{.Config.Image}}' "$CID" 2>/dev/null)"
[ -n "$IMAGEM" ] || IMAGEM="mysql:8.0"

SQL_TMP="$(mktemp)"
TEMPC="vizo-db-corrige-$$"
limpar() {
  rm -f "$SQL_TMP"
  docker rm -f "$TEMPC" >/dev/null 2>&1
}
trap limpar EXIT INT TERM

R="$(escapar_sql "$DB_ROOT")"
U="$(escapar_sql "$DB_SENHA")"
N="$(escapar_sql "$DB_USUARIO")"

# ALTER USER IF EXISTS no root@'%': realinha se a conta existir, e nao cria uma
# conta root exposta na rede se ela nao existir.
cat > "$SQL_TMP" <<SQL
CREATE USER IF NOT EXISTS 'root'@'localhost' IDENTIFIED BY '$R';
ALTER USER 'root'@'localhost' IDENTIFIED BY '$R';
GRANT ALL PRIVILEGES ON *.* TO 'root'@'localhost' WITH GRANT OPTION;
ALTER USER IF EXISTS 'root'@'%' IDENTIFIED BY '$R';
CREATE USER IF NOT EXISTS '$N'@'%' IDENTIFIED BY '$U';
ALTER USER '$N'@'%' IDENTIFIED BY '$U';
GRANT ALL PRIVILEGES ON \`$DB_NOME\`.* TO '$N'@'%';
FLUSH PRIVILEGES;
SQL
sed -i 's/\r$//' "$SQL_TMP" 2>/dev/null

echo "==> Parando backend e db (dois mysqld no mesmo volume corrompem os dados)..."
docker compose stop backend db >/dev/null 2>&1

echo "==> Subindo mysqld temporario, sem rede, com --init-file..."
# MSYS_NO_PATHCONV=1: sem isso o Git Bash reescreve /corrige.sql e
# /var/lib/mysql como caminho do Windows, e o mysqld aborta procurando
# "C:/Program Files/Git/corrige.sql".
MSYS_NO_PATHCONV=1 docker create --name "$TEMPC" -v "$VOLUME":/var/lib/mysql "$IMAGEM" --init-file=/corrige.sql --skip-networking >/dev/null || exit 1
# No docker cp e o contrario: a ORIGEM precisa virar caminho do Windows.
SRC="$SQL_TMP"
command -v cygpath >/dev/null 2>&1 && SRC="$(cygpath -w "$SQL_TMP")"
MSYS_NO_PATHCONV=1 docker cp "$SRC" "$TEMPC":/corrige.sql >/dev/null || exit 1
docker start "$TEMPC" >/dev/null || exit 1

timeout 120 docker logs -f "$TEMPC" 2>&1 | grep -m1 -E "ready for connections|\[ERROR\]" >/dev/null

if docker logs "$TEMPC" 2>&1 | grep -qiE "\[ERROR\]|Aborting"; then
  echo "ERRO: o mysqld temporario reclamou. Log:" >&2
  docker logs "$TEMPC" 2>&1 | grep -iE "\[ERROR\]|Aborting" | head -5 >&2
  echo "Os containers ficaram parados. Nada foi perdido; investigue antes de repetir." >&2
  exit 1
fi

echo "    ALTER USER aplicado."
docker rm -f "$TEMPC" >/dev/null 2>&1

echo "==> Subindo o compose de novo..."
docker compose up -d --wait db >/dev/null 2>&1 || docker compose up -d db >/dev/null 2>&1
docker compose up -d >/dev/null 2>&1

if testar_conexao; then
  echo
  echo "PRONTO: '$DB_USUARIO' autentica com a senha do .env e os dados continuam no lugar."
  docker compose ps --format "  {{.Name}}\t{{.Status}}" 2>/dev/null
  exit 0
fi

echo "ERRO: a conexao continua falhando. Veja: docker compose logs db --tail 30" >&2
exit 1
