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

## Verificação

```sh
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos --fatal-warnings
flutter test
```

Para gerar o APK local de debug: `flutter build apk --debug`.
