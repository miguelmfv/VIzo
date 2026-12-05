# Gerando o APK e instalando num aparelho

Como transformar o projeto Flutter num arquivo `.apk` instalável, e o que
conferir antes.

- [O comando](#o-comando)
- [Onde o arquivo aparece](#onde-o-arquivo-aparece)
- [Instalando no aparelho](#instalando-no-aparelho)
- [Sobre a assinatura](#sobre-a-assinatura)
- [As permissões que o aplicativo pede](#as-permissões-que-o-aplicativo-pede)
- [Antes de gerar, confira](#antes-de-gerar-confira)
- [Problemas comuns](#problemas-comuns)

Capítulo vizinho: [o aplicativo](frontend.md)

---

## O comando

```bash
cd frontend-mobile
flutter pub get
flutter build apk --release --dart-define=API_BASE_URL=http://192.168.0.10:8000
```

**O `--dart-define` não é opcional na prática.** O endereço da API entra no
binário em tempo de compilação; esquecer a opção produz um APK que aponta para
o IP padrão escrito no código, e que portanto não vai achar o seu servidor.

### As três variações úteis

```bash
# APK único, serve em qualquer aparelho — maior, mais simples
flutter build apk --release --dart-define=API_BASE_URL=http://SEU_IP:8000

# um APK por arquitetura — cada um bem menor
flutter build apk --split-per-abi --release --dart-define=API_BASE_URL=http://SEU_IP:8000

# para loja (Play Store), o formato é outro
flutter build appbundle --release --dart-define=API_BASE_URL=https://seu.dominio
```

Para apresentação e demonstração, o primeiro é o certo: um arquivo, instala em
qualquer aparelho.

---

## Onde o arquivo aparece

| Comando | Caminho |
|---|---|
| `build apk` | `build/app/outputs/flutter-apk/app-release.apk` |
| `build apk --split-per-abi` | `…/app-arm64-v8a-release.apk` e os demais |
| `build appbundle` | `build/app/outputs/bundle/release/app-release.aab` |

Os caminhos são relativos a `frontend-mobile/`. Em aparelho moderno, o APK
desejado entre os divididos é o **`arm64-v8a`**.

---

## Instalando no aparelho

### Por cabo, com o `adb`

```bash
adb devices                                     # confirme que o aparelho aparece
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

A flag **`-r`** reinstala preservando os dados do aplicativo. Use sempre `-r`:
desinstalar apaga a sessão salva e qualquer dado local.

### Sem cabo

Copie o `.apk` para o aparelho e abra pelo gerenciador de arquivos. O Android
vai pedir autorização para instalar de fonte desconhecida — é esperado para
APK que não vem de loja.

---

## Sobre a assinatura

**O release deste projeto é assinado com a chave de depuração.** O
`android/app/build.gradle.kts` traz:

```kotlin
buildTypes {
    release {
        // TODO: Add your own signing config for the release build.
        signingConfig = signingConfigs.getByName("debug")
    }
}
```

Consequências práticas:

- o APK **instala e funciona** normalmente, inclusive em release;
- ele **não pode ser publicado** na Play Store;
- a chave de depuração é gerada por máquina, então um APK compilado em outro
  computador **não atualiza** o instalado: o Android recusa a troca de
  assinatura. Nesse caso, desinstale antes — e saiba que isso apaga os dados
  locais.

O `applicationId` também segue o padrão do gerador (`com.example.app_teste`),
com o `TODO` do Flutter ainda no lugar. Para uso real, os dois pontos precisam
ser resolvidos: um identificador próprio e um `keystore` de release guardado
fora do repositório.

---

## Publicando o APK na página de apresentação

A página em `web/landingPage.html` tem um botão de download que aponta para
**`vizo.apk`, por caminho relativo** — e esse arquivo não é versionado. O botão
só funciona se o APK for colocado ao lado do HTML:

```bash
cp build/app/outputs/flutter-apk/app-release.apk ../web/vizo.apk
```

(O comando parte de `frontend-mobile/`.) Feito isso, servir a pasta `web/` em
qualquer servidor de arquivos estáticos entrega a página e o APK juntos.

O APK fica fora do git de propósito: é um binário de dezenas de megabytes que
muda a cada compilação, e versioná-lo encheria o histórico do repositório sem
que nenhuma versão antiga voltasse a ser útil.

---

## As permissões que o aplicativo pede

Duas, no `AndroidManifest.xml`:

| Permissão | Por quê |
|---|---|
| `CAMERA` | tirar a fotografia da qual os pontos faciais são extraídos |
| `INTERNET` | enviar a medição ao backend |

Não há permissão de armazenamento, de localização nem de contatos: o
aplicativo não grava a imagem em disco nem lê nada do aparelho além da câmera.

---

## Antes de gerar, confira

1. **O endereço da API.** Se o backend vai rodar em outra máquina na
   apresentação, o IP tem de ser daquela máquina, na rede daquele lugar.
   Endereço de rede local não funciona fora da rede.
2. **O backend no ar.** O aplicativo não tem modo offline — sem servidor, a
   captura falha no envio. Para demonstrar interface sem servidor, existe
   `--dart-define=USE_FAKE_API=true`.
3. **Os modelos configurados.** Se `VIZO_ROSTO_MODELO_PATH` e
   `VIZO_ARMACAO_MODELO_PATH` estiverem vazios, o aplicativo grava a medição e
   mostra o detalhe, mas sem recomendação. Ver
   [`artefatos-e-recomendador.md`](artefatos-e-recomendador.md).
4. **`flutter test` passando.** Rápido, e pega quebra de interface antes de
   você descobrir no aparelho.

---

## Problemas comuns

| Sintoma | Causa |
|---|---|
| o aplicativo abre e a lista não carrega | `API_BASE_URL` errado, ou backend fora do ar; `localhost` nunca funciona do aparelho |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | APK de outra máquina, com outra chave de depuração; desinstale antes |
| `adb devices` não mostra o aparelho | depuração USB desligada, ou o aparelho não autorizou o computador |
| build falha reclamando de SDK | `flutter doctor` lista o que falta |
| o APK ficou com 60 MB ou mais | esperado no APK único; use `--split-per-abi` |
