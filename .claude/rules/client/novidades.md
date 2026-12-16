# Aba "Novidades" — registro de versão para quem usa

Toda melhoria que o usuário **percebe** vira entrada em
`client/src/modules/news/types/newsContent.ts`, no mesmo commit da melhoria.
Entrega sem a entrada é entrega incompleta, pela mesma razão da aba "Como usar"
(`.claude/rules/client/guide.md`): o usuário não tem outro lugar onde descobrir
que algo mudou.

A diferença entre as duas abas é o tempo verbal. O guia descreve **como a tela
funciona hoje** e é reescrito quando ela muda. Novidades registra **o que mudou
naquela versão** e nunca é reescrito — é histórico. Uma mesma entrega costuma
tocar as duas: atualiza o passo no guia, acrescenta a entrada aqui.

O conteúdo é estático e versionado junto com o código. Não existe CRUD, não
existe endpoint que liste novidades: o servidor guarda só até quando cada pessoa
leu (`server/src/db/schema/news.ts`).

## O que exige entrada

Entra o que o usuário consegue notar sem ninguém contar:

- Aba, tela ou fluxo novo.
- Campo, botão ou ação nova em tela existente.
- Mudança de comportamento visível (passou a avisar, passou a lembrar a opção,
  deixou de pedir confirmação).
- Correção de defeito **que o usuário tinha percebido**.

Não entra, e a ausência é a regra:

- Refactor, renomeação de arquivo, mudança de camada.
- Dependência atualizada, ajuste de build, índice no banco.
- Correção de defeito que ninguém chegou a ver.
- Ajuste visual sem mudança de uso (espaçamento, cor, alinhamento).

Consequência direta: **a numeração das versões pula**, e isso é correto. A
`1.0.1` deste repositório não tem entrada porque trouxe só o bump automático —
melhoria de quem desenvolve. Anunciar mudança invisível ensina o leitor a
ignorar a aba, e aí a próxima novidade de verdade também passa batido.

## Como escrever a entrada

```typescript
{
  version: '1.0.2',          // o mesmo de client/package.json
  date: '2026-12-15',        // YYYY-MM-DD, a data da entrega
  summary: 'Uma linha sobre o conjunto da versão.',
  items: [
    {
      kind: 'novidade',      // novidade | melhoria | correcao
      title: 'Frase curta no lugar do nome da feature',
      description: 'O que mudou, o que o usuário faz com isso, e onde fica.',
      demo: NomeDoDemo,      // opcional
    },
  ],
}
```

A entrada nova vai **no topo** do array: a tela lê na ordem do array, e quem
abre a aba quer ver primeiro o que acabou de mudar.

Versão já publicada não se reescreve. Errou o texto, corrija; mudou a feature
depois, isso é entrada nova numa versão nova — a antiga continua descrevendo o
que aquela versão fez.

## Regras do texto

Mesma régua do guia, e ela é mais apertada aqui porque este texto é anúncio, não
manual:

- **pt-BR**, tratando o leitor por "você".
- **Zero termo técnico.** Nada de componente, rota, endpoint, tabela, coluna,
  cache, query, deploy, migration, token. Se a frase não faz sentido para quem
  nunca abriu um editor de código, reescreva.
- `title` é o benefício, não o nome interno: "Veja a resposta do atendimento",
  não "TicketResolutionDialog" nem "devolutiva no endpoint de tickets".
- `description` em 1 a 3 frases, respondendo o que mudou, para que serve e onde
  fica na tela.
- Diga **onde**, com o nome que aparece na interface: `Clique em "Ver resposta",
  na linha do chamado`. Nunca o caminho do arquivo nem o da URL.
- `summary` é uma linha sobre a versão inteira, para quem bate o olho.

```
// RUIM — nome interno, termo técnico, não diz o que mudou para o leitor
title: 'Adicionado TicketResolutionDialog'
description: 'O endpoint /tickets agora retorna o campo resolution, exibido
              em um Dialog ao clicar no botão.'

// BOM — benefício, linguagem de quem usa, diz onde fica
title: 'Veja a resposta do atendimento'
description: 'Quando um chamado seu for resolvido, o botão "Ver resposta"
              aparece na linha dele, em Suporte. Clique para ler o que o
              atendimento escreveu.'
```

## O exemplo visual (`demo`)

É um **mock fiel montado com os componentes reais**, em
`modules/news/components/demos/`, um arquivo por mock. Não é captura de tela:
imagem envelhece em silêncio quando a tela muda, e refazer o print é trabalho
manual que a escrita automática não alcança. O mock, feito de `Button`, `Badge`
e companhia, acompanha o ajuste visual sozinho.

- Um componente por arquivo, como qualquer outro (`.claude/rules/client/components.md`).
- Sem estado, sem hook, sem dado vindo de fora: o mock renderiza valores fixos.
- Quem o torna inerte é o `NewsDemoFrame` — **não** repita `inert` no mock.
- Copie a estrutura do componente real quando ele depender de contexto que não
  existe dentro de um card (é o caso do `NavLinkItem`, que precisa do router e
  do provider da sidebar). Reusar o componente de verdade é melhor; quando não
  dá, copiar as classes é o caminho, e o cabeçalho do mock diz por quê.
- `demo` é opcional. Mudança sem nada para mostrar fica só com o texto — um
  mock genérico ocupando espaço é pior que nenhum.

## Verificação

O hook `Stop` (`scripts/bump.mjs`) avisa quando a versão subiu e nenhuma entrada
cobre a versão nova:

```
versão 1.0.2 → 1.0.3
⚠ sem entrada em Novidades para 1.0.3 — se a mudança é visível ao usuário,
  acrescente em client/src/modules/news/types/newsContent.ts
```

Avisa, não bloqueia: nem todo bump gera valor para quem usa, e essa é a única
parte do processo que um script não sabe julgar. O aviso existe para que a
decisão de **não** documentar seja uma decisão, não um esquecimento.
