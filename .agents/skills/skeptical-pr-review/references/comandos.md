# Comandos de apoio

Trechos usados na revisão. Troque `origin/main` pela base final do PR e `<branch>` pelo nome da branch dele.

## Trazer o PR e comparar com a base de verdade

```bash
# Busca a branch do PR (também serve quando a ferramenta não lista a branch)
git fetch origin main <branch>
git fetch origin pull/<N>/head:pr<N>

# O topo do PR e o que ele tem a mais que a base
git rev-parse --short origin/<branch> origin/main
git log --oneline origin/main..origin/<branch>

# A base está contida na branch? (se não, o autor ainda não integrou a base)
git merge-base --is-ancestor origin/main origin/<branch> && echo BASE_INTEGRADA

# Conflito contra a main REAL, sem alterar nada
git merge-tree --write-tree --name-only origin/main origin/<branch>

# Diff do que é do PR (três pontos). "multiple merge bases" indica PR empilhado com histórico antigo
git diff --stat origin/main...origin/<branch>
```

Para ver o conflito de perto, integre numa branch descartável e desfaça:

```bash
git checkout -B revisao-pr origin/<branch>
git merge --no-commit --no-ff origin/main
git diff --name-only --diff-filter=U      # arquivos em conflito
git merge --abort
git checkout <sua-branch> && git branch -D revisao-pr
```

## Baseline de lint na base

```bash
git worktree add /tmp/base origin/main
ln -s "$PWD/node_modules" /tmp/base/<pasta-do-app>/node_modules
(cd /tmp/base/<pasta-do-app> && npx eslint . --max-warnings 100000 | tail -3)
rm /tmp/base/<pasta-do-app>/node_modules && git worktree remove --force /tmp/base
```

## Mutação: quebrar o código de produção de propósito

Guarde uma cópia, adicione um interruptor controlado por variável de ambiente e varie o alvo:

```bash
cp <arquivo> /tmp/original
# exemplo: a função de cópia passa a ignorar colunas listadas em MUT="tabela.coluna,..."
sed -i "s|filter((name) => name !== 'id' \&\& columns.has(name))|filter((name) => name !== 'id' \&\& columns.has(name) \&\& !(process.env.MUT ?? '').split(',').includes(table + '.' + name))|" <arquivo>
for alvo in tabela1.colunaA tabela2.colunaB; do
  MUT=$alvo <comando-dos-testes> | grep -E "Tests  "
done
cp /tmp/original <arquivo> && git status --short   # tem que voltar limpo
```

Leia o resultado assim: o teste novo precisa falhar para cada alvo que ele diz proteger. Se um alvo passa, ou o teste não
cobre aquilo, ou a coluna nem existe (confira no esquema).

## Regressão: rodar o teste novo contra o código antigo

```bash
cp <arquivo> /tmp/novo
git show <sha-anterior-a-correcao>:<caminho/do/arquivo> > <arquivo>
<comando-dos-testes> <arquivo-de-teste> | grep -E "FAIL|passed|failed|Tests"
cp /tmp/novo <arquivo> && git status --short
```

`git stash push <arquivo>` só funciona com alteração não commitada; com o código já commitado ele não faz nada.

## Sonda descartável

Crie um teste temporário só para reproduzir a suspeita, rode, imprima um marcador (`console.log('PROBE', ...)`) e apague:

```bash
npx vitest run <pasta>/zz_probe.test.ts | grep PROBE ; rm <pasta>/zz_probe.test.ts ; git status --short
```

## CI pelo SHA exato

Com as ferramentas do GitHub: leia os checks do PR e, para cada job, confirme o `head_sha` do run antes de citar. Para ver
o teste de fato, peça as últimas ~75 linhas do log do job e procure `passed`, avisos esperados e tempos.

## Depois que o autor responde

```bash
git fetch origin <branch>
git log --format='%h %an %s' <sha-revisado>..origin/<branch>
git diff <sha-revisado>..origin/<branch> --stat
```
