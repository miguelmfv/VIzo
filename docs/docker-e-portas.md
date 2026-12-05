# Os contêineres e as portas

Três serviços no `docker-compose.yaml`: o banco, o backend e um proxy reverso.
Este capítulo explica o que cada um faz, por que a porta do backend **não** fica
exposta em produção, e o que preencher no `.env`.

- [Os três serviços](#os-três-serviços)
- [As portas](#as-portas)
- [Desenvolvimento e produção](#desenvolvimento-e-produção)
- [O arquivo `.env`](#o-arquivo-env)
- [Comandos do dia a dia](#comandos-do-dia-a-dia)
- [Quando algo não sobe](#quando-algo-não-sobe)

Capítulo vizinho: [o backend](backend.md)

---

## Os três serviços

```
                 Internet
                     │
                     ▼
            ┌─────────────────┐
            │  caddy          │  80, 443 publicadas
            │  proxy reverso  │  certificado HTTPS automático
            └────────┬────────┘
                     │  rede interna do compose
                     ▼
            ┌─────────────────┐
            │  backend        │  8000, só dentro da rede
            │  Gunicorn+Django│
            └────────┬────────┘
                     │
                     ▼
            ┌─────────────────┐
            │  db             │  3306, só dentro da rede
            │  MySQL 8.0      │  volume mysql_data
            └─────────────────┘
```

### `db` — MySQL 8.0

Imagem oficial. Dois pontos importantes:

- **O volume `mysql_data` guarda os dados.** Ele sobrevive a `docker compose
  down`, a `up --build` e a reinício da máquina. É onde estão as medições
  reais coletadas no trabalho.
- **`./db/init` roda na primeira partida.** Os arquivos `.sql` ali dentro
  carregam o catálogo de armações. A imagem do MySQL executa esse diretório
  **apenas quando o volume está vazio** — num banco já criado, mexer nos
  arquivos não faz nada.

### `backend` — Django sob Gunicorn

Construído a partir de `backend/Dockerfile`: Python 3.13, instala
`requirements.txt`, copia o código e entra pelo `entrypoint.sh`, que migra, cria
o superusuário se as variáveis existirem, junta os estáticos e sobe o Gunicorn
em `0.0.0.0:8000`.

Declara `expose: ["8000"]` e **não** `ports`. A diferença é exatamente o ponto:
`expose` deixa a porta visível para os outros contêineres, `ports` publica na
máquina. Em produção, o Django não deve ser alcançável sem passar pelo proxy.

### `caddy` — proxy reverso e HTTPS

Lê o `Caddyfile`, que tem uma regra só: tudo que chega para
`$VIZO_SITE_ADDRESS` vai para `backend:8000`. O Caddy obtém e renova o
certificado TLS sozinho, desde que o endereço seja um domínio real apontando
para a máquina.

Em desenvolvimento, `VIZO_SITE_ADDRESS=:80` desliga esse comportamento: com
dois-pontos e porta, o Caddy serve HTTP puro e não tenta emitir certificado
para um domínio que não é seu. Sem isso, ele bate repetidamente na autoridade
certificadora e pode acabar limitado por excesso de tentativas.

---

## As portas

| Porta | Serviço | Publicada na máquina? |
|---|---|---|
| `80` | Caddy, HTTP | sim |
| `443` (TCP e UDP) | Caddy, HTTPS e HTTP/3 | sim |
| `8000` | Gunicorn | **não**, exceto com o arquivo de desenvolvimento |
| `3306` | MySQL | **nunca** |

O `443/udp` existe por causa do HTTP/3, que usa QUIC sobre UDP. Sem ele o site
funciona; com ele, melhor em rede instável.

---

## Desenvolvimento e produção

Dois arquivos, e você escolhe compondo:

```bash
# produção — só Caddy acessível de fora
docker compose up -d --build

# desenvolvimento — além do Caddy, a porta 8000 na sua máquina
docker compose -f docker-compose.yaml -f docker-compose.dev.yaml up --build
```

O `docker-compose.dev.yaml` acrescenta uma única coisa: `ports: ["8000:8000"]`
no serviço `backend`. Isso é o que permite apontar o aplicativo, o `curl` ou o
navegador direto para `http://SEU_IP:8000`, sem o proxy no meio.

> **Por que ele não se chama `docker-compose.override.yaml`?** Porque o Docker
> carrega o arquivo `override` **automaticamente**, sem ninguém pedir. Com esse
> nome, um `docker compose up` em produção publicaria a porta do Django na
> internet por descuido. O nome `dev` obriga a pedir explicitamente.

---

## O arquivo `.env`

Aqui há uma inconsistência conhecida do repositório, que vale ler antes de
perder tempo: **o `docker-compose.yaml` lê o `.env` da raiz**
(`env_file: .env`, nos três serviços), mas o `backend/.env.example` instrui a
copiar o arquivo para `backend/.env`.

Para subir com Docker, o arquivo precisa estar na **raiz**, e precisa conter
mais do que o template oferece:

```ini
# banco — do backend/.env.example
DB_NAME=vizo_db
DB_USER=vizo_user_db
DB_PASSWORD=escolha-uma
DB_HOST=db
DB_PORT=3306

# exigida pela imagem do MySQL, sem template
MYSQL_ROOT_PASSWORD=escolha-outra

# em desenvolvimento, para o Caddy não tentar emitir certificado
VIZO_SITE_ADDRESS=:80

# em produção, troque também estas
DJANGO_SECRET_KEY=...
DJANGO_DEBUG=False
DJANGO_ALLOWED_HOSTS=seu.dominio
```

Use `=` e **não** `:` nas atribuições. O `python-dotenv` ignora linhas com
dois-pontos, e o sintoma é o Django não encontrar o banco — erro que já
aconteceu neste projeto e custou tempo para achar.

Há também um `backend/.env.prod`, com os valores reais de produção. Ele não é
versionado e não deve ser alterado.

---

## Comandos do dia a dia

```bash
docker compose ps                      # o que está no ar
docker compose logs -f backend         # acompanhar o Django
docker compose logs -f caddy           # acompanhar o proxy e o certificado
docker compose exec backend python manage.py migrate
docker compose exec backend python manage.py createsuperuser
docker compose exec db mysql -u root -p     # abrir o banco
docker compose down                    # para tudo, PRESERVA os dados
docker compose up -d --build backend   # reconstrói só o backend
```

> **Nunca rode `docker compose down -v` neste projeto.** A flag `-v` apaga o
> volume `mysql_data`, e com ele as medições faciais reais coletadas para o
> trabalho — que não podem ser recapturadas. `down` sem `-v` é seguro: para os
> contêineres e deixa os dados.

---

## Quando algo não sobe

| Sintoma | Causa provável |
|---|---|
| backend reinicia em laço, log fala de conexão com o banco | `.env` ausente na raiz, ou usando `:` em vez de `=` |
| `exec ./entrypoint.sh: no such file or directory` | o `entrypoint.sh` foi salvo com quebras de linha CRLF; o `.gitattributes` previne isso, um editor pode desfazer |
| Caddy em laço de erro de certificado | `VIZO_SITE_ADDRESS` apontando para domínio que não resolve para esta máquina; em desenvolvimento, use `:80` |
| `curl localhost:8000` recusa conexão | você subiu sem o `docker-compose.dev.yaml` |
| catálogo de armações vazio | o volume já existia quando o `db/init` foi preenchido; carregue o SQL à mão |
