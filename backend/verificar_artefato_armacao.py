"""Confere que o artefato de armacao servido pelo backend produz as
probabilidades certas pelo caminho de producao.

Motivo de existir. O artefato apontado por ``VIZO_ARMACAO_MODELO_PATH`` passou
a ser o de conjunto ``features+rosto_onehot`` -- o de maior acuracia medida
(0,443 contra 0,422 de ``features+probs_rosto``). A diferenca entre os dois nao
e so o arquivo: o one-hot consome **um rotulo** de formato de rosto, nao a
distribuicao. Quem monta essa coluna agora e ``vizo_rosto.modelo_armacao``, no
backend, e nao mais o script de treino. Um erro ali -- ordem de coluna trocada,
one-hot do segundo colocado, coluna zerada por par mal casado de artefatos --
nao levanta excecao nenhuma: devolve um ranking plausivel e errado.

Este script compara, linha a linha, as probabilidades que o caminho de producao
devolve com as que o estimador devolve quando a entrada e montada do zero, do
jeito que ``treinar_modelo_armacao_base_limpa.py`` montou no treino. Se as duas
baterem em todas as linhas da base, a montagem do backend esta correta.

Uso::

    .venv/Scripts/python verificar_artefato_armacao.py
    python verificar_artefato_armacao.py --csv <caminho> --amostra 200

Nada aqui treina, grava artefato ou toca no banco. Codigo de saida 0 se tudo
passou, 1 se alguma conferencia falhou.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
import pandas as pd

AQUI = Path(__file__).resolve().parent
sys.path.insert(0, str(AQUI))

from vizo_rosto import carregar, carregar_armacao  # noqa: E402
from vizo_rosto.modelo_armacao import (  # noqa: E402
    PREFIXO_PROB_ROSTO,
    PREFIXO_ROSTO_ONEHOT,
    ProbabilidadeDeRostoAusenteError,
)

#: Os mesmos defaults do `.env` de producao, mas em caminho local.
ARMACAO_PADRAO = AQUI / "modelos" / "modelo_formato_armacao_base_limpa_onehot.joblib"
ROSTO_PADRAO = AQUI / "modelos" / "modelo_formato_rosto_rotulagem_manual.joblib"

#: A base em que o artefato foi treinado e medido. Fica no repositorio de
#: analise, fora do backend: este script e de bancada, nao roda no container.
CSV_PADRAO = (
    AQUI.parent.parent
    / "facial_metrics_analisys"
    / "resultados"
    / "test-miguel-1"
    / "teste-miguel-visagismo-rostoEarmacao - review_com_prob_rosto.csv"
)

#: Colunas do CSV que nao sao feature facial. Copiado de
#: `treinar_modelo_armacao_base_limpa.py`; se divergir, a entrada montada aqui
#: nao e a do treino e a comparacao nao prova nada.
NAO_FEATURES: tuple[str, ...] = (
    "relative_path",
    "file_name",
    "pose_yaw",
    "frame_shape",
    "model_id",
    "rosto_top1",
    "rosto_top2",
)

#: Diferenca maxima tolerada entre os dois caminhos. Nao e tolerancia de
#: modelo: e a mesma floresta, nos mesmos dados, entao a unica diferenca
#: legitima e ruido de ponto flutuante na montagem do DataFrame.
TOLERANCIA = 1e-12


class Falha(Exception):
    """Uma conferencia nao passou."""


_falhas: list[str] = []


def conferir(condicao: bool, titulo: str, detalhe: str = "") -> None:
    marca = "OK  " if condicao else "FALHA"
    print(f"  [{marca}] {titulo}")
    if not condicao:
        if detalhe:
            print(f"         {detalhe}")
        _falhas.append(titulo)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--armacao", default=str(ARMACAO_PADRAO))
    ap.add_argument("--rosto", default=str(ROSTO_PADRAO))
    ap.add_argument("--csv", default=str(CSV_PADRAO))
    ap.add_argument(
        "--amostra",
        type=int,
        default=0,
        help="confere so as N primeiras linhas (0 = todas). Para rodada rapida.",
    )
    args = ap.parse_args()

    print("=" * 78)
    print("1. CARGA PELO CAMINHO DE PRODUCAO")
    print("=" * 78)

    modelo_rosto = carregar(args.rosto)
    modelo = carregar_armacao(args.armacao)

    print(f"  artefato de rosto  : {Path(args.rosto).name}")
    print(f"  artefato de armacao: {Path(args.armacao).name}")
    print(f"  conjunto_entrada   : {modelo.conjunto_entrada}")
    print(f"  classes de armacao : {list(modelo.classes)}")
    print(f"  classes de rosto   : {list(modelo_rosto.classes)}")
    print(f"  colunas de entrada : {len(modelo.features)}")
    print(f"  colunas de rosto   : {list(modelo.colunas_de_rosto)}")

    print()
    print("=" * 78)
    print("2. O ARTEFATO E O QUE SE QUER SERVIR")
    print("=" * 78)

    conferir(
        modelo.conjunto_entrada == "features+rosto_onehot",
        "conjunto de entrada e 'features+rosto_onehot' (o de maior acuracia)",
        f"obtido: '{modelo.conjunto_entrada}'",
    )
    conferir(
        modelo.usa_onehot_de_rosto and modelo.usa_probabilidades_de_rosto,
        "o pacote reconhece o one-hot e exige a etapa de rosto",
    )
    esperadas_onehot = tuple(f"{PREFIXO_ROSTO_ONEHOT}{c}" for c in modelo_rosto.classes)
    conferir(
        tuple(modelo.colunas_de_rosto) == esperadas_onehot,
        "ha uma coluna one-hot por classe do modelo de rosto carregado",
        f"esperadas {list(esperadas_onehot)}, obtidas {list(modelo.colunas_de_rosto)}",
    )
    conferir(
        not any(n.startswith(PREFIXO_PROB_ROSTO) for n in modelo.features),
        f"nenhuma coluna '{PREFIXO_PROB_ROSTO}*' sobrou na entrada",
    )
    conferir(
        len(modelo.colunas_de_face) == len(modelo_rosto.features),
        "as colunas faciais sao as mesmas 29 do modelo de rosto",
        f"{len(modelo.colunas_de_face)} contra {len(modelo_rosto.features)}",
    )
    metricas = dict(modelo.metricas_do_escolhido)
    print(f"  metricas gravadas no artefato: {metricas}")
    conferir(
        bool(metricas) and abs(metricas.get("acuracia", 0) - 0.4163) < 5e-4,
        "o artefato carrega a acuracia medida do estimador que foi versionado",
        f"obtido: {metricas.get('acuracia')}",
    )

    print()
    print("=" * 78)
    print("3. A ETAPA DE ROSTO CONTINUA OBRIGATORIA")
    print("=" * 78)

    features_falsas = {nome: 1.0 for nome in modelo.colunas_de_face}
    try:
        modelo.ranquear(features_falsas)
    except ProbabilidadeDeRostoAusenteError:
        conferir(True, "ranquear() sem previsao de rosto e recusado")
    except Exception as exc:  # pragma: no cover - so aparece se algo quebrar
        conferir(False, "ranquear() sem previsao de rosto e recusado", f"{type(exc).__name__}: {exc}")
    else:
        conferir(False, "ranquear() sem previsao de rosto e recusado", "nao levantou nada")

    print()
    print("=" * 78)
    print("4. AS PROBABILIDADES, LINHA A LINHA, CONTRA A MONTAGEM DO TREINO")
    print("=" * 78)

    caminho_csv = Path(args.csv)
    if not caminho_csv.is_file():
        print(f"  CSV nao encontrado em '{caminho_csv}'.")
        print("  As conferencias 4 e 5 precisam da base de treino. Passe --csv.")
        _falhas.append("base de treino indisponivel")
        return _fechar()

    df = pd.read_csv(caminho_csv)
    if args.amostra > 0:
        df = df.head(args.amostra).copy()

    colunas_face = [c for c in df.columns if c not in NAO_FEATURES]
    X = df[colunas_face].apply(pd.to_numeric, errors="coerce")
    # O treino preencheu NaN com a mediana da coluna antes de prever o rosto.
    # Repetido aqui para que os dois caminhos recebam exatamente o mesmo numero:
    # o que se compara e a montagem da linha, nao a politica de ausente (que no
    # backend e recusar a medicao, D-56).
    X = X.fillna(X.median())
    rosto_csv = df["rosto_top1"].astype(str)

    print(f"  CSV   : {caminho_csv.name}")
    print(f"  linhas: {len(df)}  |  colunas faciais: {len(colunas_face)}")

    conferir(
        sorted(colunas_face) == sorted(modelo.colunas_de_face),
        "as colunas faciais do CSV sao as do contrato do artefato",
    )

    classes_rosto = list(modelo_rosto.classes)

    # --- caminho de REFERENCIA: monta a entrada como o script de treino ---
    onehot_ref = pd.get_dummies(
        rosto_csv, prefix=PREFIXO_ROSTO_ONEHOT.rstrip("_"), prefix_sep="_"
    ).astype(float)
    for classe in classes_rosto:
        coluna = f"{PREFIXO_ROSTO_ONEHOT}{classe}"
        if coluna not in onehot_ref.columns:
            onehot_ref[coluna] = 0.0
    onehot_ref = onehot_ref[[f"{PREFIXO_ROSTO_ONEHOT}{c}" for c in classes_rosto]]
    X_ref = pd.concat([X, onehot_ref], axis=1)[list(modelo.features)]
    proba_ref = modelo.estimador.predict_proba(X_ref)

    # --- caminho de PRODUCAO: rosto -> ranquear(), uma linha por vez ---
    proba_prod = np.zeros_like(proba_ref)
    top1_prod: list[str] = []
    soma_ok = True
    ordem_ok = True
    onehot_ok = True

    classes_armacao = list(modelo.classes)
    for i, (_, linha) in enumerate(X.iterrows()):
        features = {nome: float(v) for nome, v in linha.items()}
        previsao_rosto = modelo_rosto.prever(features)
        top1_prod.append(previsao_rosto.formato)

        # A linha que o backend monta de fato, antes do predict_proba.
        montada = modelo._montar_linha(features, previsao_rosto)
        colunas_oh = [f"{PREFIXO_ROSTO_ONEHOT}{c}" for c in classes_rosto]
        vetor_oh = montada[colunas_oh].iloc[0].to_numpy()
        if not (vetor_oh.sum() == 1.0 and vetor_oh[classes_rosto.index(previsao_rosto.formato)] == 1.0):
            onehot_ok = False

        previsao = modelo.ranquear(features, previsao_rosto)
        probs = previsao.probabilidades
        proba_prod[i] = [probs[c] for c in classes_armacao]

        if abs(sum(probs.values()) - 1.0) > 1e-9:
            soma_ok = False
        ordenadas = [item.probabilidade for item in previsao.ranking]
        if ordenadas != sorted(ordenadas, reverse=True):
            ordem_ok = False

    divergentes_rosto = int((pd.Series(top1_prod, index=df.index) != rosto_csv).sum())
    conferir(
        divergentes_rosto == 0,
        "o formato de rosto previsto no backend == 'rosto_top1' do CSV de treino",
        f"{divergentes_rosto} de {len(df)} linhas divergem: o par de artefatos nao e o do treino",
    )
    conferir(onehot_ok, "a coluna one-hot montada marca exatamente a classe prevista")

    maior_diferenca = float(np.max(np.abs(proba_prod - proba_ref)))
    print(f"  maior diferenca absoluta entre os dois caminhos: {maior_diferenca:.3e}")
    conferir(
        maior_diferenca <= TOLERANCIA,
        "as probabilidades do caminho de producao == as da montagem do treino",
        f"maior diferenca {maior_diferenca:.3e} acima da tolerancia {TOLERANCIA:.0e}",
    )
    conferir(soma_ok, "cada ranking soma 1,0")
    conferir(ordem_ok, "cada ranking vem ordenado do mais provavel para o menos")

    iguais_top1 = int(
        (np.argmax(proba_prod, axis=1) == np.argmax(proba_ref, axis=1)).sum()
    )
    conferir(
        iguais_top1 == len(df),
        "o primeiro colocado e o mesmo nos dois caminhos",
        f"{len(df) - iguais_top1} linhas divergem",
    )

    print()
    print("=" * 78)
    print("5. O ONE-HOT NAO E A PROBABILIDADE DISFARCADA")
    print("=" * 78)

    # Se o backend estivesse passando as probabilidades moles no lugar do
    # one-hot, a conferencia 4 passaria em qualquer base onde o top-1 fosse
    # quase sempre dominante. Esta mostra que as duas entradas dao rankings
    # diferentes, ou seja, que a conferencia 4 tem o que distinguir.
    P = pd.DataFrame(
        modelo_rosto.estimador.predict_proba(X[list(modelo_rosto.features)]),
        columns=[f"{PREFIXO_ROSTO_ONEHOT}{c}" for c in classes_rosto],
        index=X.index,
    )
    X_mole = pd.concat([X, P], axis=1)[list(modelo.features)]
    proba_mole = modelo.estimador.predict_proba(X_mole)
    diferenca_mole = float(np.max(np.abs(proba_prod - proba_mole)))
    print(f"  maior diferenca contra a entrada com probabilidade mole: {diferenca_mole:.3e}")
    conferir(
        diferenca_mole > 1e-6,
        "servir probabilidade no lugar do one-hot mudaria o resultado",
        "as duas entradas dao o mesmo numero: a conferencia 4 nao distingue nada",
    )

    print()
    print("=" * 78)
    print("6. UMA LINHA, POR EXTENSO")
    print("=" * 78)

    features_0 = {nome: float(v) for nome, v in X.iloc[0].items()}
    previsao_rosto_0 = modelo_rosto.prever(features_0)
    previsao_0 = modelo.ranquear(features_0, previsao_rosto_0)
    print(f"  arquivo         : {df.iloc[0].get('file_name', '?')}")
    print(f"  rosto previsto  : {previsao_rosto_0.formato} (confianca {previsao_rosto_0.confianca:.3f})")
    print(f"  rosto no CSV    : {rosto_csv.iloc[0]}")
    print(f"  armacao real    : {df.iloc[0].get('frame_shape', '?')}")
    print(f"  conjunto_entrada: {previsao_0.conjunto_entrada}")
    for item in previsao_0.ranking:
        print(f"    {item.posicao}. {item.formato:<12} {item.probabilidade:.4f}")
    print(f"  soma            : {sum(previsao_0.probabilidades.values()):.12f}")
    print(f"  supera ranking fixo das 3 mais frequentes? {modelo.supera_ranking_fixo}")

    return _fechar()


def _fechar() -> int:
    print()
    print("=" * 78)
    if _falhas:
        print(f"RESULTADO: {len(_falhas)} CONFERENCIA(S) FALHARAM")
        for f in _falhas:
            print(f"  - {f}")
        print("=" * 78)
        return 1
    print("RESULTADO: TODAS AS CONFERENCIAS PASSARAM")
    print("=" * 78)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
