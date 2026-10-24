# Vizo – Contexto do Frontend Mobile

> Documento de contexto para iniciar novos chats. Baseado no `lib/` enviado (12 arquivos Dart) e nas decisões de projeto. Itens que não aparecem no `lib/` estão marcados como **[PREENCHER]**.
> Última atualização: 03/10/2026

---

## 1. Visão geral do projeto

- **Projeto (TCC):** Vizo – aplicativo de detecção facial e recomendação de armações de óculos.
- **Objetivo de aprendizado:** Django, Flutter, Docker, infraestrutura, design, API e integração de tudo em um único projeto.
- **Stack:** Flutter (mobile), Django (API), Docker (infra).
- **Foco do produto:** B2C. Qualquer usuário usa o app para receber orientação de armações (não depende de atendente de ótica).
- **Recomendação:** baseada em visagismo e meramente orientativa, não definitiva. A copy da UI deve refletir isso.

## 2. Princípios que afetam o frontend

1. **Imagem processada no dispositivo.** A foto bruta nunca sai do aparelho; só JSON com métricas vai ao backend (principal mecanismo de LGPD).
2. **Consentimento explícito e informado** (LGPD, Art. 11, I) antes da coleta. **Ainda não existe tela de consentimento no código.**
3. **Acesso fail-closed:** medidas e recomendações são, por padrão, acessíveis só para usuário autenticado e dono.
4. **Decisões em aberto** (podem gerar telas de compartilhamento): uso de `public_id` para acesso não autenticado, `share_token` revogável, rate limiting, flag público/privado por medição, e compartilhamento de `Recommendation.recommendation_uuid` com expiração.

## 3. Estado atual do código (`lib/`)

### 3.1 Estrutura de pastas (feature-first)

```
lib/
├── main.dart
├── core/
│   └── navigation/
│       └── main_scaffold.dart
├── features/
│   ├── camera/
│   │   ├── camera_page.dart
│   │   ├── camera_view_model.dart
│   │   └── widgets/
│   │       ├── camera_controls.dart
│   │       ├── camera_header.dart
│   │       ├── camera_preview_area.dart
│   │       └── face_guide_overlay.dart
│   └── home/
│       ├── home_screen.dart
│       └── widgets/
│           └── measurement_card.dart
└── shared/
    ├── themes/app_theme.dart
    └── widgets/app_navigation_bar.dart
```

- **Nome do pacote Flutter:** `face_app` (imports como `package:face_app/...`).
- Os arquivos usam finais de linha CRLF (Windows) em parte do código.

### 3.2 Dependências identificadas pelos imports (sem `pubspec.yaml` ainda)

| Pacote | Uso |
|---|---|
| `camera` | Preview e captura |
| `flutter_animate` | Animações de entrada (home e cards) |
| `google_fonts` | Fontes DM Sans / DM Serif Display |

O tema também referencia `fontFamily: 'DMSans'` e `'DMSerifDisplay'` (fontes locais?). **[PREENCHER]** confirmar no `pubspec.yaml`.

### 3.3 Arquitetura e padrões

- **Gerenciamento de estado:** nenhum pacote. O `CameraViewModel` é um `ChangeNotifier`, consumido na UI com `ListenableBuilder` (padrão MVVM simples). A home é `StatelessWidget` com dados estáticos.
- **Navegação:** duas camadas.
  - `MainScaffold` (StatefulWidget) com `IndexedStack` e aba controlada por `_currentIndex` (0 = Início, 1 = Perfil).
  - A câmera abre por `Navigator.push(MaterialPageRoute(...))` a partir do botão central da barra inferior.
- **Sem camada de dados ainda:** não há models, repositório, cliente HTTP, autenticação, armazenamento local nem testes.
- **Tema centralizado** em `AppColors` e `AppTheme.dark` (Material 3, tema escuro).

### 3.4 Telas e componentes

| Arquivo | O que faz |
|---|---|
| `main.dart` | `runApp(MediLogApp)`, `MaterialApp` com `AppTheme.dark` e `home: MainScaffold` |
| `main_scaffold.dart` | Casca com `IndexedStack` + `AppNavigationBar`. Aba Perfil é placeholder (`'Em breve'`) |
| `app_navigation_bar.dart` | Barra inferior customizada (72 px): Início, botão central de câmera com gradiente, Perfil. Inclui `NavItem` |
| `home_screen.dart` | AppBar com logo e avatar, título "últimas fotos batidas", lista de `MeasurementCard` com **dados estáticos** (nome, formato do rosto, formato da armação, data) |
| `measurement_card.dart` | Card do histórico, recebe strings simples; animação escalonada por `index` |
| `camera_page.dart` | Tela imersiva: trava portrait, `immersiveSticky`, observa ciclo de vida (libera a câmera em `inactive`, reinicia em `resumed`), captura com feedback háptico. Pós-captura só mostra SnackBar; há `TODO` para tela de preview |
| `camera_view_model.dart` | Inicializa câmera, captura, alterna frontal/traseira, flash (torch), dispose |
| `camera_controls.dart` | Barra de controles: flip, captura (botão grande com loading), flash. Com `Semantics` |
| `camera_header.dart` | Header com botão voltar e título `'FaceID'` (com comentário para trocar pelo nome real) |
| `camera_preview_area.dart` | Área arredondada com `CameraPreview`, overlay e label "POSICIONE SEU ROSTO" |
| `face_guide_overlay.dart` | Oval tracejado pulsante (`CustomPainter`, 160×210) e corner brackets. Comentário planeja trocar por face mesh do ML Kit |

### 3.5 Design system

- **Cores (`AppColors`):** background `0xFF0D0F14`, surface `0xFF161920`, card `0xFF1E2230`, border `0xFF2A2F42`, accent verde-menta `0xFF4FFFB0`, accentDark `0xFF2EE89A`, purple `0xFF7C6DFA`, textPrimary `0xFFE8ECF4`, textMuted `0xFF6B7390`, success/warning/error.
- **Tipografia:** DM Serif Display (títulos) e DM Sans (corpo).
- **Estilo:** escuro, com gradiente verde-menta → roxo nos elementos de destaque; cards com borda e raio 14; câmera com raio 24.

## 4. Pendências, inconsistências e pontos de atenção

**Funcional**
- A câmera inicia em **traseira** (`_isFrontCamera = false`). Para captura de rosto, o padrão provavelmente deveria ser frontal.
- Em `initCamera`, depois do `catch`, `_isCameraReady = true` é definido **mesmo se a inicialização falhou**. Isso pode tentar mostrar um `CameraPreview` sem controller válido.
- `capturePhoto` tem código inalcançável depois do `return image.path` (resto da simulação antiga).
- `CameraPreview` dentro de `StackFit.expand` tende a esticar a imagem (perde a proporção). Vale usar `FittedBox`/`AspectRatio` com `BoxFit.cover`.
- Flash em modo `torch` normalmente não funciona na câmera frontal; a UI não trata isso.
- Ciclo de vida: `resumed` chama `initCamera()` sem checar se já existe controller ativo (risco de inicialização duplicada).
- `flipCamera` chama `disposeCamera()` sem `await` antes de `initCamera()` (o `dispose` do controller é assíncrono).

**Consistência e limpeza**
- **Nome do app inconsistente:** `MediLog` (main/home), `FaceID` (câmera), `Vizo` (projeto). Provavelmente restos de template.
- Imports sem uso (`home_screen.dart` no `main.dart`; `camera_page` e `home_screen` no `app_navigation_bar.dart`; `cupertino.dart` em dois arquivos).
- Comentários de cabeçalho com caminhos que não correspondem à estrutura real (`lib/core/theme/...`, `features/home/presentation/...`).
- `withOpacity` está deprecated nas versões recentes do Flutter (substituir por `withValues(alpha: ...)`).
- `cardTheme` está comentado no tema.
- Algumas fontes/estilos são aplicados por `GoogleFonts` e outros pelo `TextTheme`; convém padronizar.
- O `AppNavigationBar` instancia `CameraPage` direto (acoplamento da `shared` com uma `feature`).

**Não implementado ainda**
- Tela de consentimento (LGPD), login/cadastro, perfil, preview/confirmação da foto, resultados/recomendação.
- Extração de landmarks/métricas faciais no dispositivo (planejado: ML Kit; verificar qual pacote individual `google_mlkit_*` e suporte por plataforma, já que o umbrella `google_ml_kit` costuma ser desencorajado).
- Cliente HTTP e models para a API Django.
- Persistência/local storage do histórico (o comentário do card menciona "sem Hive, sem provider", sugerindo que foram cogitados).

## 5. Contrato com o backend

- **Produz (envia):** JSON com métricas faciais extraídas no dispositivo (ex.: largura do rosto, tom de pele e outras derivadas de landmarks), com consentimento.
- **Consome (recebe):** formato do rosto, tamanho de armação, armação recomendada.
- **ML no backend/projeto:** modelos independentes por tarefa (formato do rosto, tamanho, recomendação), Random Forest (scikit-learn).
- **[PREENCHER]** Endpoints, campos exatos dos JSONs, autenticação (token/JWT?), URL base por ambiente.

## 6. Validação (impacto no app)

- Plano: aplicar o app em usuários de qualquer público e comparar a armação recomendada com a que a pessoa realmente usa, via questionário.
- Possível pesquisa de campo em óticas, registrando armação escolhida (`eyeglassFrame`) e métricas, sempre com consentimento.
- O app pode precisar de um fluxo para registrar a armação que a pessoa usa.

## 7. Itens ainda desconhecidos

| Tema | Situação |
|---|---|
| `pubspec.yaml` (versões, fontes, assets) | [PREENCHER] |
| Versão do Flutter/Dart (o código usa `WidgetStateProperty`, então Flutter ≥ 3.22) | [PREENCHER] |
| Permissões de câmera (AndroidManifest / Info.plist) | [PREENCHER] |
| Plataformas-alvo (Android, iOS) | [PREENCHER] |
| Protótipo/Figma | [PREENCHER] |
| Gerenciamento de estado definitivo (Provider, Riverpod, Bloc ou manter ChangeNotifier) | Decisão pendente |

## 8. Como trabalhar neste projeto

- Os textos acadêmicos são escritos por você; eu reviso, sugiro citações e corrijo sem reescrever, salvo pedido explícito.
- Conteúdo primeiro, formatação depois.
- Decisões não bloqueantes são adiadas e documentadas.
- Julgamento técnico direto e profissional.
- Cada conversa tende a tratar um componente (ML, API, redação, Docker, frontend).
