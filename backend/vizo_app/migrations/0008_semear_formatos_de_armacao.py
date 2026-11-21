"""Semeia os 7 formatos de armacao na tabela `Format` (D-65).

Por que esta migracao existe: `Recommendation.recommended_format` e uma FK
NOT NULL, e o recomendador devolve o formato de armacao como **texto**
(`quadrado`, `retangular`, ...). Sem uma linha de `Format` para cada um desses
nomes, nenhuma `Recommendation` pode ser gravada.

Dois cuidados, os dois por causa do estado real do banco de desenvolvimento
conferido em 21/11/2026:

1. **Idempotencia e tolerancia a caixa e acento.** A tabela tem linhas
   inseridas a mao. A comparacao usa `_normalizar`, que casa `Redondo`,
   `REDONDO` e `redondo` como o mesmo nome, e `coracao` com `coração`.

2. **A tabela NAO estava vazia, e estava em outro idioma.** O que havia antes
   desta migracao, com os ids originais:

       id 1  round
       id 2  square
       id 3  diamond      <- formato de ROSTO, nao de armacao
       id 4  aviator      <- referenciado por EyeglassFrame 'Rayban Aviador Rosa'
       id 7  hexagonal    <- nao e um dos 7 do dataset

   Esta migracao e **estritamente aditiva**: nao renomeia, nao apaga e nao
   funde linha nenhuma. Renomear `round` para `redondo` mudaria dado que o
   autor criou e que tem produto de catalogo apontado para ele; fundir exigiria
   decidir qual id sobrevive. As duas coisas sao decisao do autor, nao de uma
   migracao. A consequencia, registrada como divida: a tabela passa a ter
   `round` e `redondo`, `square` e `quadrado`, `aviator` e `aviador` como
   linhas distintas, e os `EyeglassFrame` existentes continuam apontados para
   as linhas em ingles. A migracao imprime isso no `migrate` para que nao
   passe em silencio.
"""

from __future__ import annotations

import unicodedata

from django.db import migrations

#: Os 7 formatos de **armacao** do dataset, na ordem de
#: `vizo_rosto.visagismo.FORMATOS_ARMACAO`. Chumbados aqui de proposito, e nao
#: importados do model nem do pacote de analise: uma data migration tem de
#: continuar fazendo o mesmo daqui a um ano, mesmo que o vocabulario mude.
#:
#: `coracao` entra na tabela, embora nenhuma regra de visagismo o recomende
#: (D-44): ele e um formato de armacao que o catalogo pode ter, e o que nao
#: acontece e ele aparecer num `frame_ranking`.
FORMATOS_ARMACAO = (
    "quadrado",
    "retangular",
    "redondo",
    "ovalado",
    "gatinho",
    "aviador",
    "coracao",
)

#: Nomes em outro idioma que designam o MESMO conceito de um dos 7. Serve
#: unicamente para o aviso impresso: nada nesta migracao renomeia ou funde.
SINONIMOS_EM_INGLES = {
    "round": "redondo",
    "square": "quadrado",
    "rectangular": "retangular",
    "rectangle": "retangular",
    "oval": "ovalado",
    "cat eye": "gatinho",
    "cateye": "gatinho",
    "cat-eye": "gatinho",
    "aviator": "aviador",
    "heart": "coracao",
}


def _normalizar(nome: str) -> str:
    """Reduz um nome a uma chave comparavel: sem espaco nas pontas, minusculo
    e sem acento. `' Coração '` e `'coracao'` viram a mesma chave."""
    sem_acento = unicodedata.normalize("NFKD", str(nome or ""))
    sem_acento = "".join(c for c in sem_acento if not unicodedata.combining(c))
    return sem_acento.strip().lower()


def semear(apps, schema_editor):
    Format = apps.get_model("vizo_app", "Format")

    existentes: dict[str, list] = {}
    for linha in Format.objects.all().order_by("id"):
        existentes.setdefault(_normalizar(linha.name), []).append(linha)

    print("")
    print("    [0008] Format antes da semeadura: %d linha(s)" % sum(
        len(v) for v in existentes.values()
    ))
    for chave, linhas in sorted(existentes.items()):
        for linha in linhas:
            print("      id=%s name=%r" % (linha.id, linha.name))

    criados, ja_existiam = [], []
    for nome in FORMATOS_ARMACAO:
        chave = _normalizar(nome)
        if chave in existentes:
            ja_existiam.append(nome)
            continue
        linha = Format.objects.create(name=nome)
        existentes[chave] = [linha]
        criados.append(nome)

    print("    [0008] criados: %s" % (criados or "nenhum"))
    print("    [0008] ja existiam (nao tocados): %s" % (ja_existiam or "nenhum"))

    # Avisos: duplicidade de conceito entre idiomas, e linhas fora dos 7.
    colisoes = [
        (linha.id, linha.name, SINONIMOS_EM_INGLES[chave])
        for chave, linhas in sorted(existentes.items())
        if chave in SINONIMOS_EM_INGLES
        for linha in linhas
    ]
    if colisoes:
        print("    [0008] AVISO: linhas em ingles designando o mesmo conceito de")
        print("           um dos 7. Nada foi renomeado nem fundido (decisao do autor):")
        for id_, nome, equivalente in colisoes:
            print("             id=%s %r  ==  %r" % (id_, nome, equivalente))

    canonicos = {_normalizar(n) for n in FORMATOS_ARMACAO}
    estranhos = [
        (linha.id, linha.name)
        for chave, linhas in sorted(existentes.items())
        if chave not in canonicos and chave not in SINONIMOS_EM_INGLES
        for linha in linhas
    ]
    if estranhos:
        print("    [0008] AVISO: linhas que nao correspondem a nenhum dos 7 formatos")
        print("           de armacao do dataset:")
        for id_, nome in estranhos:
            print("             id=%s %r" % (id_, nome))

    duplicadas = {
        chave: [linha.id for linha in linhas]
        for chave, linhas in existentes.items()
        if len(linhas) > 1
    }
    if duplicadas:
        print("    [0008] AVISO: nomes repetidos (a tabela nao tem unique em `name`):")
        for chave, ids in sorted(duplicadas.items()):
            print("             %r -> ids %s" % (chave, ids))
    print("")


def desfazer(apps, schema_editor):
    """Nao apaga nada, de proposito.

    Depois desta migracao, `EyeglassFrame.format` e
    `Recommendation.recommended_format` podem estar apontados para as linhas
    semeadas, e as duas FKs sao `on_delete=CASCADE`: apagar um `Format` levaria
    com ele armacoes do catalogo e recomendacoes. Um rollback de schema nao
    deve destruir dado. A reversao, se um dia for necessaria, e uma operacao
    manual e consciente.
    """
    print("")
    print("    [0008] reversao nao apaga Format: as FKs sao CASCADE e levariam")
    print("           EyeglassFrame e Recommendation com elas.")
    print("")


class Migration(migrations.Migration):

    dependencies = [
        ("vizo_app", "0007_recommendation_advisory_recommendation_face_shape_and_more"),
    ]

    operations = [
        migrations.RunPython(semear, desfazer),
    ]
