# Sincronização entre PC e celular

Tarefa #288. Os dois aparelhos conversam pela rede local, sem serviço externo.

## 1. Decisões

- Biblioteca, playlists e estatísticas sincronizam nos dois sentidos.
- A biblioteca fica igual nos dois: uma faixa sem o arquivo de áudio num aparelho
  aparece nele como **entrada sem áudio**. Ao tentar tocá-la, o app avisa e oferece
  **Baixar do par**.
- Uma tela nas configurações lista o que existe num aparelho e falta no outro e
  permite baixar.
- Pareamento por QR e token. O PC é o servidor; o celular é o cliente.

## 2. Pareamento e segurança

- O servidor vem **desligado** e só roda com o app aberto, depois de ligado nas
  configurações. Porta padrão `7420`.
- O QR leva `{"argy":1,"name":…,"urls":[…],"token":…}`. O token é aleatório (dois
  UUID v4) e pode ser trocado, o que desfaz o pareamento.
- Toda requisição leva `Authorization: Bearer <token>`.
- HTTP sem TLS: aceitável na rede de casa. Quem estiver na mesma rede pode observar
  o tráfego, e a tela diz isso.
- Nada do que chega é confiável: textos, números e identificadores seguem os limites
  do pacote `.zip`; o app decide onde gravar; caminhos saem só do banco.

## 3. Identidade de uma faixa

O `id` é o mesmo nos dois aparelhos. Quando dois registros com `id` diferente são a
mesma música, o celular adota o `id` do PC. São a mesma música, nesta ordem:

1. mesmo hash do áudio;
2. mesma origem (provedor e URL) e duração com até 2 s de diferença.

Só vale par único dos dois lados; na dúvida, ficam separados.

## 4. Mesclagem

O celular guarda o **estado base**: o que os dois tinham ao fim da última
sincronização. A cada vez ele lê o estado do PC, compara base, celular e PC, campo a
campo, aplica o resultado em si e envia ao PC o que mudar lá.

- Só um lado mudou o campo: vale a mudança.
- Os dois mudaram: vale o PC. A posição do podcast é a exceção: vale a do aparelho
  que ouviu por último.
- Sem estado base (primeira vez) também vale o PC, mas uma categoria escolhida à
  mão vale sobre a automática e um corte ajustado, sobre nenhum corte.
- Playlists: excluir ou remover faixa propaga. Se os dois mudaram a lista, fica a
  ordem do PC, seguida das adições do celular.
- Apagar uma faixa a tira das playlists daquele aparelho; isso não conta como
  tirar da playlist, e ela volta ao lugar. (Tirar da playlist e apagar no mesmo
  aparelho, antes de sincronizar, também a traz de volta.)
- Uma faixa apagada e baixada de novo num aparelho volta com os ajustes e as
  playlists que o outro guardou; o que se ouviu ou ajustou depois de baixar
  também vale. A exceção são título e autor, que ficam os do outro aparelho: os
  do registro novo não se distinguem dos que vieram da origem.
- Excluir uma **faixa** não propaga: apaga só naquele aparelho, e ela volta como
  entrada sem áudio. Assim, liberar espaço no celular nunca apaga nada no PC.
- Quando o PC obtém a música de uma entrada sem áudio (baixando ou importando
  um `.zip`), o arquivo vai para a própria entrada: `id`, playlists e ajustes
  ficam. Só vale com um par único, por hash ou por origem e duração.
- Uma entrada sem áudio cujo par foi excluído também sai: não há arquivo em lugar
  nenhum. A sincronização nunca apaga um arquivo de áudio.
- Estatísticas: cada aparelho é dono das próprias contagens; o outro as guarda à
  parte e as telas somam as duas. Não há conflito. A cada sincronização cada um
  manda o histórico inteiro (até 20 000 registros, os dias mais recentes) e o
  outro troca o que guardava dele, então apagar o histórico num aparelho também o
  tira do outro. Apagar limpa as duas partes; a do par volta na próxima vez.
  Uma falha só nesta troca não desfaz o resto da sincronização.

## 5. Protocolo

| Rota | Uso |
|---|---|
| `GET /sync/info` | identifica o servidor |
| `GET /sync/snapshot` | faixas e playlists do PC |
| `POST /sync/apply` | mudanças que o PC deve aplicar |
| `POST /sync/listening` | entrega as escutas do celular e devolve as do PC |
| `GET /sync/media/{id}/audio` e `/cover` | o celular baixa do PC |
| `POST /sync/requests` | o celular diz o que falta nele e lê o que o PC pediu |
| `PUT /sync/media/{id}/audio` e `/cover` | o celular envia ao PC |

**Baixar do par no celular**: tocar numa faixa que só existe no computador avisa e
oferece baixar, e Ajustes tem a tela *Músicas em um só aparelho*, com o que falta
de cada lado. O áudio vai para um arquivo escondido e só entra na entrada quando
chega inteiro; a capa é opcional. Os caminhos vêm do banco do PC, nunca do
pedido. Enquanto a transferência está em curso, o serviço em primeiro plano
mantém o app ativo mesmo fora da tela. Cada um aparece em
Downloads, com o progresso, e fica no histórico com o resultado.

Os `id` que chegam pela rede viram nomes de arquivo: só letras, números e
`-_.`, sem começar por ponto, nos dois aparelhos.

Como só o PC escuta conexões, **Baixar do par no PC** registra um pedido, consultado
quando o app do celular está aberto e na mesma rede. A cada 30 s na tela, o
celular manda em `POST /sync/requests` as faixas que não tem e recebe as que o PC
pediu; enquanto envia a capa e o áudio por `PUT`, o serviço em primeiro plano
mantém o envio vivo mesmo fora da tela. O PC só aceita o que pediu e ainda é uma
entrada sem áudio, grava num arquivo escondido e só preenche a entrada quando
chega inteiro. Cada pedido aparece em Downloads e em Configurações, com o
progresso, e fica no histórico com o resultado.

## 6. Etapas

1. Desktop: núcleo do servidor (token, `info`, `snapshot`, `apply`).
2. Desktop: tela de pareamento com QR.
3. Mobile: ler o QR e conectar.
4. Mobile: mesclagem e entradas sem áudio.
5. Estatísticas combinadas.
6. Baixar do par no celular (aviso ao tocar e tela nas configurações).
7. Baixar do par no PC (pedidos e envio pelo celular).
