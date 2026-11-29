# AGENTS.md — Guia Operacional do Argy

## Visão Geral & Stack
- **Argy** é um monorepo com duas aplicações independentes de biblioteca local:
  - `apps/desktop`: Tauri v2 + React + TypeScript + Tailwind CSS + **SmoothUI** (`smoothui.dev`) + **Storybook JS** + SQLite + sidecars (`yt-dlp`, `ffmpeg`, `ffprobe`).
  - `apps/mobile`: Flutter (Android APK) + `youtubedl-android` + SQLite (Fase 2, após validação do Desktop).
- **Gerenciador de pacotes JS/TS**: usar **`pnpm` exclusivamente**. Nunca usar `npm` ou `yarn`.

## Clean Code para Agentes de IA
- **Granularidade de arquivos**: manter arquivos curtos (alvo `<= 250` linhas; limite máximo rígido de `400` linhas) para leitura integral em uma única chamada de ferramenta, sem truncamento.
- **Funções enxutas e puras**: responsabilidade única por função (alvo `<= 40` linhas) e retorno antecipado (*early return*).
- **Tipagem estrita e erros explícitos**:
  - Dart com `strict-casts`, `strict-inference` e `strict-raw-types` — proibido `dynamic` e `// ignore:`; erros de domínio tipados (`ArgyError`).
  - TypeScript com `strict: true` — proibido usar `any` ou suprimir erros com `@ts-ignore`.
  - Rust com erros tipados (`Result<T, ArgyError>`) — proibido `.unwrap()` e `.expect()` em código de produção (permitido apenas em testes).
- **Nomes *Greppáveis***: proibido usar nomes genéricos (`utils.ts`, `helpers.ts`, `data`, `handle`, `index.ts` com re-exports opacos). Preferir identificadores de domínio específicos fáceis de localizar via `grep` (ex.: `classifyMediaCategoryByDuration`, `GoogleDrivePublicVideoProbe`, `TempVideoCleanupRecord`).
- **Zero comentários óbvios**: proibido explicar o que o código já diz. Comentar apenas *porquês* não-óbvios, invariantes e peculiaridades de integrações externas (ex.: confirmação de vírus do Google Drive para arquivos >100 MB).
- **Arquitetura previsível**: separar regras puras (`domain/`), integrações/IPC/persistência (`services/`, `adapters/`) e componentes visuais (`components/`).

## Testes Headless & Verificação Obrigatória
- Toda regra de domínio, parser de URL, classificador, fila de download e comando Rust deve ter testes automatizados *headless* (`vitest run` no TypeScript; `cargo test` no Rust).
- Antes de abrir ou atualizar qualquer PR, todos os checks abaixo devem passar sem erros ou warnings:
  - `pnpm lint`
  - `pnpm typecheck`
  - `pnpm test`
  - `pnpm build:storybook`
  - `cargo fmt --check && cargo clippy -- -D warnings && cargo test` (em `apps/desktop/src-tauri`)
- Em PRs que tocam `apps/mobile`, também são obrigatórios (em `apps/mobile`, com o Flutter na versão fixada em `.github/workflows/ci-mobile.yml`):
  - `dart format --output=none --set-exit-if-changed .`
  - `flutter analyze --fatal-infos --fatal-warnings`
  - `flutter test`
  - `python3 -m unittest discover -s tool -p '*_test.py'`

## Storybook JS & Design System
- Todo componente visual em `apps/desktop` deve possuir `.stories.tsx` cobrindo todos os estados relevantes (vazio, carregando, progresso, erro, concluído) e ambos os temas (**Dark** e **Light**).
- O Storybook JS é a fonte da verdade visual do Desktop e servirá de referência para replicar o Design System no app Flutter na Fase 2.

## Fluxo Git, Pull Requests & Revisão Cética
- **Nunca fazer push direto na `main`** após o commit inicial de bootstrap.
- Toda funcionalidade ou correção nasce em uma branch dedicada (`feat/...`, `fix/...`, `chore/...`) e entra exclusivamente via Pull Request (`gh pr create`).
- **Regra absoluta de revisão**: o agente autor nunca faz merge do próprio PR sem verificação independente:
  1. Garantir que lint, typecheck, testes headless e builds estejam verdes e abrir/atualizar o PR.
  2. Iniciar um subagente isolado instruído a seguir `.agents/skills/skeptical-pr-review/SKILL.md` (proveniente de `joaopedrov0/my-skills`) para revisar o PR com rigor cético.
  3. Se o subagente apontar qualquer ajuste necessário, corrigir na branch, reexecutar toda a suíte de validação, enviar push para o PR e iniciar **um novo subagente** com `skeptical-pr-review`.
  4. Somente após aprovação explícita do subagente revisor, realizar o merge (`gh pr merge --squash --delete-branch`) e sincronizar a `main` local.

## Regras de Domínio do Argy
- **Fontes suportadas**:
  - **YouTube**: vídeos individuais e playlists completas.
  - **Google Drive**: links públicos ("qualquer pessoa com o link"). Validar obrigatoriamente se o link aponta para um vídeo antes/no início da operação; caso não seja vídeo, cancelar imediatamente e exibir o motivo ao usuário.
- **Conversão, qualidade & metadados**:
  - Formatos configuráveis: **MP3, M4A, OPUS e FLAC**, com bitrates ajustáveis.
  - Embutir tags e capa (thumbnail do YouTube ou frame extraído do vídeo do Drive) no arquivo de áudio final salvo em pasta configurável pelo usuário, além de indexar no SQLite local.
- **Transparência total de downloads e temporários**:
  - Todos os downloads devem ficar visíveis em tempo real e no histórico da aplicação, incluindo vídeos temporários baixados para extração de áudio, o progresso da conversão e a confirmação da exclusão do arquivo temporário.
- **Categorização**:
  - Categorias: `music` (Música) e `podcast` (Podcast).
  - Regra automática inicial: duração `> 20 minutos` (`> 1200` segundos) classifica como `podcast`; caso contrário, `music`. Sempre editável manualmente pelo usuário depois.
- **Player completo**:
  - **Música**: playlists, fila de reprodução e modo aleatório (*shuffle*).
  - **Podcast**: retomar exatamente de onde parou, controle de velocidade (`1x` a `2x`) e atalhos para pular `15s`/`30s`.
- **Atualizações**:
  - Distribuição automatizada via GitHub Actions / GitHub Releases.
  - Quando houver nova versão disponível, notificar o usuário na interface com um botão ao lado para atualizar imediatamente.
