# O aplicativo

Aplicativo **Flutter** para Android. Ele pede consentimento, tira a foto, roda
a detecção facial **no próprio aparelho**, calcula as proporções, envia a
medição ao backend e mostra o resultado.

- [Rodando](#rodando)
- [Como o código está organizado](#como-o-código-está-organizado)
- [A parte que faz o trabalho de verdade: a análise facial](#a-parte-que-faz-o-trabalho-de-verdade-a-análise-facial)
- [As telas, uma por uma](#as-telas-uma-por-uma)
- [Testes](#testes)
- [Limites e pontos de atenção](#limites-e-pontos-de-atenção)

Capítulos vizinhos: [gerar o APK](build-e-apk.md) · [o backend](backend.md)

---

## Rodando

```bash
cd frontend-mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://192.168.0.10:8000
```

Troque o IP pelo **da sua máquina na rede local**. Para o aparelho Android,
`localhost` é o próprio aparelho — esse é, de longe, o erro mais comum ao subir
o projeto pela primeira vez. Descubra o seu com `ipconfig` (Windows) ou
`ip addr` (Linux).

### As duas opções de compilação

| Opção | Padrão | Efeito |
|---|---|---|
| `--dart-define=API_BASE_URL=…` | `http://192.168.18.197:8000` | endereço do backend |
| `--dart-define=USE_FAKE_API=true` | desligado | usa dados falsos e não chama rede nenhuma |

Elas são lidas em `lib/core/config/app_config.dart` por
`String.fromEnvironment`, o que significa que entram **em tempo de
compilação**. Trocar de servidor exige recompilar; não há tela de configuração.

O modo de dados falsos existe para desenvolver a interface sem backend no ar —
útil, por exemplo, para mexer na tela de recomendação sem precisar de MySQL.

---

## Como o código está organizado

Três camadas, e a regra é que a de cima nunca pula a do meio.

```
lib/
├── core/            infraestrutura que não é de nenhuma tela
│   ├── auth/        sessão e sua persistência entre aberturas do app
│   ├── config/      as opções de compilação
│   ├── device/      metadados do aparelho e do app, que vão na medição
│   ├── di/          onde as dependências são montadas
│   ├── navigation/  o esqueleto com a barra inferior
│   └── network/     o cliente HTTP, as rotas e os erros
│
├── data/            a fronteira com o backend
│   ├── models/      o que vem e vai pela rede, tipado
│   └── repository/  as chamadas; nenhuma tela fala HTTP direto
│
└── features/        uma pasta por assunto, cada uma com tela + view model
    ├── auth/        login e o portão que decide o que mostrar
    ├── camera/      pré-visualização, guia de enquadramento, disparo
    ├── consent/     o termo, antes de qualquer captura
    ├── face_analysis/  a detecção e o cálculo das proporções
    ├── home/        a lista de medições
    ├── measurements/   o que é enviado ao backend
    ├── measurements_detail/  o detalhe, o desenho do rosto e a recomendação
    └── profile/     dados do usuário e sair da conta
```

O estado é gerenciado com **Riverpod**, e cada tela tem um *view model* que
guarda o estado e conversa com o repositório. A tela não sabe que existe HTTP;
o repositório não sabe que existe tela. Isso é o que permite o modo de dados
falsos funcionar trocando uma peça só.

As chamadas de rede usam **Dio**, com dez segundos para conectar e vinte para
receber. O `api_client.dart` centraliza cabeçalho de autenticação e tradução de
erro: um `401` que chega lá vira uma exceção tipada, e não um mapa cru de JSON
subindo pela aplicação.

---

## A parte que faz o trabalho de verdade: a análise facial

Em `lib/features/face_analysis/`. É a única parte do aplicativo que contém
cálculo, e por isso a que vale entender.

| Arquivo | Papel |
|---|---|
| `face_detection_service.dart` | chama o **ML Kit** do Google e devolve os pontos do rosto. Roda local, sem rede |
| `face_geometry.dart` | as operações de geometria: distância entre pontos, largura do contorno numa altura, centro de um conjunto de pontos |
| `face_metrics_calculator.dart` | transforma os pontos nas proporções que o backend espera |
| `face_metrics.dart` | o resultado tipado |
| `face_analysis_exception.dart` | os motivos possíveis de recusa: nenhum rosto, mais de um rosto, rosto muito de lado |

As quatro proporções principais que saem daí:

| Proporção | O que compara |
|---|---|
| `heightToWidthRatio` | altura do rosto contra a largura — a medida que mais separa rosto alongado de rosto largo |
| `foreheadToFaceWidthRatio` | largura da testa contra a largura máxima |
| `jawToFaceWidthRatio` | largura da mandíbula contra a largura máxima |
| `faceWidthToEyeDistanceRatio` | largura do rosto contra a distância entre os olhos |

O cálculo completo, com as fórmulas e as 29 proporções que o modelo consome,
está documentado no **repositório de análise facial** — é lá que ele nasceu, e
este aplicativo implementa a mesma conta para a captura ao vivo.

**A fotografia não é enviada nem guardada.** O que sai do aparelho são as
proporções, a pose, e as coordenadas dos pontos. A imagem existe apenas na
memória, durante a detecção. É isso que o termo de consentimento afirma, e é a
razão de a detecção acontecer local em vez de no servidor.

---

## As telas, uma por uma

![As telas do aplicativo](imagens/telas-do-aplicativo.png)

**Consentimento.** A primeira coisa que aparece. Explica o que será coletado, o
que não será, e para quê. Sem aceitar, não há captura — o portão é de código, e
não só de interface.

**Login.** Autentica contra `POST /token/` e guarda a sessão. Reabrir o
aplicativo não exige novo login: o `session_store.dart` persiste o par de
tokens e o `auth_gate.dart` decide, na abertura, se mostra o login ou a lista.

**Lista de medições (início).** O histórico do usuário, mais recente primeiro.
Cada cartão mostra a data, o formato de rosto apurado e o primeiro colocado do
ranking de armações — e, quando ainda não há recomendação, um texto de
preenchimento em vez de um rótulo inventado. Vem de um
`GET /api/v1/measurement/` que já traz esse resumo pronto, sem uma chamada por
item.

**Câmera.** Pré-visualização com um guia de enquadramento sobreposto
(`face_guide_overlay.dart`), que é o que faz o usuário posicionar o rosto de
frente e centralizado. O disparo é sempre do usuário: não há captura
automática.

**Processando.** Não é uma tela separada: é o estado da própria tela de
câmera, com o botão de disparo bloqueado e um indicador girando, entre o toque
e a resposta do servidor. A detecção é local e rápida; o que demora é a ida ao
servidor.

**Detalhe da medição.** O resultado: as proporções, um desenho do contorno do
rosto a partir dos pontos capturados (`face_landmarks_sketch.dart` — desenhado
dos dados, não uma foto), e o acesso à recomendação.

**Recomendação.** Um painel que sobe por cima do detalhe
(`recommendation_sheet.dart`) com o formato de rosto apurado, o ranking de
formatos de armação, e uma caixa de aviso. O aviso é texto fixo do aplicativo,
escrito para o usuário entender a limitação do método — e não um texto vindo do
servidor.

**Apagar medição.** Um diálogo de confirmação
(`delete_measurement_dialog.dart`) antes do `DELETE`. Confirmado, a lista
recarrega sozinha ao voltar. A confirmação existe porque a ação é
irreversível e o dado não pode ser recapturado igual.

**Perfil.** Dados da conta e sair.

---

## Testes

```bash
cd frontend-mobile
flutter test
```

São testes de widget e de unidade, sem aparelho nem backend: os repositórios
são substituídos por dublês. Eles cobrem o cálculo das proporções, a montagem
do que é enviado, o fluxo de exclusão com confirmação, e o conteúdo do painel
de recomendação — inclusive a asserção de que o aviso mostrado é o do
aplicativo e não o do servidor.

---

## Limites e pontos de atenção

- **O endereço da API é de compilação.** Trocar de backend exige um novo build.
- **`applicationId` é o do gerador de projeto** (`com.example.app_teste`), e o
  release é assinado com a chave de depuração. Ver [`build-e-apk.md`](build-e-apk.md).
- **Só Android foi exercitado.** O projeto tem as pastas das outras
  plataformas, mas a captura depende do ML Kit e nada além do Android foi
  testado.
- **O bloco que exibia o aviso vindo do servidor está comentado** em
  `recommendation_sheet.dart`, e no lugar dele há um texto fixo do autor. É
  intencional: o aviso precisa ser o mesmo independentemente do que o modelo
  responda.
