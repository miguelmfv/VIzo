# Ligando os modelos treinados ao backend

Os classificadores não são treinados neste repositório. Eles vêm do
**repositório de análise facial** como dois arquivos `.joblib`, e o backend
apenas os carrega e consulta. Este capítulo explica como fazer essa ligação e,
mais importante, **o que o sistema faz quando ela está errada**.

- [As duas variáveis](#as-duas-variáveis)
- [Os dois artefatos servidos](#os-dois-artefatos-servidos)
- [Como a recomendação é produzida](#como-a-recomendação-é-produzida)
- [Por que são dois classificadores, e não um](#por-que-são-dois-classificadores-e-não-um)
- [O contrato entre o Django e o modelo](#o-contrato-entre-o-django-e-o-modelo)
- [Conferindo a montagem](#conferindo-a-montagem)
- [Trocando por um artefato novo](#trocando-por-um-artefato-novo)

Capítulo vizinho: [o backend](backend.md)

---

## As duas variáveis

```ini
VIZO_ROSTO_MODELO_PATH=/usr/src/app/modelos/modelo_formato_rosto_rotulagem_manual.joblib
VIZO_ARMACAO_MODELO_PATH=/usr/src/app/modelos/modelo_formato_armacao_base_limpa_onehot.joblib
```

Caminhos absolutos **de dentro do contêiner**. O `Dockerfile` usa
`WORKDIR /usr/src/app` e copia o `backend/` inteiro, então
`backend/modelos/x.joblib` aparece lá como `/usr/src/app/modelos/x.joblib`.

Rodando fora do Docker, use o caminho da sua máquina.

### Os três estados possíveis, e eles são deliberados

| As duas variáveis | O que acontece |
|---|---|
| ambas vazias | **o recomendador fica desligado.** A API sobe, grava medições normalmente e devolve recomendação vazia |
| ambas preenchidas | o recomendador funciona |
| **apenas uma** preenchida | o Django **se recusa a subir**, com `ImproperlyConfigured` |

O terceiro caso é o que importa. Meia configuração quase sempre é erro de
digitação ou de implantação, e deixar o sistema subir recomendando com um só
classificador produziria resultado silenciosamente errado. Falhar na partida é
barulhento e acontece antes de qualquer usuário ver qualquer coisa.

O padrão é vazio nas duas, o que significa que **clonar o repositório e subir
dá um sistema que funciona sem recomendar**. Isso é intencional: quem só quer
ver a API de pé não precisa de modelo nenhum.

### Onde o carregamento acontece

Em `VizoAppConfig.ready()`, uma vez por *worker* do Gunicorn. Os artefatos
ficam em memória; nenhuma requisição lê disco para recomendar. Em troca, trocar
de artefato exige reiniciar o contêiner.

---

## Os dois artefatos servidos

Em `backend/modelos/`, versionados no git (o `.gitattributes` os marca como
binários, para o git não corromper o *pickle* convertendo quebras de linha):

| Arquivo | Etapa | Classes |
|---|---|---|
| `modelo_formato_rosto_rotulagem_manual.joblib` | 1 | coração, losango, oval, quadrado, redondo |
| `modelo_formato_armacao_base_limpa_onehot.joblib` | 2 | aviador, ovalado, quadrado, redondo, retangular |

Os outros `.joblib` no mesmo diretório são de gerações anteriores ou de
variantes medidas e não escolhidas. Eles ficam porque são citados na
monografia; **não são servidos**.

Ambos foram gravados com scikit-learn 1.9.1 em Python 3.13.5. O
`requirements.txt` fixa essa versão de scikit-learn de propósito: um *pickle*
aberto em versão diferente emite aviso de incompatibilidade e, no pior caso,
desserializa errado.

---

## Como a recomendação é produzida

```
  medição gravada
        │
        ▼
  29 proporções faciais
        │
        ├──────────────▶  ETAPA 1: classificador de formato de rosto
        │                            │
        │                            ▼
        │                      "coração" (o vencedor, só ele)
        │                            │
        ▼                            ▼
  as mesmas 29 proporções  +  5 colunas indicadoras (rosto_eh_*)
        │
        ▼
  ETAPA 2: classificador de formato de armação
        │
        ▼
  ranking: 1º aviador, 2º redondo, 3º retangular, …
```

A etapa 2 recebe **o vencedor da etapa 1 em forma de indicador**, não a
distribuição de probabilidades. Das cinco colunas `rosto_eh_*`, uma vale 1 e as
outras 0.

Isso é a origem da armadilha de montagem mais fácil de cometer aqui: servir a
distribuição no lugar do indicador. As colunas teriam a quantidade certa e os
nomes parecidos, o modelo aceitaria a entrada sem reclamar, e recomendaria com
base em números que nunca viu no treino. Por isso os dois prefixos são
**deliberadamente diferentes** — `p_rosto_` para a distribuição, `rosto_eh_`
para o indicador — e o carregador recusa um par trocado em vez de adivinhar.

---

## Por que são dois classificadores, e não um

Poderia ser um só: proporções do rosto entram, formato de armação sai. A
cadeia em duas etapas existe por três razões.

**O formato de rosto é a linguagem da área.** A literatura de visagismo
descreve as recomendações em termos de formato de rosto, e o aviso ao usuário
precisa dizer *qual formato foi apurado* — não só qual armação sugerir.

**As duas etapas têm rótulos de procedências diferentes.** O formato de rosto
foi rotulado manualmente, fotografia por fotografia. O formato de armação veio
de uma classificação de produto, atribuída à mão produto por produto. Juntar
isso num único classificador misturaria duas fontes de erro que vale manter
separadas para poder medi-las separadamente.

**Permite medir a contribuição de cada etapa.** Com a cadeia explícita, é
possível rodar a etapa 2 **sem** o formato de rosto na entrada e comparar. Essa
comparação é um dos resultados do trabalho, e é a razão de os dois classificadores
serem artefatos independentes em vez de um modelo único.

---

## O contrato entre o Django e o modelo

A fronteira é estreita de propósito. O backend só aceita um dicionário com
**exatamente** estas cinco chaves:

| Chave | Conteúdo |
|---|---|
| `formato_rosto` | o formato apurado na etapa 1 |
| `ranking_armacoes` | lista de `{posicao, formato}`, nada mais |
| `principio` | o princípio aplicado, em texto |
| `aviso` | o aviso sobre a limitação do método |
| `versao_contrato` | hoje, `2` |

E recusa, explicitamente, estas: `probabilidades`, `confianca`,
`margem_1o_2o`, `features`. **Nenhuma porcentagem cruza a fronteira.**

A regra não é estética. Mostrar "78% de confiança" a um usuário comunica uma
precisão que o método não tem, e um número desses, uma vez exibido, é lido como
promessa. O pacote `vizo_rosto` *tem* um método que devolve as probabilidades
(`para_dicionario()`), usado em auditoria e nos testes; o backend chama
deliberadamente o outro (`para_contrato_backend()`).

Três decisões de implementação que acompanham isso:

- **Chave proibida levanta exceção, não é filtrada.** Filtrar em silêncio
  esconderia uma mudança de contrato do outro lado. Levantar faz o erro
  aparecer.
- **Chave sobrando também levanta.** O contrato é fechado nas duas direções.
- **Versão diferente de `2` é recusada.** Um artefato novo que mude o formato
  da saída falha alto, em vez de ser gravado meio compreendido no banco.

---

## Conferindo a montagem

```bash
cd backend
.venv/Scripts/python verificar_artefato_armacao.py
```

Seis conferências, sem banco e sem servidor:

1. o artefato declara o conjunto de entrada que o código espera;
2. as colunas salvas batem com esse conjunto;
3. as classes são as cinco esperadas;
4. a cadeia completa roda sobre uma linha real do CSV de medição;
5. **servir a probabilidade no lugar do indicador mudaria o resultado** — isto
   é, o modelo de fato depende da forma correta da entrada;
6. a cadeia supera o palpite fixo das três armações mais frequentes.

A quinta é a que justifica o script existir. As outras você descobriria
depurando; essa, não.

---

## Trocando por um artefato novo

1. Treine no repositório de análise facial. Os artefatos saem em `modelos/`.
2. Copie os `.joblib` para `backend/modelos/`.
3. Rode `verificar_artefato_armacao.py` **antes** de apontar as variáveis.
4. Aponte `VIZO_ROSTO_MODELO_PATH` e `VIZO_ARMACAO_MODELO_PATH`.
5. Reinicie o backend — o carregamento é na partida.
6. Se o artefato mudar o formato da saída, suba `VERSAO_CONTRATO_ACEITA` em
   `vizo_app/recommendationEngine.py` **junto**. Ele existe para que esses dois
   lados não possam divergir em silêncio.

Se o artefato novo tiver classes diferentes das listadas no pacote
`vizo_rosto`, a carga **falha** — e isso é a trava funcionando, não um defeito.
O pacote existe em duas cópias idênticas, aqui e no repositório de análise, e a
lista de classes é o que garante que um artefato não seja servido por um código
que não o entende.
