# Armadilhas de ferramenta

Coisas que já custaram tempo ou deram um resultado enganoso numa revisão.

## Esperas e processos

- **Não faça laço de espera com `pgrep -f "<comando>"`.** O `pgrep -f` casa com a própria linha de comando do laço e
  nunca termina. Espere por uma condição do arquivo (`[ -d node_modules/.bin ]`) ou pela notificação de término.
- **Não use `sleep` para esperar CI.** Assine o PR e encerre o turno; os eventos de check chegam sozinhos. Um check
  concluído pode não ser o último: releia o conjunto de checks antes de agir.
- Comandos longos (suíte com cobertura, instalação) vão para segundo plano com timeout alto.

## Leitura de resultados

- **O ícone verde não prova que o código novo rodou.** Leia o log até a linha do teste (`1 passed`) e os avisos
  esperados. Um workflow filtrado por caminho pode nem ter rodado.
- **Logs são longos no começo e úteis no fim.** Peça as últimas 60 a 120 linhas; se o início importa, aumente.
- **Saídas enormes** (lista de arquivos de um PR grande) são gravadas em arquivo pela ferramenta: leia por trechos ou
  procure com `grep` em vez de tentar abrir tudo.
- Comparar números "do mesmo tamanho" só vale com a mesma fonte: lint da base e do PR, contagem de testes de antes e de
  depois da integração com a base.

## Git

- `git stash` sem alterações não commitadas não faz nada e não dá erro; a "regressão" que você achou que rodou foi
  rodada contra o código novo. Restaure a versão antiga com `git show <sha>:<caminho>`.
- Depois de qualquer mutação ou troca temporária, rode `git status --short` e exija saída vazia.
- `git rev-parse --short a b` com uma referência que não existe imprime erro e segue; confira cada SHA que usar.
- O diretório de trabalho do shell pode ser reiniciado entre comandos; use caminhos absolutos ou `cd` no mesmo comando.
- Push que não é fast-forward é recusado. Em vez de forçar, integre a base na sua branch (merge) e empurre de novo.

## GitHub

- Um PR do próprio usuário não aceita "pedir mudanças"; use o evento de comentário.
- Rascunho não pode ser mergeado; tirar do rascunho muda o estado do PR e só entra com autorização.
- Trocar a base de um PR empilhado não dispara os workflows de novo; se a branch já contém a base e o SHA não mudou, o
  resultado do merge é o mesmo conteúdo que o CI validou.
- Antes de afirmar "não existe issue sobre isso", busque por termos próximos e liste as abertas: o autor pode ter aberto
  uma enquanto você revisava.
- Não colar na review números ou nomes de memória: nome de coluna, flag, canal e arquivo saíram errados quando não foram
  conferidos.
