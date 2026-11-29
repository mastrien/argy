# Release do Argy Mobile (APK)

Releases do Android são independentes das do Desktop:

| | Desktop | Mobile |
|---|---|---|
| Tag | `v*.*.*` | `mobile-v*.*.*` |
| Manifesto | `latest.json` | `latest-android.json` |
| Workflow | `release-desktop.yml` | `release-mobile.yml` |

O app consulta a release `mobile-v*` mais recente (não `releases/latest`, que
pode ser do Desktop) e lê o `latest-android.json` dela.

## Manifesto

```json
{
  "version": "0.2.0",
  "notes": "Argy Mobile 0.2.0",
  "pub_date": "2026-11-29T00:00:00.000Z",
  "apk_url": "https://github.com/mastrien/argy/releases/download/mobile-v0.2.0/argy-mobile-0.2.0.apk",
  "sha256": "<64 hexadecimais>"
}
```

O app só instala o APK depois de conferir o `sha256`.

## Configurar a assinatura

1. Gerar o keystore (uma vez, guardado fora do repositório):

   ```sh
   keytool -genkey -v -keystore release.keystore -alias argy -keyalg RSA -keysize 2048 -validity 10000
   ```

2. Cadastrar em *Settings > Secrets and variables > Actions*:

   | Secret | Conteúdo |
   |---|---|
   | `ANDROID_KEYSTORE_BASE64` | `base64 -w0 release.keystore` |
   | `ANDROID_KEYSTORE_PASSWORD` | senha do keystore |
   | `ANDROID_KEY_ALIAS` | alias (`argy`) |
   | `ANDROID_KEY_PASSWORD` | senha da chave |

   A mesma chave precisa assinar todas as versões: o Android recusa uma
   atualização assinada por outra chave.

## Por que a release mobile não é a "latest"

O updater do Desktop lê `releases/latest/download/latest.json`
(`apps/desktop/src-tauri/tauri.conf.json`). Se a release mobile virasse a
"latest" do repositório, esse endereço passaria a dar 404 em todo Desktop
instalado. Por isso o workflow publica com `make_latest: false`, e o app mobile
procura o manifesto listando as releases em vez de usar `releases/latest`.

## Publicar

1. Subir a versão no `pubspec.yaml` (`version: 0.2.0+2`). O `+N` é o
   `versionCode` do Android e precisa aumentar a cada release; o gerador do
   manifesto recusa uma versão sem ele.
2. Criar e enviar a tag com **a mesma versão**:

   ```sh
   git tag mobile-v0.2.0 && git push origin mobile-v0.2.0
   ```

O workflow roda format, analyze e testes, compila o APK assinado, gera o
`latest-android.json` (falha se a tag divergir do `pubspec.yaml`) e publica os
dois na release. Sem o secret `ANDROID_KEYSTORE_BASE64`, uma tag falha.

## Verificação das bibliotecas nativas

Depois do build, `tool/verify_apk_native_libraries.py` segue as dependências de
`libffmpeg.so` e `libffprobe.so` em cada ABI do APK (as do `abiFilters` e
qualquer outra presente), procurando só no `usr/lib` dos pacotes que a ponte
coloca no `LD_LIBRARY_PATH`. Uma dependência ausente falha o workflow; sem isso,
o erro só aparece no aparelho (`CANNOT LINK EXECUTABLE`). A análise é estática:
não substitui rodar no aparelho.

A lista de pacotes e as ABIs vêm do código-fonte atual, não do APK; localmente,
verifique um APK compilado a partir do mesmo código:

```sh
python3 tool/verify_apk_native_libraries.py build/app/outputs/flutter-apk/app-debug.apk
```

## Dry-run

*Actions > Release Mobile (Android) > Run workflow* (`workflow_dispatch`)
compila o APK e gera o manifesto sem publicar nada; sem keystore, o APK sai
com a chave de debug. Os arquivos ficam no artefato `argy-mobile-dry-run`.
