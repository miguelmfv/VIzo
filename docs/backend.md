# O backend

API REST em **Django 6 + Django REST Framework**, sobre **MySQL 8**. Ela guarda
as medições faciais que o aplicativo envia, serve o catálogo de armações, e
produz a recomendação consultando dois modelos treinados fora daqui.

- [O que o backend resolve](#o-que-o-backend-resolve)
- [Rodando](#rodando)
- [As variáveis de ambiente](#as-variáveis-de-ambiente)
- [As entidades](#as-entidades)
- [As rotas](#as-rotas)
- [O caminho de uma medição, passo a passo](#o-caminho-de-uma-medição-passo-a-passo)
- [Testes](#testes)
- [Limites e pontos de atenção](#limites-e-pontos-de-atenção)

Capítulos vizinhos: [os contêineres e as portas](docker-e-portas.md) ·
[como ligar os modelos](artefatos-e-recomendador.md) ·
[o aplicativo](frontend.md)

---

## O que o backend resolve

Três coisas, nessa ordem de importância:

1. **Guardar a medição.** Cada captura do aplicativo gera um registro com as
   proporções faciais, a pose da cabeça, os pontos e os contornos do rosto. É o
   dado de pesquisa do trabalho, e é o que torna possível reprocessar uma
   recomendação depois sem pedir ao usuário que tire outra foto.
2. **Recomendar.** Chamar os dois classificadores em sequência e devolver o
   ranking de formatos de armação.
3. **Servir catálogo e histórico.** As armações cadastradas e as medições
   anteriores de cada usuário, com um resumo pré-carregado para a lista inicial
   não precisar de uma consulta por item.

Ele **não** detecta rosto e **não** calcula as proporções: isso acontece no
aparelho, antes do envio. O backend recebe números já calculados.

---

## Rodando

### Com Docker, que é o caminho recomendado

```bash
# na raiz do repositório
cp backend/.env.example .env     # preencha; veja a seção de variáveis
docker compose -f docker-compose.yaml -f docker-compose.dev.yaml up --build
```

O arquivo `docker-compose.dev.yaml` é o que publica a porta `8000` na sua
máquina. Sem ele, o backend fica alcançável só pelos outros contêineres —
correto em produção, inútil em desenvolvimento.

O `entrypoint.sh` cuida da partida: roda as migrações, cria o superusuário a
partir das variáveis `DJANGO_ADMIN_*` se elas existirem, junta os arquivos
estáticos, e só então sobe o Gunicorn. Isso significa que **um banco vazio se
torna um banco pronto sozinho**, no primeiro `up`.

### Sem Docker

Precisa de um MySQL 8 acessível e de Python 3.13.

```bash
cd backend
python -m venv .venv
.venv/Scripts/activate          # Windows;  no Linux/macOS:  source .venv/bin/activate
pip install -r requirements.txt
# aponte DB_HOST=127.0.0.1 no .env
python manage.py migrate
python manage.py runserver 0.0.0.0:8000
```

`0.0.0.0` e não `127.0.0.1`: o aparelho Android precisa alcançar a sua máquina
pela rede.

---

## As variáveis de ambiente

As de banco estão no `backend/.env.example`. As demais, lidas em
`core/settings.py`, não têm template — ficam listadas aqui.

| Variável | Padrão | Para que serve |
|---|---|---|
| `DB_NAME`, `DB_USER`, `DB_PASSWORD`, `DB_HOST`, `DB_PORT` | — | conexão com o MySQL. `DB_HOST=db` dentro do compose |
| `DJANGO_SECRET_KEY` | `dev-only-insecure-key` | **troque em produção** |
| `DJANGO_DEBUG` | `False` | só vale `True` literal para ligar |
| `DJANGO_ALLOWED_HOSTS` | lista de desenvolvimento | separado por vírgula |
| `DJANGO_CSRF_TRUSTED_ORIGINS` | vazio | separado por vírgula, com esquema |
| `RECOMMENDATION_SERVICE_TOKEN` | `dev-token` | reservado para chamada entre serviços |
| `VIZO_ROSTO_MODELO_PATH` | vazio | caminho do artefato de formato de rosto |
| `VIZO_ARMACAO_MODELO_PATH` | vazio | caminho do artefato de formato de armação |
| `MYSQL_ROOT_PASSWORD` | — | exigida pela imagem do MySQL; vai no `.env` da raiz |
| `VIZO_SITE_ADDRESS` | `miguelvivanads.tech` | endereço que o Caddy atende; use `:80` em desenvolvimento |
| `DJANGO_ADMIN_USERNAME`, `DJANGO_ADMIN_EMAIL`, `DJANGO_ADMIN_PASSWORD` | — | opcionais; se presentes, o `entrypoint.sh` cria o superusuário |

Os dois caminhos de modelo têm um comportamento deliberado que vale conhecer
antes de depurar: **vazios os dois, o recomendador fica desligado e a API
funciona**; preenchido só um, o Django **se recusa a subir** com
`ImproperlyConfigured`. A explicação está em
[`artefatos-e-recomendador.md`](artefatos-e-recomendador.md).

---

## As entidades

```
User  ──┬──▶ Measurement ──▶ Recommendation
        │     (1 captura)      (1 resultado)
        │
        └─ autenticação por JWT

Format         os formatos de rosto e de armação, como vocabulário
EyeglassFrame  o catálogo: cada armação cadastrada, com seu formato
Frames         tabela auxiliar de carga do catálogo
```

**`Measurement`** é a entidade central. Guarda, por captura:

- *pose* — `yaw`, `pitch`, `roll`, para saber se o rosto estava de frente;
- *expressão* — probabilidade de sorriso e de cada olho estar aberto, que é
  como se detecta uma captura em que o rosto não estava neutro;
- *proporções* — `height_to_width_ratio`, `forehead_to_face_width_ratio`,
  `jaw_to_face_width_ratio`, `face_width_to_eye_distance_ratio`;
- *geometria* — `landmarks` e `contours`, em JSON, que são os pontos do rosto
  como o ML Kit os devolveu;
- *procedência* — `app_metadata`, `capture_metadata`, `session_metadata`, com
  versão do aplicativo, modelo do aparelho e condições da captura.

Duas restrições que resolvem problemas reais:

- `UniqueConstraint(user, client_capture_id)` — o `client_capture_id` é um UUID
  gerado **no aparelho**. Se o envio falhar e o aplicativo tentar de novo, a
  segunda tentativa não cria uma medição duplicada.
- `ordering = ["-captured_at"]` e um índice em `(user, -captured_at)` — a lista
  inicial do aplicativo é exatamente essa consulta.

---

## As rotas

Tudo sob `/api/v1/`, exceto a autenticação.

| Método e rota | O que faz |
|---|---|
| `POST /token/` | login; devolve o par de tokens JWT |
| `POST /token/refresh/` | renova o token de acesso |
| `GET, POST /api/v1/user/` | cadastro e dados do usuário |
| `GET, POST, DELETE /api/v1/measurement/` | lista, cria e apaga medições — **só as do usuário autenticado** |
| `GET /api/v1/format/` | vocabulário de formatos |
| `GET /api/v1/eyeglass-frame/` | catálogo de armações |
| `GET /api/v1/recommendation/` | recomendações |
| `GET /api/v1/recommendation-measurement/?uuid=…` | a recomendação de uma captura, pelo UUID do cliente |
| `/admin/` | o admin do Django |

`MeasurementViewSet` aceita apenas `GET`, `POST` e `DELETE` — não há `PUT` nem
`PATCH`, por decisão: uma medição é um fato registrado no instante da captura, e
editá-la depois seria falsificar dado de pesquisa. Apagar, sim: é o direito do
usuário sobre o próprio dado, e o aplicativo expõe isso com diálogo de
confirmação.

---

## O caminho de uma medição, passo a passo

Quando chega um `POST /api/v1/measurement/`:

1. O serializador valida os campos. Proporção fora de faixa plausível é
   recusada aqui, com `400`, e não gravada.
2. A medição é gravada. Se já existir uma com o mesmo `client_capture_id`
   daquele usuário, a restrição de unicidade impede a duplicata.
3. `_recomendar()` chama `recommendationEngine.recomendar_medicao()`.
4. O motor monta as 29 proporções que o modelo de rosto espera, consulta o
   primeiro classificador, acrescenta o formato de rosto vencedor à entrada e
   consulta o segundo.
5. A `Recommendation` é gravada com o ranking.
6. A resposta devolve a medição com a recomendação embutida.

**O passo 3 nunca derruba o passo 2.** Se o recomendador estiver desligado ou
falhar, a medição já está salva e a resposta vem sem recomendação. A ordem é
essa de propósito: perder a captura é irreversível, perder a recomendação não —
basta reprocessar.

---

## Testes

```bash
cd backend
.venv/Scripts/python -m pytest          # exige MySQL acessível
```

A suíte do Django precisa de banco. Se você só quer conferir que os artefatos
de modelo estão montados corretamente, há um script que não precisa de banco
nem de servidor:

```bash
.venv/Scripts/python verificar_artefato_armacao.py
```

Ele faz seis conferências sobre o caminho de produção — entre elas, que servir
a distribuição de probabilidades no lugar do indicador do vencedor mudaria o
resultado, que é o erro de montagem mais fácil de cometer e o mais difícil de
notar.

---

## Limites e pontos de atenção

- **`/api/v1/recommendation-measurement/` está aberta.** O viewset traz
  `authentication_classes = []` e `permission_classes = [AllowAny]`, com as
  verificações de dono comentadas logo acima. Quem souber o
  `client_capture_id` de uma captura lê a recomendação dela sem autenticar. O
  UUID não é adivinhável na prática, mas isso é obscuridade e não controle de
  acesso: antes de qualquer uso real, descomente as duas linhas.
- **`DJANGO_SECRET_KEY` tem padrão.** Conveniente em desenvolvimento,
  inaceitável em produção. Sem a variável, o sistema sobe com uma chave que
  está no código-fonte.
- **O token de serviço também tem padrão** (`dev-token`), pelo mesmo motivo e
  com o mesmo cuidado.
- **As migrações rodam na partida do contêiner.** Prático, e também significa
  que um `up` com código novo altera o esquema do banco sem perguntar.
