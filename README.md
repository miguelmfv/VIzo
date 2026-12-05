# VIzo

VIzo mede o rosto de uma pessoa a partir de uma fotografia tirada no celular e
sugere **formatos de armação de óculos** compatíveis com aquele rosto.

A ideia é simples de explicar: hoje, escolher armação é uma conversa com um
vendedor experiente. O VIzo tenta transformar parte dessa conversa em medida.
A câmera do aparelho detecta pontos do rosto, o aplicativo calcula proporções
a partir desses pontos, e um par de classificadores treinados sobre fotografias
rotuladas devolve uma lista de formatos em ordem de afinidade.

> **O que o VIzo não é.** Não é um produto de loja e não diagnostica nada. É o
> sistema construído para um Trabalho de Conclusão de Curso, e o resultado
> honesto dele é que esse tipo de recomendação é mais difícil do que parece. As
> telas trazem um aviso explícito ao usuário sobre isso. Os números medidos
> ficam na monografia, não aqui — este repositório documenta **como** o sistema
> funciona, e não quão bem.

---

## Sumário

| Capítulo | O que você encontra |
|---|---|
| [1. Como o sistema funciona de ponta a ponta](#1-como-o-sistema-funciona-de-ponta-a-ponta) | o caminho da fotografia até a recomendação |
| [2. O que há neste repositório](#2-o-que-há-neste-repositório) | o backend, o aplicativo e a página de apresentação |
| [3. As telas](#3-as-telas) | as quatorze telas, em imagem |
| [4. Começando rápido](#4-começando-rápido) | subir tudo em poucos comandos |
| [5. Portas usadas](#5-portas-usadas) | quem ocupa o quê |
| [6. Limites conhecidos](#6-limites-conhecidos) | o que ainda não está pronto, dito na cara |

**Documentação detalhada** (diretório [`docs/`](docs/)):

- [`docs/backend.md`](docs/backend.md) — como rodar a API, as entidades, as rotas, as variáveis de ambiente.
- [`docs/frontend.md`](docs/frontend.md) — como rodar o aplicativo, como ele está organizado, o que cada tela faz.
- [`docs/docker-e-portas.md`](docs/docker-e-portas.md) — os três contêineres, o que cada um faz, desenvolvimento *vs.* produção.
- [`docs/build-e-apk.md`](docs/build-e-apk.md) — como gerar o APK e instalá-lo num aparelho.
- [`docs/artefatos-e-recomendador.md`](docs/artefatos-e-recomendador.md) — como ligar os modelos treinados ao backend.

---

## 1. Como o sistema funciona de ponta a ponta

```
  [aplicativo Flutter]                    [backend Django]              [repositório de análise]
                                                                         (outro repositório)
  1. usuário aceita o termo
  2. tira a foto  ─────────┐
  3. ML Kit, NO APARELHO,  │
     acha 468 pontos       │
     do rosto              │
  4. app calcula as        │
     proporções            │
                           └──POST /measurement──▶  5. grava a medição
                                                    6. chama o recomendador ──▶  dois arquivos .joblib
                                                                                 treinados lá e copiados
                                                    7. etapa 1: formato do rosto     para cá
                                                       etapa 2: formato da armação
                              ◀──ranking de formatos──
  8. app mostra o ranking
     e o aviso ao usuário
```

Três coisas valem destacar nesse caminho.

**A fotografia não sai do aparelho.** A detecção de pontos faciais acontece
localmente, pelo ML Kit do Google. O que viaja para o servidor são números:
ângulos de pose, proporções, e as coordenadas dos pontos. A imagem em si nunca
é enviada nem armazenada — decisão de projeto, e é o que o termo de
consentimento exibido na primeira tela afirma ao usuário.

**São dois classificadores em sequência, não um.** O primeiro recebe as
proporções do rosto e responde um formato de rosto entre cinco (coração,
losango, oval, quadrado, redondo). O segundo recebe as mesmas proporções **mais
o formato de rosto que saiu do primeiro** e responde um ranking de formatos de
armação entre cinco (aviador, ovalado, quadrado, redondo, retangular). Essa
decisão está explicada em [`docs/artefatos-e-recomendador.md`](docs/artefatos-e-recomendador.md).

**Os modelos não são treinados aqui.** Eles vêm do repositório de análise
facial, como dois arquivos `.joblib`. O backend apenas os carrega e consulta.
Se os arquivos não estiverem configurados, a API continua funcionando: ela
grava as medições e devolve a recomendação vazia, sem derrubar nada.

---

## 2. O que há neste repositório

```
VIzo/
├── backend/           API REST em Django + Django REST Framework
├── frontend-mobile/   aplicativo em Flutter (Android)
├── web/               a página de apresentação, em HTML estático
├── db/init/           SQL de carga inicial do catálogo de armações
├── docker-compose.yaml        produção: banco + backend + proxy HTTPS
├── docker-compose.dev.yaml    desenvolvimento: expõe a porta do backend
├── Caddyfile          configuração do proxy reverso
└── docs/              a documentação detalhada
```

São três partes, e as duas primeiras é que formam o sistema; a terceira
apenas o apresenta.

### `backend/` — guarda as medições e produz a recomendação

Uma API REST que autentica por JWT. Ela recebe a medição que o aplicativo
calculou, valida, grava, e chama os dois classificadores para montar a
recomendação. Também serve o catálogo de armações e o histórico de medições de
cada usuário.

O ponto mais delicado dessa parte é a fronteira entre o Django e os modelos
treinados: um contrato explícito, versionado, que recusa a execução quando o
artefato não é o esperado em vez de recomendar com base em entrada errada. Isso
está em [`docs/artefatos-e-recomendador.md`](docs/artefatos-e-recomendador.md).

Detalhes em [`docs/backend.md`](docs/backend.md).

### `frontend-mobile/` — captura, calcula e apresenta

Um aplicativo Flutter para Android. Ele pede o consentimento, abre a câmera,
roda a detecção facial no próprio aparelho, calcula as proporções, envia a
medição, mostra o resultado e mantém o histórico. O usuário pode apagar
qualquer medição sua.

Detalhes em [`docs/frontend.md`](docs/frontend.md).

### `web/` — a página de apresentação

Uma página HTML estática, de arquivo único, que apresenta o projeto: o que o
VIzo faz em três passos (captura, análise, recomendação), a nota de que é um
trabalho de conclusão de curso, e os links para os dois repositórios e para as
redes do autor.

Ela não tem backend: é HTML, CSS embutido e um `<script>` pequeno, sem
formulário e sem chamada de API. Para publicá-la, basta servir a pasta `web/`
em qualquer servidor de arquivos estáticos — ou abrir o arquivo direto no
navegador.

> **O botão de download aponta para `vizo.apk`, que não está versionado.** O
> link é relativo (`href="vizo.apk"`), então ele só funciona se o APK gerado
> for colocado dentro de `web/` antes de publicar. Como gerá-lo está em
> [`docs/build-e-apk.md`](docs/build-e-apk.md#publicando-o-apk-na-página-de-apresentação).

### E o quarto projeto, que fica fora daqui

O **repositório de análise facial** é onde os classificadores são treinados e
medidos. Ele não é necessário para rodar o VIzo — os artefatos prontos já
estão versionados em `backend/modelos/`. Ele é necessário para *refazer* ou
*conferir* o treino.

---

## 3. As telas

![As telas do aplicativo VIzo](docs/imagens/telas-do-aplicativo.png)

Quatorze telas, da autenticação ao detalhe de uma medição com a recomendação.
O que cada uma faz está em [`docs/frontend.md`](docs/frontend.md#as-telas-uma-por-uma).

---

## 4. Começando rápido

### Pré-requisitos

| Para | Você precisa de |
|---|---|
| Backend via Docker | Docker Desktop (ou Docker Engine + plugin compose) |
| Backend sem Docker | Python 3.13 e um MySQL 8 acessível |
| Aplicativo | Flutter 3.3+ e o SDK do Android |

### O backend, em três comandos

```bash
cp backend/.env.example .env     # e preencha; veja a observação abaixo
docker compose -f docker-compose.yaml -f docker-compose.dev.yaml up --build
curl http://localhost:8000/api/v1/format/      # deve responder 401, e isso é o certo
```

O `401` é a resposta correta: a rota existe e exige autenticação. Se a resposta
for erro de conexão, o contêiner não subiu.

> **Atenção ao `.env`.** O `docker-compose.yaml` lê o `.env` da **raiz** do
> repositório, mas o `backend/.env.example` fala em copiá-lo para
> `backend/.env`. Além das variáveis de banco, o arquivo da raiz precisa de
> `MYSQL_ROOT_PASSWORD` e, em desenvolvimento, de `VIZO_SITE_ADDRESS=:80`.
> A conferência completa está em [`docs/docker-e-portas.md`](docs/docker-e-portas.md#o-arquivo-env).

### O aplicativo, em dois comandos

```bash
cd frontend-mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://SEU_IP:8000
```

Use o **IP da sua máquina na rede local**, e não `localhost`: para o aparelho
Android, `localhost` é ele mesmo. Sem backend algum à mão, há um modo de dados
falsos: `--dart-define=USE_FAKE_API=true`.

Para gerar o APK instalável, veja [`docs/build-e-apk.md`](docs/build-e-apk.md).

---

## 5. Portas usadas

| Porta | Quem | Quando |
|---|---|---|
| `80` | Caddy, HTTP | produção (redireciona para HTTPS) e desenvolvimento |
| `443` | Caddy, HTTPS e HTTP/3 | produção, com certificado automático |
| `8000` | Gunicorn, o Django | sempre dentro da rede dos contêineres; só sai para a máquina com o `docker-compose.dev.yaml` |
| `3306` | MySQL | sempre apenas dentro da rede dos contêineres, nunca exposta |

Em produção, **nada além do Caddy fica acessível de fora**. A explicação de por
que o arquivo de desenvolvimento não se chama `docker-compose.override.yaml`
está em [`docs/docker-e-portas.md`](docs/docker-e-portas.md).

---

## 6. Limites conhecidos

Ditos aqui porque descobri-los lendo o código custa mais caro que lê-los:

- **O APK de release é assinado com a chave de depuração.** O
  `android/app/build.gradle.kts` aponta a configuração de assinatura de release
  para a de `debug`. O APK instala e roda, mas não serve para publicação em
  loja. O `applicationId` também segue o padrão do gerador de projeto
  (`com.example.app_teste`).
- **O endereço da API está embutido no binário.** É um `--dart-define` com
  valor padrão de um IP de rede local. Trocar de servidor exige recompilar.
- **A recomendação é opcional por construção.** Se as variáveis dos modelos não
  forem preenchidas, o sistema funciona sem recomendar. Preencher apenas uma
  das duas é erro de configuração, e o backend se recusa a subir — de propósito.
- **Qualidade da recomendação.** O trabalho mediu, e os números estão na
  monografia. Não os repito aqui porque um README que cita acurácia envelhece
  junto com a próxima rodada de treino.
