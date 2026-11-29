# HANDOFF TEMPORÁRIO: Fase 2.2 (issue #10)

> **Apague este arquivo antes de abrir o PR.** Ele só transfere contexto para o próximo agente.
> Leia antes: `AGENTS.md`, a epic #15, a issue #10 e `.agents/skills/skeptical-pr-review/`.
> Responda ao usuário em português.

## Onde estamos

- **#9 (Fase 2.1)** concluída: PR #16, squash em `4f879ea`, CI Mobile e Desktop verdes na `main`.
- **#10 (Fase 2.2)** na branch `feat/mobile-smoothui-design-system`: implementação pronta e enviada.
  **Ainda não há PR, CI nem revisão.**
- O usuário autorizou seguir com a #10 e depois pediu para parar aqui e continuar em um agente na nuvem.

## Próximos passos

1. Instalar o Flutter **3.44.0** (mesma versão de `.github/workflows/ci-mobile.yml`).
2. Rodar em `apps/mobile`: `flutter pub get --enforce-lockfile`,
   `dart format --output=none --set-exit-if-changed .`,
   `flutter analyze --fatal-infos --fatal-warnings`, `flutter test`.
3. Rodar os gates do Desktop listados no `AGENTS.md`. **Não foram rodados nesta branch**
   (nenhum arquivo de `apps/desktop` mudou, mas o `AGENTS.md` os exige antes de qualquer PR).
4. `git rm HANDOFF_TEMP.md`, commit, push.
5. `gh pr create` com `Closes #10`.
6. Esperar o CI e conferir os checks pelo SHA exato.
7. Subagente **isolado** seguindo `skeptical-pr-review`. Se pedir ajustes: corrigir, rodar tudo
   de novo, push e **um novo** subagente.
8. Só com `Veredito: aprovaria` no SHA exato e CI verde:
   `gh pr merge --squash --delete-branch` e sincronizar a `main`.

## O que a branch entrega

- `lib/domain/appearance/`: conversor `oklch` para sRGB e tokens gerados a partir de
  `apps/desktop/src/styles/smoothuiTheme.css`.
- `lib/components/theme/`: `ArgySmoothPalette` (`ThemeExtension`), `buildArgyTheme`,
  `AppearanceController` (aplica na hora e encadeia as escritas).
- Persistência: porta em `lib/services/`, adapter `shared_preferences` em `lib/adapters/`.
  O `main()` restaura antes do primeiro frame.
- `lib/components/smoothui/`: Button, Alert, Badge, ProgressBar, Scrubber, AnimatedTabs,
  AnimatedStepper. Há também `MediaCoverThumbnail`; ícones de `lucide_icons_flutter`.
- Shell com mini-player e `NavigationBar` fixos; seletor de tema e das 7 cores em Ajustes
  (a versão do app aparece ali). As demais seções mostram estado vazio (#11 a #13).
- Abertura escura no Android (item que sobrou da revisão do PR #16).
- Testes de paridade com o CSS e com `mediaCategorization.ts`; regra de zero emojis em `lib/`.
- `ci-mobile.yml` também dispara quando esses dois arquivos do Desktop mudam.

## Verificação já feita (Windows, Flutter 3.44.0)

- Formatação e analyze sem issues; `flutter test` **66/66**.
- **28/28 mutações detectadas**, com a suíte verde antes e depois. Cobriram: tokens base, de
  destaque e amostras divergentes; conversão sem gama; brilho ou cor ignorados; gravação,
  releitura e erro tipado do adapter; escritas em paralelo; notificação e erro do controller;
  `main` sem restaurar; barra e `Expanded` do shell; limite de escala; chave da seção; botões
  desabilitado, carregando e `onBrand`; progresso; scrubber; aba desabilitada; capa sem
  `errorBuilder` e ícones trocados; emoji; abertura clara.
  O script ficou fora do repositório.
- Conferência visual por capturas renderizadas em teste descartável com fontes reais
  (Downloads, Ajustes escuro/rosa e claro/amarelo, galeria dos componentes): sem problemas de
  layout. A galeria **não** incluiu abas com badge nem a capa com imagem.
- `flutter build apk --debug` concluiu. Foi gerado **antes** do último ajuste, que mudou só o
  limite de escala em `argy_bottom_navigation.dart` e o teste dele. Não inspecionado com `aapt`.
- **O app nunca rodou em dispositivo ou emulador.**

## Decisões para declarar na descrição do PR

- Escala de fonte da navegação limitada a **1,1** (custo de acessibilidade). Medido com Roboto
  Medium a 320 dp: "Downloads" quebra em duas linhas a partir de 1,15, e o `NavigationBar`
  sozinho só limita em 1,3. O teste verifica o limite, não a quebra de linha.
- O scrubber emite o seek ao soltar; o Desktop emite a cada mudança.
- `SmoothButton` cobre um subconjunto das variantes e cores do Desktop (`candy`, `soft`,
  `outline`, `ghost`, `destructive`).
- O rótulo da navegação é "Ajustes"; o título da seção é "Configurações".
- Tema e cor usam `shared_preferences`. A #11 cria `app_settings.accent_color` no SQLite e
  precisa decidir a fonte única da cor (migrar ou manter).
- A abertura é sempre escura, mesmo com o tema claro escolhido.
- A 360 dp a sétima cor passa para a segunda linha (alvos de toque de 48 dp).
- O CI mobile não gera APK.

## Menores em aberto do PR #16 (não tratados aqui)

Foi sugerido ao usuário um PR pequeno à parte; ele ainda não decidiu.

- Um `analysis_options.yaml` aninhado (ex.: em `lib/`) silencia avisos sem os testes notarem;
  o `include` do `flutter_lints`, o bloco `linter:` e `"errors":` entre aspas também escapam.
- A leitura do Gradle não vê `android.defaultConfig.minSdk = 21`, duas instruções na mesma linha
  ou `/*` dentro de string ou comentário; `tools:node="remove"` no manifest passa.
- A regra de `dynamic` reprova comentário no fim de linha ou em bloco, e a isenção é por sufixo
  do nome do arquivo.
- Incluir `flutter build apk --debug` no CI mobile (sugestão ainda sem resposta).

## Armadilhas já encontradas

- Conferir a linha de base verde **antes** de aceitar um resultado de mutação: uma rodada foi
  descartada porque um teste novo falhava sem mutação nenhuma.
- Um PNG de teste escrito à mão tinha CRC inválido; gere fixtures binárias por código.
- O pnpm do projeto é o 10.29.3. Na máquina Windows de origem o global era 11.5.1 e foi usado
  `pnpm_config_pm_on_fail=ignore`; não desative a verificação de assinatura do Corepack.
- Push e PR exigem permissão de escrita em `mastrien/argy`; confira com
  `gh repo view mastrien/argy --json viewerPermission`.
- O build do APK precisa de Android SDK; o `gradlew` não é versionado (o Flutter o gera).

## Depois da #10

#11 (SQLite e configurações), #12 (downloads), #13 (player), #14 (updater e release).
Uma issue por branch e PR, no mesmo fluxo.
