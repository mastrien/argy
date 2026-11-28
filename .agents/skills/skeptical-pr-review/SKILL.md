---
name: skeptical-pr-review
description: >-
  Revisa pull requests de forma cética: trata título e descrição como alegações a verificar, roda os gates do projeto,
  prova com mutação que os testes novos falham sem a correção, confere o CI pelo SHA exato, desconfia de "mergeable:
  clean" em PRs empilhados e só então escreve a review. Também reverifica um PR depois que o autor responde e prepara o
  merge. Use quando o usuário pedir para revisar, avaliar, auditar ou "dar uma olhada" em um PR, conferir se um PR foi
  atualizado conforme os comentários, ou mergear um PR, mesmo que ele diga só "revise o PR 20".
---

# Revisão cética de pull request

Uma review vale o que foi verificado. Título, descrição e a resposta do autor dizem o que ele acha que fez; o código, o
diff e os logs do CI dizem o que aconteceu. Esta skill descreve como separar um do outro e como relatar a diferença.
Os detalhes de comandos, o modelo de texto e as armadilhas de ferramenta estão em `references/`.

## 1. Autorização antes de agir

- **Ler é livre.** Abrir o PR, buscar a branch, rodar testes e testes descartáveis não mudam nada fora da sessão.
- **Postar, empurrar, tirar do rascunho, trocar a base e mergear são ações externas.** Só com pedido explícito, e a
  autorização de um PR não vale para o próximo ("mergeia o 18" não cobre o 19). Na dúvida, pergunte uma vez.
- Não empurre para a branch de outra pessoa sem permissão, não reescreva histórico dela (sem rebase, amend ou force).
  Para integrar a base, use merge.
- Leia as regras do repositório (`AGENTS.md`, `CLAUDE.md`, skills de testes) antes de opinar sobre estilo ou testes.

## 2. Mapear o PR sem tocar em nada

Leia, nesta ordem: estado (rascunho?), **base**, SHA do topo, commits, arquivos, checks **por SHA**, threads, comentários
e issues relacionadas. Três coisas que enganam:

- **`mergeable_state: clean` é relativo à base.** Se a base é a branch de outro PR já mergeado, ele está limpo contra uma
  branch velha e pode conflitar com a `main`. Teste contra a base de verdade (`git merge-tree`, ver `references/`).
- **O diff de um PR empilhado carrega commits alheios.** Use diff de três pontos contra a base final e desconfie de
  "multiple merge bases".
- **"Verde" pode ser de outro commit.** Confirme que o run é do SHA atual antes de citar o CI.

## 3. Cada afirmação vira uma checagem

Faça uma lista das afirmações da descrição e marque cada uma: verificado, só lido, falso ou não verificado.

| Afirmação | Como verificar |
|---|---|
| "N testes, cobertura X%" | Rodar a suíte e comparar os números |
| "Passou no CI" | Achar o job do SHA atual e ler o log até a linha do teste, não só o ícone |
| "Falha sem a correção" | Reproduzir (seção 4) |
| Nome de comando, coluna, flag ou canal citado | `grep` no código e no esquema; não confiar no nome que o autor usou |
| "Movi X sem mudar" | Diff das asserções antes e depois da mudança de lugar |
| "Recusa rodar fora do CI" | Rodar fora do CI e ver a recusa |
| "Sem relação com Y" | Procurar a evidência; sem ela, escrever "não confirmado" |

Se uma checagem não puder ser feita aqui (outro sistema operacional, segredo, instalador), diga isso na review em vez
de deixar a linha em branco.

## 4. Provar que os testes testam

Um teste que nunca fica vermelho não protege nada. Para cada teste novo ou alterado:

1. **Mutação.** Quebre o código de produção de propósito (pular uma coluna, comentar uma linha) e veja o teste falhar.
   Varie os pontos: uma mutação só dá falsa segurança. Restaure e confirme com `git status`.
2. **Regressão.** Volte só o código-fonte ao estado anterior e rode o teste: ele precisa falhar. Se o código já está
   commitado, `git stash` não faz nada ("No stash entries"); use `git show <sha-antigo>:<caminho>` para restaurar a
   versão antiga e devolva a nova depois. Confirme que **falhou pelo motivo certo**: um cenário que quebra antes do ponto
   testado passa sem a correção por acaso.
3. **Suspeita vira sonda.** Se desconfiou de um defeito, reproduza com um teste descartável e apague-o depois. Uma
   suspeita não reproduzida entra na review como suspeita, com essa palavra.
4. **Configuração que parece ter efeito.** Um timeout ou flag novo vale pouco até você mostrar que muda o resultado
   (por exemplo, trocar por 1 ms e ver tudo estourar).

## 5. Rodar os gates do projeto

Instale as dependências, rode tipagem, lint e a suíte completa com cobertura, e compare com a descrição. Compare o lint
com a base (worktree da `main`, reaproveitando `node_modules` por link): "309 avisos" só é bom se a base também tem 309,
e um teto igual ao total não deixa folga. Comandos longos vão para segundo plano; espere a notificação, sem `sleep`.

## 6. O que muda entre o seu ambiente e o CI

- Um teste que passa no Linux pode quebrar no Windows: tamanho de pasta (0 no Windows), `rename` sobre pasta, arquivos
  abertos que travam, caminhos, partida a frio lenta que estoura 5 s.
- Para injetar falha, prefira algo portável (pasta no lugar do arquivo de destino, relógio fixo) a depender do
  comportamento do sistema.
- Quando só o CI exercita o código (fluxo de instalador, workflow que roda só em PR), a evidência é o log. Leia-o: o
  teste rodou o código novo? O aviso esperado apareceu? Se o caminho nunca rodou no CI, escreva isso.

## 7. PRs empilhados e conflitos

- Antes do merge, a base deve ser a `main`. Mergear com a base velha joga o conteúdo na branch errada.
- Resolver conflito "ficando com o lado do PR" pode apagar correções posteriores **sem nenhum teste falhar**, porque
  os módulos corrigidos continuam existindo, só sem uso. Depois de resolver, procure com `grep` onde as funções
  corrigidas ainda são chamadas.

## 8. Escrever a review

Siga `references/modelo-de-review.md`. Em resumo: veredito e motivo, o que foi verificado (com o SHA), o que não foi,
pedidos numerados com cenário concreto e sugestão, itens menores separados dos bloqueantes. Regras:

- Específica e reproduzível: arquivo, comando, entrada e saída. Sem elogio vazio.
- Cada número tem fonte ("309 avisos, o mesmo da `main`").
- **Valide o que afirma antes de postar.** Nome de coluna, flag ou arquivo citado de memória já saiu errado; confirme no
  esquema ou no código. Se errar depois de postar, corrija em público e diga o que estava errado.
- Use o evento de comentário. Pedir mudanças no PR do próprio usuário é recusado pelo GitHub.
- Siga o rodapé ou a atribuição que o ambiente exigir. Escreva no idioma do projeto.

## 9. Depois que o autor responde

A resposta do autor também é uma alegação. Confira cada ponto no código, não na resposta:

1. Liste os commits depois do SHA que você revisou (`git log <sha>..origin/<branch>`).
2. Para cada pedido, marque resolvido, parcial ou não, com a evidência (arquivo, teste, log).
3. Rode os gates de novo, repita a mutação nos testes novos e leia o CI do **novo** SHA.
4. Procure o que o autor mudou além do pedido: é onde costumam nascer defeitos novos.

## 10. Mergear (só com autorização)

Confira de novo, no momento do merge: o topo ainda é o SHA verificado, os checks do SHA estão verdes, o PR está limpo
contra a **base certa**, não há threads abertas e não é rascunho (tirar do rascunho só quando o usuário mandou mergear).
Use o método que o histórico do repositório usa e trave com `expectedHeadSha`. Cancele a assinatura do PR e relate o que
ficou pendente.

## 11. Achados fora do escopo

Antes de criar issue, procure duplicatas (busca e listagem). Se já existe, comente com o ponto novo em vez de abrir outra.
Separe o que foi verificado do que foi inferido, e ligue as issues entre si.
