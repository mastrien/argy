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

## yt-dlp

O YouTube muda com frequência e o yt-dlp embutido no APK envelhece. No máximo
uma vez a cada 24 h, `YtDlpUpdateCoordinator` compara o instalado com o
`SHA2-256SUMS` da release estável oficial, baixa a nova versão num arquivo à
parte, confere o SHA-256 e só troca o arquivo quando nenhum yt-dlp está rodando.
Falha na consulta, no download, na conferência ou na troca mantém a versão
instalada. Não há retorno automático: uma release íntegra, mas incompatível com o
Python ou o QuickJS do APK, seria instalada.

O checksum vem da mesma release que o binário: protege contra download
corrompido ou incompleto, não contra uma release comprometida (a assinatura GPG
não é verificada).

As chamadas usam `--force-ipv4`, com nova tentativa sem ele quando a rede IPv4
é inalcançável.

## Downloads em segundo plano

Enquanto há consulta de link, job na fila ou em execução,
`DownloadBackgroundSession` mantém o `DownloadForegroundService` (tipo
`dataSync`, com aviso e wake lock). Sem música tocando, o `audio_service` destrói
o engine do Flutter quando a tela sai, e a fila roda nele; por isso
`FlutterEngineKeeper` fica ligado ao `AudioService` até a fila esvaziar, mesmo
que o foreground service pare.

Limites: o Android 15 dá ao `dataSync` 6 h por dia; esgotada a cota, ou se o
sistema recusar o serviço, a fila continua sem a proteção, e o Android pode
congelar ou encerrar o processo; voltar ao app tenta o serviço de novo. Uma
consulta que falha com a tela já destruída não deixa registro, porque o aviso de
link só existe em memória. Forçar a parada do app encerra a fila. Economia de bateria do fabricante não é contornada. Sem a
permissão de notificações o serviço funciona, mas o aviso fica oculto.

## Quedas no download do Drive

`GoogleDriveVideoFetcher` repete uma falha de rede e continua com `Range` de onde
parou. O trecho só é anexado se o Drive responder 206 a partir do byte pedido e
com o mesmo tamanho total; se ele mandar o arquivo inteiro, regrava do zero.
Desiste após 5 falhas seguidas sem avanço de 1 MB (ou 30 tentativas). Sessenta
segundos sem dados contam como queda; erro de disco não é repetido. A retomada
vale enquanto o job roda: um download que falhou pela metade é apagado.

## Vídeo temporário

No sucesso o temporário é apagado. Se um job falha ou é cancelado depois de o
vídeo ter sido baixado por inteiro, ele é mantido e o card oferece "Tentar
novamente" (só inspeciona e converte) e "Apagar vídeo". Um download pela metade,
ou um arquivo sem trilha de vídeo, é apagado. `RetainedSourceStore` marca o
download completo com `retained_source.json` na própria pasta do job.

Os temporários ficam no armazenamento interno do app, não no cache, para o
Android não apagá-los, e ficam fora do backup automático. Vídeos mantidos ocupam
espaço até serem apagados.

O id da mídia é gravado no job antes de ela entrar na biblioteca: se o app
morrer nesse intervalo, a abertura seguinte conclui o job em vez de oferecer uma
repetição que a duplicaria. A abertura também apaga sobras que ficaram sem botão.
Se a marca não puder ser gravada logo após o download, o vídeo não é mantido.
Um download do Drive cancelado sem tamanho informado também não: não há como
saber se terminou.

## Edição de informações

`MediaMetadataEditor` regrava título e autor nas tags com `-c copy` numa cópia
escondida na mesma pasta e só então a renomeia por cima do original; depois
atualiza o banco. Capa, áudio, origem e nome do arquivo não mudam. No OPUS a tag
precisa ir também na faixa de áudio. No Android 11+, arquivos criados por uma
instalação anterior do app podem não ser alteráveis. Se o app morrer durante a
gravação, a cópia `.argy-retag-*` pode sobrar na pasta de saída.

## Estatísticas de áudio

`ListeningTimeTracker` observa o `PlaybackController` e soma o tempo de relógio
em que uma faixa tocou (seek não conta, e a velocidade do podcast não infla o
total; intervalos de mais de 5 s entre eventos são descartados). Grava a cada 15 s
acumulados, ao pausar, ao trocar de faixa, ao virar o dia e quando o app sai da
tela, em `listening_daily` (dia, faixa, título, autor, origem e categoria da
época, milissegundos). Não há chave estrangeira: o histórico sobrevive à
exclusão da mídia. A tabela existe só no Mobile; o Desktop ainda não a espelha.
A tela fica em Ajustes e desenha as barras sem biblioteca de gráficos. Morrer
durante a reprodução perde no máximo 15 s.

## Verificação

```sh
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos --fatal-warnings
flutter test
```

Para gerar o APK local de debug: `flutter build apk --debug`.
