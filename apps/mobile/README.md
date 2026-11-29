# Argy Mobile

App Android (Flutter) do Argy, independente do Desktop em runtime. Roadmap: issue #15.

## Camadas (`lib/`)

| Pasta | Conteúdo |
|---|---|
| `domain/` | Regras puras, sem Flutter nem I/O |
| `services/` | Portas (contratos) de persistência, download e player |
| `adapters/` | Implementações das portas (SQLite, platform channels, HTTP) |
| `components/` | Widgets |

As pastas são criadas quando recebem o primeiro arquivo.

## Design system

A fonte visual é o Desktop. Os tokens em `lib/domain/appearance/` espelham
`apps/desktop/src/styles/smoothuiTheme.css`, e
`test/project/smoothui_theme_parity_test.dart` falha se divergirem. Os
componentes ficam em `lib/components/smoothui/`.

Tema e cor de destaque são gravados com `shared_preferences`.

## Verificação

```sh
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos --fatal-warnings
flutter test
```

Para gerar o APK local de debug: `flutter build apk --debug`.
