# Projeto novo: do repositório ao ar, com backup

Este guia leva um projeto que nasce deste template do repositório criado até o sistema no ar e com backup, no
Dokploy da letsup, com os segredos no Doppler. Nada aqui é escolha do projeto: nomes, imagem, segredos, arquivos e
backup seguem o padrão do servidor.

O caminho principal é **pedir ao Claude pelo MCP do Dokploy e do Doppler**. Os pedidos estão prontos para copiar:
troque `<cliente>` e os outros marcadores. O resto é seu: valores de segredo (pelo script do Doppler), tokens,
Cloudflare, scripts e push.

As regras fixas estão em `.claude/rules/deploy.md`. O detalhe da infraestrutura mora no repositório central do
servidor (`letsupdev/migracao-dokploy`). Quando este guia cita `docs/...` sem dizer o repositório, é o central.

## 0. Antes de começar

### Quem faz o quê

| Quem | Faz | Nunca |
|---|---|---|
| Claude, pelo MCP | Cria o que ainda não existe (projeto, configs, Applications, tag) sem pedir. Pede confirmação **por pacote** para toda ação crítica: deploy, domínio, Schedule Job, variável de produção, Trusted IPs, apagar o `dev` e o `stg` do Doppler | Ler valor de segredo, criar token, gravar valor real, regravar a aba Environment de uma Application depois que você colou um segredo nela |
| Você | O `scripts/provisionar.ps1` (banco, usuários de leitura, valores no Doppler, bucket e token, sem nenhum segredo na tela), o Cloudflare, o Databasus, o cofre e o push | Colar segredo ou token no chat ou em commit |

**Pacote** é uma lista que nomeia cada ação e o alvo, de um projeto e de uma etapa. O seu "sim" vale só para
aquela lista. Apagar qualquer coisa é sempre uma ação por vez, cada uma com o seu "sim".

### O que precisa estar pronto

- **Tailscale conectado** na tailnet do time. O painel do Dokploy, o Databasus e a API de administração do
  storage só abrem por ela (`https://up.tail2fa376.ts.net`).
- **MCP do Dokploy** instalado, com `DOKPLOY_URL=https://up.tail2fa376.ts.net` (`docs/13-mcp-dokploy.md`).
- **MCP do Doppler** instalado e com login (`docs/14-doppler.md`, seção 1), e acesso ao painel da workplace
  **UP Desenvolvedora**, com permissão para criar projetos e service tokens.
- **CLI do Doppler** na sua máquina, com login (`doppler login`): é por ele que o `provisionar.ps1` grava os
  valores e cria o token.
- **Chave da API do Dokploy:** no painel, **Settings → Profile → API/CLI → Generate** (a mesma do MCP serve). O
  `provisionar.ps1` a pede sem eco.
- **Acesso ao cofre** do time: a conta e a chave raiz do storage saem dele, e as senhas do `backup_ro` e do
  `consulta` vão para ele.
- **O repositório no GitHub** da `letsupdev`, criado a partir deste template, com o `deploy/Dockerfile`
  conferido na sua máquina (seção 6).

### Os marcadores

| Marcador | O que é | Exemplo |
|---|---|---|
| `<cliente>` | Nome do sistema como o usuário o vê, minúsculas e hífen. Vale para o projeto no Dokploy e no Doppler, o bucket, a chave do storage e os domínios | `loja-azul` |
| `<cliente_db>` | O `<cliente>` com `_` no lugar do `-`: nome do banco e do usuário dono | `loja_azul` |
| `<dev>` | A tag do dev responsável no Dokploy (é o filtro **Tag** do painel de uso) | `Bernardo` |
| `<repo>` | O repositório no GitHub | `letsupdev/loja-azul` |

No código, antes do primeiro deploy, troque o `cookiePrefix` de `app` para `<cliente>` em
`server/src/modules/auth/auth.ts`.

### A ordem

| # | Passo | Quem | Seção |
|---|---|---|---|
| 1 | Projeto e configs no Doppler, com os IPs do servidor | Claude | 1.1 |
| 2 | Projeto, tag e Applications no Dokploy, com Auto Deploy e sem réplica | Claude | 2.1 e 2.3 |
| 3 | DNS e certificado | Você | 3 |
| 4 | `provisionar.ps1`: banco, valores no Doppler, bucket, usuários de leitura e token | Você | 4 |
| 5 | Backup do bucket e do banco (`MAPA_BUCKETS` e Databasus) | Você | 4.2 e 5 |
| 6 | Domínios e primeiro deploy | Claude, com confirmação | 2.4 e 2.5 |
| 7 | Conferência ao subir | Claude e você | 7 |
| 8 | Retirada do `0.0.0.0/0` | Claude, com confirmação | 1.5 |

## 1. Doppler

O projeto `<cliente>` tem só o ambiente `prd`: a raiz `prd` e uma branch config `prd_<application>` por
Application com segredo em execução. Neste template é só a `prd_api`; o `front` em nginx não tem config, porque
toda `VITE_*` vai no build. Worker e cron novos ganham a sua (`prd_worker-<função>`, `prd_cron-<função>`). O valor
que duas ou mais Applications usam fica na raiz `prd`.

### 1.1 Projeto, configs e Trusted IPs (Claude)

```text
No Doppler, workplace UP Desenvolvedora, crie o projeto <cliente> só com o ambiente prd:
- apague os ambientes dev e stg que o Doppler cria (me peça confirmação, um por vez);
- crie a branch config prd_api;
- grave nos Trusted IPs de prd e de prd_api os IPs do servidor, 181.215.253.34/32 e
  2804:7110:5100:10a:2c60:f5ff:fe00:71f2/128 (confirmação), sem tirar o 0.0.0.0/0 ainda;
- confira com configs_list e configs_list_trusted_ips e me mostre o resultado.
Não leia valores nem crie tokens.
```

O `0.0.0.0/0` fica até o fim (seção 1.5). Enquanto ele estiver lá, o MCP e o CLI da sua máquina funcionam.

### 1.2 Os blocos (no repositório)

As variáveis de produção de cada config ficam em `deploy/doppler/<config>.env.example`, sem segredo. Neste
template é só o `deploy/doppler/prd_api.env.example`. Cada linha diz o que o script faz com a chave (quem grava
é o `scripts/enviar-envs-doppler.ps1`, chamado pelo `provisionar.ps1`):

| No bloco | O script |
|---|---|
| `NOME=valor` | Grava o valor como está; `<cliente>` vira o `-Cliente` |
| `NOME=` | Grava vazio (desligado) |
| `NOME=GERAR` | Gera um segredo aleatório (32 bytes em hexadecimal): `BETTER_AUTH_SECRET`, `INTEGRATION_API_KEY` |
| `NOME=PEDIR` | Pede o valor, sem eco: `SEED_ADMIN_EMAIL`, `SEED_ADMIN_PASSWORD`. A `DATABASE_URL` e o `S3_SECRET_ACCESS_KEY` também são `PEDIR`, mas o `provisionar.ps1` os informa: a URL vem do banco, e o segredo, gerado por ele |

- `S3_ENDPOINT` é o endereço que o navegador alcança: o link assinado sai dele. `S3_INTERNAL_ENDPOINT` é o das
  operações do servidor (gravar, apagar), pela rede interna, sem passar pelo Cloudflare.
- A central de chamados fica desligada (as três `TICKET_WEBHOOK_*` vazias). Preencha só quando o projeto usar.
- Projeto com domínio próprio do cliente: troque os dois hosts do bloco (seção 3.2).
- **Variável nova** entra no bloco, no `server/src/config/env.ts` e no `server/.env.example`, no mesmo commit.
- Valor usado por duas ou mais Applications vai num `deploy/doppler/prd.env.example` (a raiz), que o script
  grava primeiro.

### 1.3 Os valores no Doppler (pelo `provisionar.ps1`)

É a etapa 2 do `provisionar.ps1` (seção 4): ele chama o `scripts/enviar-envs-doppler.ps1` com a `DATABASE_URL` e o
`S3_SECRET_ACCESS_KEY` já preenchidos.

- Ele mostra o plano, só com os nomes (`grava` ou `mantém`), e pergunta `Gravar? (s/n)`. Os `PEDIR` que sobram (o
  e-mail e a senha do admin inicial, 12+ caracteres) são pedidos um por um, sem eco: cole com o botão direito.
- **Rodar de novo é seguro:** só grava o que a config ainda não tem, e nenhum segredo muda. Para regravar uma
  chave, rode o `enviar-envs-doppler.ps1 -Cliente <cliente> -Substituir NOME` sozinho (o `GERAR` gera outro valor;
  o `PEDIR` pede de novo). Trocar o `BETTER_AUTH_SECRET` derruba todas as sessões.
- **Variável nova depois da subida:** entra no bloco e no código, e o `provisionar.ps1` rodado de novo a grava (as
  outras etapas encontram tudo pronto e seguem).
- **Admin inicial:** a `SEED_ADMIN_PASSWORD` tem **12 caracteres ou mais**. Mais curta, a `api` não sobe
  (`[env] SEED_ADMIN_PASSWORD: Too small` no log) e reinicia em ciclo: corrija o valor no painel do Doppler, e o
  contêiner seguinte já sobe com ele, sem redeploy. O seed só roda com o banco vazio: depois que o admin existe,
  mudar as duas chaves não muda nada (seção 2.5, "Admin errado"). Depois do primeiro login, troque a senha no
  sistema e deixe `SEED_ADMIN_EMAIL` e `SEED_ADMIN_PASSWORD` vazias pelo painel do Doppler.
- `Sem acesso à config`: falta o `doppler login`, a config não existe (seção 1.1) ou o `0.0.0.0/0` já saiu dos
  Trusted IPs (seção 1.5): nesse caso, mude pelo painel.

**Numa branch config, nunca apague uma chave que a raiz também tem:** a branch não volta ao valor da raiz, ela
fica sem a chave (`docs/03`, parede 128). Valor comum muda na raiz.

### 1.4 O token (pelo `provisionar.ps1`)

É a etapa 5: para cada branch config `prd_<application>`, o token só de leitura `dokploy-<application>`, gravado
como `DOPPLER_TOKEN` na aba **Environment** da Application. Ele não aparece na tela. Só grava com a aba vazia: se
ela já tiver outra variável, a etapa é pulada e avisa.

A imagem já traz o `com-segredos`: com `DOPPLER_TOKEN`, o processo sobe pelo `doppler run`; sem ele, roda o
comando direto. Token vazado: revogue no Doppler (projeto → config → **Access** → **Service Tokens**), apague a
linha da aba Environment e rode o `provisionar.ps1` de novo.

### 1.5 Retirada do `0.0.0.0/0` (Claude, por último)

Só depois das variáveis, do token e da conferência ao subir (seção 7):

Rode antes o que ainda precisar do `provisionar.ps1`: ele passa pelo Doppler (etapas 2 e 3), inclusive com
`-Usuarios`, e depois da retirada para no `403`.

```text
No Doppler, projeto <cliente> (com a minha confirmação): confira que prd e prd_api têm os dois IPs do servidor
nos Trusted IPs; tire o 0.0.0.0/0 das duas (configs_delete_trusted_ip); reinicie a api (Reload) e confira no
log que ela sobe sem Doppler Error. Se cair, devolva o 0.0.0.0/0 às duas e investigue.
```

- **Confira a lista antes:** depois da retirada, nem ela abre pela sua máquina. O `403` do MCP é a prova de que o
  `0.0.0.0/0` saiu.
- **O Reload para a `api` por alguns segundos** (o Cloudflare responde `522`): faça fora do horário de uso.
- Daí em diante, o MCP, o CLI e o script da sua máquina recebem `403` nessa config, e mudança de valor é só pelo
  painel (o login no painel não passa pelos Trusted IPs). Valor novo vale no próximo reinício da `api`.

## 2. Dokploy

O receituário completo das chamadas está em `docs/13-mcp-dokploy.md`. O Claude segue a receita, e os pedidos
abaixo dizem o que pedir.

### 2.1 Projeto e tag (Claude)

```text
No Dokploy, crie o projeto <cliente> (o ambiente production vem junto; pegue o environmentId com project-one)
e atribua a tag <dev> ao projeto (tag-all para o tagId; se a tag não existir, crie). Me mostre os ids.
```

A tag põe o projeto no filtro **Tag** do painel "Uso por projeto" do Grafana. Não precisa liberar o projeto a
nenhum usuário: o painel usa a chave do dono, que vê todos os projetos.

### 2.2 Banco (pelo `provisionar.ps1`)

É a etapa 1 do `provisionar.ps1` (seção 4): o Postgres `db` (App Name `<cliente>-db`, banco e usuário
`<cliente_db>`, `postgres:18`, limite de 1 GiB), com a senha gerada por ele, e o deploy. A senha não aparece: fica
no Dokploy, e a `DATABASE_URL` vai direto para o Doppler.

O nome do banco nunca pode ser igual a uma pasta da raiz da imagem (`app`, `server`, `usr`...): o Bun SQL lê o
nome como caminho (`docs/03`, parede 135). O script recusa esses nomes.

### 2.3 Applications, com Auto Deploy e 0 réplicas (Claude)

Uma Application por serviço, com o nome do estágio do `deploy/Dockerfile`. Neste template: `api` e `front`.

```text
No Dokploy, projeto <cliente>, ambiente production, crie as Applications api e front, sem deploy:
- appName <cliente>-api e <cliente>-front;
- antes do provider: 0 réplicas e Auto Deploy ligado;
- GitHub <repo>, branch main, Watch Paths nas duas: server/**, client/**, package.json, pnpm-lock.yaml,
  pnpm-workspace.yaml, .npmrc, deploy/Dockerfile, deploy/Dockerfile.dockerignore, deploy/nginx-spa.conf;
- Build Type Dockerfile, deploy/Dockerfile, Docker Context Path ".", Docker Build Stage = o nome da Application;
- limite de memória: api 671088640 bytes, front 536870912 bytes;
- no front, Build-time Argument VITE_API_URL=https://api-<cliente>.letsup.cloud (não em Build Secrets);
- nas duas, "Create Env File" desligado (createEnvFile: false);
- na api, a aba Environment fica vazia: o DOPPLER_TOKEN quem cola sou eu.
Me mostre o App Name de cada uma.
```

- **Auto Deploy ligado desde a criação** (decidido em 16/12/2026): projeto novo não tem usuário a proteger
  antes de subir. Todo push na `main` que toque os Watch Paths faz o deploy, pela GitHub App do Dokploy; até o
  primeiro deploy (seção 2.5), com 0 réplicas, ele só constrói a imagem.
- **Memória de partida** (as medidas do Rubik): `db` 1 GiB, `api` 640 MiB, `front` 512 MiB. Ajuste depois pelo
  painel "Uso por projeto".
- **Watch Paths iguais na `api` e no `front`:** todo deploy sobe a `api` e roda o `ticket-sync`, que fecha os
  chamados concluídos e avisa os autores.
- **Migration no comando de início:** o Dokploy não tem pre-deploy. O `CMD` da `api` roda
  `migrate → seed → ticket-sync → main`. A migration precisa ser compatível com a versão anterior: o deploy é
  `start-first`, e a nova sobe antes de a velha sair.
- **Chamada entre Applications:** `http://<App Name>:3000`, com o App Name que tem o sufixo. Nunca o domínio
  público.

#### Worker e cron

Serviço de fundo novo ganha estágio próprio no `deploy/Dockerfile`, **antes** do `sem-estagio`, a partir do
`api` (herda o Node, as dependências, o usuário `app` e o `com-segredos`):

```dockerfile
FROM api AS worker-<função>
HEALTHCHECK NONE
CMD ["node", "server/dist/<caminho>/<worker>.js"]

FROM api AS cron-<função>
HEALTHCHECK NONE
CMD ["sh", "-c", "trap 'exit 0' TERM INT; sleep infinity & wait"]
```

- O cron é uma Application parada à espera: o processo 1 é `sleep infinity`, e o Schedule Job roda a tarefa
  dentro dela. O `@Cron` interno (o `ticket-cleanup`, às 04:00) continua dentro da `api`.
- Rotina de fundo nova ganha uma chave de liga/desliga (`z.enum(['true', 'false'])`, nunca
  `z.coerce.boolean()`).

```text
No Dokploy, projeto <cliente>, crie a Application cron-<função> como as outras (Auto Deploy ligado,
0 réplicas, mesmo repositório e branch, Build Stage cron-<função>, Watch Paths: server/**, package.json,
pnpm-lock.yaml, deploy/Dockerfile), limite de 268435456 bytes, Swarm stop-first
({"Parallelism":1,"Delay":10000000000,"FailureAction":"rollback","Order":"stop-first"}) e sem domínio.
Depois do primeiro deploy, crie o Schedule Job <tarefa> (confirmação): shell sh, timezone UTC,
expressão "<cron>", comando
flock -n /tmp/<tarefa>.lock timeout 1800 com-segredos node server/dist/<caminho>/<tarefa>.js
```

O `com-segredos` vem depois do `flock` e do `timeout`: o `docker exec` do Schedule Job não passa pelo
`ENTRYPOINT` da imagem. No Doppler, o cron ganha a config `prd_cron-<função>` (seção 1.1), o bloco
`deploy/doppler/prd_cron-<função>.env.example` e o token `dokploy-cron-<função>` (seção 1.4). O worker é igual, sem Schedule Job e com o mesmo `stop-first` (dois nunca processam a
mesma fila). O limite de 256 MiB é um palpite de partida: confira no painel de uso.

### 2.4 Domínios (Claude, com confirmação)

```text
No Dokploy, projeto <cliente> (confirmação): domínio api-<cliente>.letsup.cloud na api e <cliente>.letsup.cloud
no front, os dois com Container Port 3000, HTTPS ligado, Certificate None, path / e Strip Path desligado.
```

- **Certificate None, sempre.** Domínio criado com Let's Encrypt fica preso tentando emitir: o certificado é o de
  origem do Cloudflare, que o Traefik já tem (`docs/03`, parede 139).
- **Um nível só:** `api.<cliente>.letsup.cloud` fica fora do certificado curinga.

### 2.5 Primeiro deploy (Claude, com confirmação)

Só depois do `provisionar.ps1` (seção 4), com o token gravado na `api`.

```text
No Dokploy, projeto <cliente> (confirmação): 1 réplica e deploy na api; depois, 1 réplica e deploy no front.
Em cada um, espere o fim do build e confira no application-readLogs que o serviço está no ar
("API no ar" na api, sem erro no nginx do front). "done" no deploy não basta.
```

No log da `api`, a primeira subida mostra as migrations, o `[seed] admin criado: <e-mail>` e a linha `API no ar`
com `storage: on`. `Doppler Error` no começo do log é token errado ou IP fora dos Trusted IPs.

**Admin errado** (e-mail digitado errado, senha esquecida): o seed não roda de novo, porque a base já tem usuário
(`[seed] base já tem usuários` no log), e o sistema não troca e-mail, nem a própria senha sem a atual. No pgAdmin
(seção 5.5), com o usuário dono do banco, veja o que foi gravado:

```sql
SELECT email, role, created_at FROM "user";
```

- **E-mail errado, senha conhecida:** `UPDATE "user" SET email = '<certo>' WHERE email = '<errado>';` e entre.
- **Senha perdida, e o admin é o único usuário:** corrija `SEED_ADMIN_EMAIL` e `SEED_ADMIN_PASSWORD` no Doppler,
  rode `DELETE FROM "user";` (leva junto sessões, notificações e permissões, sem volta) e peça ao Claude o
  redeploy da `api` (com confirmação). O log mostra de novo o `[seed] admin criado`.
- **Já há outros usuários:** não apague. Outro admin define a senha pela tela de Usuários.

## 3. Cloudflare

### 3.1 Domínio na `letsup.cloud` (o padrão)

Nada a criar. O registro curinga `*` (com proxy, nuvem laranja) já aponta para o servidor, e o certificado de
origem `*.letsup.cloud` já está no Traefik, com SSL **Full (strict)** na zona.

Confira só duas coisas:

- **Nenhum registro explícito** com o mesmo nome. No Cloudflare, zona `letsup.cloud` → **DNS** → busque
  `<cliente>`. Registro explícito vence o curinga e manda o tráfego para outro lugar.
- **O proxy responde.** Os endereços têm de ser do Cloudflare, nunca o IP do servidor:

```powershell
Resolve-DnsName api-<cliente>.letsup.cloud -Server 1.1.1.1 | Select-Object Name, IPAddress
```

### 3.2 Domínio próprio do cliente

Decida antes, com o time (pendência 31 do central):

- **A zona está num Cloudflare?** Ela precisa estar, com proxy (nuvem laranja). Sem Cloudflare na frente, o
  servidor não responde: o firewall só aceita o Cloudflare nas portas web, e o Let's Encrypt também não serve.
- **Em qual conta?** O certificado de origem é gerado na conta onde a zona está: SSL/TLS → **Origin Server** →
  **Create Certificate**, hosts `<zona>` e `*.<zona>`, 15 anos, PEM. A chave privada só aparece nessa tela: vai
  para o cofre e para o Dokploy (**Certificates** → **Add Certificate**, o certificado e a chave), por você.
  Depois, **Reload do Traefik** (Settings → Web Server → menu Traefik → Reload): sem ele, o Cloudflare dá `526`.
- **Registros:** `<host>` e `api-<host>` para o IP do servidor (o mesmo do curinga da `letsup.cloud`), com proxy.
  SSL/TLS da zona em **Full (strict)**.

Os domínios do Dokploy continuam com Certificate None (seção 2.4). Mais nomes, rotas e Paths:
`docs/12-dominios-e-rotas.md`.

## 4. Provisionar (você, um comando)

### 4.1 O `provisionar.ps1`

Depois das seções 1.1, 2.1 e 2.3 (projeto e configs no Doppler, projeto e Applications no Dokploy). Na raiz do
repositório, com o Tailscale conectado:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\provisionar.ps1 -Cliente <cliente>
```

Ele pede, sem eco, a chave da API do Dokploy e a conta e a chave raiz do storage (no cofre; cole com o botão
direito). Mostra o plano e pergunta `Seguir? (s/n)`: `n` não faz nada. As etapas, nesta ordem:

| # | Etapa | O que fica pronto |
|---|---|---|
| 1 | Banco | O `db` no ar, com a senha gerada pelo script (seção 2.2) |
| 2 | Doppler | Todas as chaves dos blocos, com a `DATABASE_URL` do banco e o `S3_SECRET_ACCESS_KEY` gerado (seção 1.3) |
| 3 | Bucket e chave | O bucket `<cliente>` e a chave `<cliente>`, com acesso só a ele e o segredo que está no Doppler |
| 4 | `backup_ro` e `consulta` | Os dois usuários só de leitura, pela Application temporária `usuarios-db`, apagada no fim (seção 5.1) |
| 5 | Token | O `DOPPLER_TOKEN` na aba Environment de cada Application com config (seção 1.4) |

- **Nenhum segredo aparece**, fora as senhas do `backup_ro` e do `consulta`, uma vez, no bloco do fim: leve ao
  cofre e ao Databasus (seção 5.2). Nunca no chat.
- **Rodar de novo é seguro:** cada etapa encontra o que já existe e segue. O `backup_ro` e o `consulta` só são
  refeitos com `-Usuarios` (senhas novas: refaça o cadastro do Databasus).
- **O segredo do bucket vai para o Doppler antes da chave:** se a etapa 3 falhar, rodar de novo usa o mesmo
  segredo. O autoteste da chave roda sempre com o segredo do Doppler e prova que os dois combinam.
- Mais de um bucket: `-Buckets <cliente>,<cliente>-midia`.
- **Mensagens de erro e o que fazer:**
  - `Dokploy recusou a chave da API`: gere outra (seção 0).
  - `Ainda há uma Application usuarios-db`: uma rodada anterior parou no meio. Apague-a no painel (o Environment
    dela tem senhas) e rode de novo.
  - `Autoteste da chave com o segredo do Doppler falhou`: a chave `<cliente>` já existia no storage, com outro
    segredo. Apague a chave no console do storage (pela tailnet) e rode de novo.
  - `O Doppler não foi gravado`: você respondeu `n` no `Gravar? (s/n)`. O banco fica; rode de novo.
  - Bucket e chave: `docs/guia.md`, seção 5, "Bucket e chave do projeto no RustFS".
- O `scripts/criar-bucket-rustfs.ps1` e o `scripts/enviar-envs-doppler.ps1` também rodam sozinhos. O primeiro é
  uma cópia do script do central, que é a fonte da verdade.

### 4.2 Depois do script, no painel do Dokploy

O Environment dos Composes tem segredos, então é você quem edita:

1. **Backup e painel de uso:** projeto `infra` → Compose `backup-buckets` → **Environment** → acrescente
   `,<cliente>=<cliente>` ao fim do `MAPA_BUCKETS` (formato `bucket=cliente`, separado por vírgula, sem espaço)
   e faça o **Redeploy**. Faça o mesmo no Compose `metricas`. Bucket fora do mapa não entra no backup semanal, e
   o job termina com erro.
2. **Upload direto do navegador** (só se o projeto passar a gravar com link assinado de `PUT`; o template sobe a
   foto pela `api` e não precisa): Compose `rustfs` → **Environment** → acrescente `,https://<cliente>.letsup.cloud`
   ao `RUSTFS_CORS_ALLOWED_ORIGINS` e faça o **Redeploy**. Depois, peça ao Claude:

```text
Confira o preflight de PUT em https://s3.letsup.cloud/<cliente>/teste com Origin https://<cliente>.letsup.cloud
e com a origem de um projeto que já estava na lista: os dois têm de dar 200 com a própria origem em
access-control-allow-origin e etag em access-control-expose-headers.
```

## 5. Banco: usuários, backup e cofre

O backup lê o banco com o usuário `backup_ro`; o time consulta com o `consulta`. Os dois são só de leitura.

### 5.1 Usuários `backup_ro` e `consulta`

São a etapa 4 do `provisionar.ps1` (seção 4.1): a Application temporária `usuarios-db` (imagem `postgres:18`,
com o `scripts/criar-backup-ro-dokploy.sh`) é criada, roda e é apagada, e as duas senhas aparecem no bloco do fim.
O usuário só é criado se não existir; a senha e as permissões são reaplicadas a cada rodada (`-Usuarios`).

### 5.2 Cadastro no Databasus (você)

Painel `https://up.tail2fa376.ts.net:4005` → **Databases** → novo → **PostgreSQL**. O bloco do fim do
`provisionar.ps1` traz os campos de conexão nesta ordem:

| Campo | Valor |
|---|---|
| Nome | `<cliente>` (o nome do arquivo no R2 começa por ele) |
| Host | O App Name do `db`, com o sufixo (ex.: `<cliente>-db-abc123`) |
| Porta | `5432` |
| Banco | `<cliente_db>` |
| Usuário | `backup_ro`, com a senha do cofre (só o valor, sem espaço) |
| Modo SSL | Desativado |
| Storage | `databases-r2` |
| Criptografia | Ligada |
| Agenda | Diária, 06:00 UTC |
| Retenção | **"count" de 7** (nunca "time period") |
| Teste de restauração automático | Desligado |

Na oferta de criar um usuário só de leitura, clique em **Pular**: o `backup_ro` já existe. O projeto não leva
regra própria no R2: as do bucket `letsup-backups` são fixas, por pasta.

### 5.3 Conferência do primeiro backup (você)

Rode **"backup agora"** no cadastro. No R2, bucket `letsup-backups`, pasta `databases/`, têm de aparecer dois
objetos: `<cliente>-<data>-<id>` e `<cliente>-<data>-<id>.metadata`. Baixe o primeiro e confira que está cifrado:

```powershell
[System.IO.File]::ReadAllBytes("<arquivo>")[0..7] | ForEach-Object { $_.ToString("X2") }
```

```powershell
Select-String -Path "<arquivo>" -Pattern "<nome de uma tabela>" -SimpleMatch -Quiet
```

O primeiro tem de mostrar `50 47 52 53 55 53 30 31` (`PGRSUS01`), e o segundo, `False`. Apague o arquivo baixado.

### 5.4 Cofre

Ao fim, o cofre do time tem, para `<cliente>`, as senhas do `backup_ro` e do `consulta`. O resto fica onde é
usado, sem cópia: a senha do dono do `db` no Dokploy, e os segredos gerados (`BETTER_AUTH_SECRET`,
`INTEGRATION_API_KEY`, o segredo da chave do storage) e o token no Doppler. Um token perdido se gera de novo.

### 5.5 pgAdmin (você)

Painel `https://up.tail2fa376.ts.net:5050`, com o Tailscale conectado e a sua conta. Na conexão (o formulário do
Query Tool Workspace, ou **Register → Server**):

| Campo | Valor |
|---|---|
| Server Name | `<cliente>` |
| Host name/address | O App Name do `db`, com o sufixo (ex.: `<cliente>-db-abc123`) |
| Porta | `5432` |
| Banco de dados | `<cliente_db>` |
| Usuário | `consulta`, com a senha do cofre (só leitura). Para corrigir dado, o dono, `<cliente_db>`, com a senha do Dokploy (projeto → `db` → **Internal Credentials**) |
| Role | Vazio |
| Modo SSL (`sslmode`) | `disable`: a rede é interna, sem TLS |

Nenhuma dessas senhas vai para o chat.

## 6. Imagens Docker

O deploy é só pelo `deploy/Dockerfile`, com um estágio por Application e o nome dela. O último estágio,
`sem-estagio`, falha de propósito (sem Build Stage, o build para com mensagem clara): não remova, e ponha estágio
novo antes dele.

### Bases deste template

| Imagem | Onde | Versão |
|---|---|---|
| `node:22-alpine` | `api` (e worker e cron, a partir dela) | Pelo `.nvmrc` (`22`); pnpm pelo `packageManager` (`pnpm@10.15.0`) |
| `nginx:1.27-alpine` | `front` | Fixa no `ARG NGINX_VERSION` |
| `dopplerhq/cli:3.77.1@sha256:955488ce...` | O `doppler` do `com-segredos` | Pelo digest, no estágio `api` |
| `postgres:18` | O `db` do Dokploy e a `usuarios-db` | Principal fixa |
| `postgres:18-alpine` | `docker-compose.yml` (só desenvolvimento) e o CI | A mesma principal da produção |

Projeto que trocar de linguagem usa os moldes do central, em `templates/deploy/`: Bun (`oven/bun`, com a versão
**igual** à do `packageManager`, parede 141), Python (`python:3.13-slim` com `ghcr.io/astral-sh/uv:0.13.9`),
.NET (`mcr.microsoft.com/dotnet/sdk` e `aspnet`, na versão do projeto) e scraper (`mcr.microsoft.com/playwright`).

### O que não usar

- **Tag `latest`** ou sem versão: o build de amanhã sobe outra coisa.
- **Base sem `ca-certificates` com o Doppler:** o primeiro deploy com token cai com erro x509. A Alpine já traz;
  Debian slim instala o pacote antes do bloco do `com-segredos` (`docs/03`, parede 84).
- **`docker-compose.yml` em produção:** ele é do ambiente local. Projeto não vira Compose no Dokploy, nem por
  grupo de serviços.
- **`server/Dockerfile` e `client/Dockerfile` no deploy:** são as imagens do teste local (`pnpm docker:prod`).
- **Postgres de outra versão principal:** desenvolvimento, CI e produção ficam no 18. No 18, o volume de dados é
  montado em `/var/lib/postgresql` (os dados ficam em `/var/lib/postgresql/18/docker`); montado em
  `/var/lib/postgresql/data`, o contêiner não sobe.
- **Healthcheck com efeito colateral:** o `/health` só lê (parede 122).
- **`.claude/` e segredos dentro da imagem:** o `deploy/Dockerfile.dockerignore` já tira `.env`, chaves e builds
  locais. Não o apague (parede 126).

### Conferir na sua máquina antes do primeiro deploy

Só com valores fictícios, nunca com o `.env` real:

```powershell
docker build -f deploy/Dockerfile --target api -t teste-api .
```

```powershell
docker build -f deploy/Dockerfile --target front --build-arg VITE_API_URL=https://api-teste.invalid -t teste-front .
```

```powershell
docker build -f deploy/Dockerfile .
```

O último tem de falhar no `sem-estagio`. A `api`, com um Postgres descartável e variáveis falsas, responde `200`
no `/health` e fica `healthy`; com `-e DOPPLER_TOKEN=dp.st.falso`, sai na hora com
`Doppler Error: Invalid Auth token`.

## 7. Conferências

### 7.1 Conferência ao subir

"Done" no deploy não prova o sistema no ar. Antes de dizer que está no ar (`docs/02-playbook.md`, "Conferência ao
subir"):

```text
Confira o projeto <cliente> no Dokploy, só lendo: o log de cada Application mostra o serviço no ar e os
contêineres estão healthy; https://api-<cliente>.letsup.cloud/health responde 200; o bundle do front
(/assets/index-*.js) tem https://api-<cliente>.letsup.cloud e nenhum localhost; o preflight de
https://api-<cliente>.letsup.cloud vindo de https://<cliente>.letsup.cloud devolve a origem; os Schedule Jobs
existem e o processo 1 de cada cron é sleep infinity. Diga o que não conseguiu conferir.
```

Você, no navegador:

- login **e** uma tela de dados abrem sem erro no console, inclusive no Safari (o cookie vai entre
  `<cliente>.` e `api-<cliente>.`);
- abrir um chamado com foto e ver a foto: prova a gravação pelo endereço interno e o link assinado pelo público;
- o login aceita 5 senhas erradas em 5 minutos **por pessoa**; passou disso, `429` até a janela fechar. Se uma
  pessoa errando barra o login de todas, o IP do cliente não está chegando (`.claude/rules/licoes.md`, L9);
- cron: **Run Manually** no Schedule Job, com o resultado no log.

E no seu terminal, o `provisionar.ps1` terminou com `Pronto` (seção 4.1), antes da retirada do `0.0.0.0/0`.

### 7.2 Domínios e rotas

Neste template, o front e a API ficam em domínios separados (`<cliente>.letsup.cloud` e
`api-<cliente>.letsup.cloud`), com o CORS e o cookie entre os dois. Projeto que precisar de outro padrão (API no
mesmo domínio, por Path) segue `docs/12-dominios-e-rotas.md`.

### 7.3 Nomes

Tudo pelo `<cliente>` (`docs/01-arquitetura.md`, seção 5): projeto no Dokploy e no Doppler, bucket, chave, nome
no Databasus; Applications `api`, `front`, `worker-<função>`, `cron-<função>`; banco `db`; configs `prd` e
`prd_<application>`. Nunca `proj-NN`, e nunca um segundo ambiente (sem staging).

### 7.4 Métricas e tag

Até 5 minutos depois do primeiro deploy, o projeto aparece no Grafana (`https://up.tail2fa376.ts.net:3030`),
painel **Uso por projeto**, com CPU, memória e rede, e aparece no filtro **Tag** pelo `<dev>`. O bucket aparece
na tabela **Buckets** depois que entrou no `MAPA_BUCKETS` do `metricas`. Projeto que não aparece: confira a tag
(seção 2.1).
