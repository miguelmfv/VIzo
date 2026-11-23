// lib/shared/constants/formato_rotulos.dart
//
// Rotulo visivel dos formatos, para as DUAS telas que os mostram: o card do
// historico (`features/home/widgets/measurement_card.dart`) e o popup da
// recomendacao (`features/measurements_detail/widgets/recommendation_sheet.dart`).
//
// Por que estes mapas moram aqui e nao no bloco de texto do popup, onde
// nasceram: quando o card do historico passou a mostrar o mesmo par, eles
// deixaram de ser texto DE UMA TELA e viraram vocabulario do app. A
// alternativa era a Home importar um widget da tela de detalhe, que arrasta
// `material.dart` e os widgets do sheet inteiro para dentro do historico por
// causa de duas consultas a mapa.
//
// TABELA UNICA, de proposito. Se as duas telas tivessem cada uma a sua, elas
// voltariam a divergir -- foi exatamente isso que produziu "armacao redondo"
// num lugar e "Redonda" no outro, que esta correcao veio desfazer.
//
// TEXTO PROVISORIO: estes rotulos sao de interface e seguem a mesma regra do
// bloco de texto do `recommendation_sheet.dart` -- o autor pode substituir.

/// Rotulo do formato de ROSTO. Vocabulario de ROSTO, 4 valores.
///
/// SEPARADO de [_rotuloDeArmacao] de proposito, e os dois NAO devem ser
/// unificados: `quadrado` e `redondo` existem nos DOIS vocabularios com
/// significados diferentes. Um `face_shape == "redondo"` nao tem relacao
/// nenhuma com a armacao `redondo`. Mapa unico convidaria a procurar um na
/// lista do outro.
const Map<String, String> _rotuloDeRosto = {
  'diamante': 'Diamante',
  'oval': 'Oval',
  'quadrado': 'Quadrado',
  'redondo': 'Redondo',
};

/// Rotulo do formato de ARMACAO. Vocabulario de ARMACAO, 7 valores.
///
/// Os rotulos estao no FEMININO porque concordam com "armacao": a armacao e
/// redonda, nao redondo. E a razao de existir desta tabela -- o card do
/// historico escrevia o valor cru do servidor e saia "armacao redondo".
const Map<String, String> _rotuloDeArmacao = {
  'quadrado': 'Quadrada',
  'retangular': 'Retangular',
  'redondo': 'Redonda',
  'ovalado': 'Ovalada',
  'gatinho': 'Gatinho',
  'aviador': 'Aviador',
  'coracao': 'Coração',
};

/// Os 7 formatos de ARMACAO que o dataset conhece, na ordem de
/// `FORMATOS_ARMACAO` de `visagismo.py`.
///
/// E o vocabulario de referencia, e nao uma lista a exibir: o ranking que a
/// tela mostra e sempre o que o servidor mandou, de 3 a 6 entradas, nunca
/// estes 7. Veio do `recommendation_sheet.dart`, onde servia para calcular os
/// nao recomendados -- secao que o autor mandou remover. Hoje quem o usa sao
/// os testes, para afirmar que o vocabulario de armacao nao se cruza com o de
/// rosto.
const List<String> kFormatosArmacaoDataset = [
  'quadrado',
  'retangular',
  'redondo',
  'ovalado',
  'gatinho',
  'aviador',
  'coracao',
];

/// Rotulo visivel de um formato de ROSTO. Devolve o valor cru quando o
/// formato nao e conhecido -- nunca inventa e nunca cai no vocabulario de
/// armacao.
String rotuloDeRostoVisivel(String faceShape) =>
    _rotuloDeRosto[faceShape] ?? faceShape;

/// Rotulo visivel de um formato de ARMACAO. Mesma regra: valor cru quando
/// desconhecido, e nunca cai no vocabulario de rosto.
String rotuloDeArmacaoVisivel(String formatoArmacao) =>
    _rotuloDeArmacao[formatoArmacao] ?? formatoArmacao;
