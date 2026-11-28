# Modelo de review

Use o idioma do projeto. Apague as seções que não se aplicam, mas mantenha "Não verifiquei".

```markdown
## Revisão do #N: o que verifiquei e o que encontrei

**Veredito: <aprovaria / não aprovaria ainda>, <motivo em uma frase>.**

**Verificado no commit `<sha>`:**
- <comando> passa / falha com <saída>; <lint: N avisos, o mesmo da base>.
- <suíte: X arquivos, Y testes, cobertura Z%; a descrição diz X', Y'>.
- CI: <job> verde no SHA; no log: `<linha do teste>`.
- <mutação: ao pular a coluna A, o teste novo falhou (2 de 23)>.
- <afirmação da descrição conferida e como>.

**Não verifiquei:** <o que não deu para rodar e por quê (outro sistema, segredo, instalador)>.

### Pedidos de correção

**1. <título curto>.**
- O que acontece, onde (`arquivo`, função) e o cenário concreto que mostra.
- Como reproduzi, ou "leitura do código, não reproduzi".
- Sugestão.

### Divergências entre a descrição e o código
**2. <texto da descrição> x <o que o código faz>.**

### Menores
**3. ...**

### Observações (não bloqueiam)
- ...
```

## Regras de redação

- Um pedido por número, na ordem de gravidade. Bloqueante e opcional não se misturam.
- Escreva "reproduzi" só quando rodou. Suspeita não reproduzida é "suspeita" ou "leitura do código".
- Cite a fonte de cada número e o SHA de cada afirmação sobre CI.
- Sem elogio vazio. O que está bom entra em "Verificado", com a evidência.
- Se você errou em uma review anterior, corrija em um comentário curto: o que dizia, o que era verdade, como descobriu.

## Resposta do autor: tabela de conferência

| # | Pedido | Situação | O que verifiquei |
|---|---|---|---|
| 1 | ... | Resolvido / Parcial / Não | arquivo, teste, log |

Diga também o que o autor mudou além do pedido e o que continua aberto.
