# Deploy — Dokploy + Doppler

Projeto que nasce deste template sobe no **Dokploy** da letsup, com os segredos no
**Doppler**. Esta rule é o que não pode faltar. **O passo a passo, do repositório
ao ar e com backup, com os pedidos ao Claude prontos, é o `docs/projeto-novo.md`
deste repositório.** O detalhe de cada assunto da infraestrutura mora no
repositório central do servidor (`letsupdev/migracao-dokploy`):

| Assunto | No repositório central |
|---|---|
| MCP do Dokploy (receita das chamadas, pegadinhas) | `docs/13-mcp-dokploy.md` |
| MCP do Doppler (instalar, login, travas) | `docs/14-doppler.md`, seção 1 |
| Nomes | `docs/01-arquitetura.md`, seção 5 |
| Infra compartilhada (storage, backups, métricas, tailnet) | `docs/08-infra.md` |
| Problemas já vividos, com a solução | `docs/03`, seção 9 (paredes) |

**Imagem de produção:** só o `deploy/Dockerfile`. O `server/Dockerfile` e o
`client/Dockerfile` são as imagens por app do teste local (`pnpm docker:prod`).

## 1. Quem faz o quê

| Quem | Faz | Nunca |
|---|---|---|
| Claude | Código, `deploy/Dockerfile`, `.env.example`, os blocos do Doppler. Pelo MCP do Doppler: projeto e configs, Trusted IPs com confirmação; confere nomes (`configs_list`, `secrets_names`). Pelo MCP do Dokploy: cria o que ainda não está em uso sem pedir; deploy, domínio, Schedule Job, variável de produção e Auto Deploy com a confirmação da pessoa, por pacote; apagar, uma ação por vez | Ler valor de segredo; criar service token; gravar valor real; regravar a aba Environment depois que a pessoa colou um segredo nela; DNS, banco, bucket ou `git push` por conta própria |
| Pessoa | O `scripts/provisionar.ps1` (banco, valores reais no Doppler, bucket e chave, usuários só de leitura e token), o Cloudflare, o cofre e o push | Colar segredo ou token no chat ou em commit |

Pacote é uma lista de um projeto e de uma etapa que nomeia cada ação e o alvo; o
"sim" da pessoa vale só para aquela lista (`docs/13-mcp-dokploy.md`, "Onde vale").

## 2. Nomes: um só, em todo lugar

`<cliente>` é o nome do sistema como o usuário o vê (título, PWA, PDFs), em
minúsculas e com hífen. Nunca `proj-NN`.

| O quê | Nome |
|---|---|
| Projeto no Dokploy e no Doppler, bucket e chave do storage | `<cliente>` |
| Ambiente do Dokploy | `production` (sem staging) |
| Applications | `api`, `front`; serviço novo: `worker-<função>`, `cron-<função>`, `ia` |
| App Name na criação | `<cliente>-<serviço>` |
| Banco | `db` |
| Domínios | `<cliente>.letsup.cloud` (front) e `api-<cliente>.letsup.cloud` (API) |
| Configs do Doppler | raiz `prd` e `prd_<application>` |

- Domínio com **um nível só**: `api.<cliente>.letsup.cloud` fica fora do certificado curinga.
- `cookiePrefix` em `server/src/modules/auth/auth.ts`: troque `app` por `<cliente>`.

## 3. Imagem: `deploy/Dockerfile`

- **Um estágio por Application, com o nome dela** (`api`, `front`). Serviço novo
  ganha estágio novo, e o nome dele vai no Docker Build Stage. O último estágio,
  `sem-estagio`, falha de propósito: não remova.
- **Porta 3000** em todo serviço com domínio, definida na imagem. `HEALTHCHECK`
  em `/health`; worker e cron: `HEALTHCHECK NONE`.
- **Migration encadeada no `CMD`** (o Dokploy não tem pre-deploy):
  `migrate → seed → ticket-sync → main`. Ela precisa ser compatível com a versão
  anterior: o deploy da `api` é `start-first`, e a nova sobe antes de a velha sair.
- **Doppler na imagem:** todo estágio com segredo em execução tem o bloco do
  `com-segredos` (o `api` já tem), com `ENTRYPOINT ["com-segredos"]`. Sem
  `DOPPLER_TOKEN`, ele roda o comando direto. Base sem `ca-certificates` instala
  o pacote antes do bloco (a Alpine já traz): sem ele, o primeiro deploy com
  token cai com erro x509.
- **Front SPA em nginx fica fora do Doppler.** Toda `VITE_*` é de build: `ARG`
  com checagem no estágio `front` e Build-time Arguments no Dokploy. Mudou o
  valor, faça Redeploy: ele fica dentro do bundle.
- **Versões fixas:** Node pelo `.nvmrc`, pnpm pelo `packageManager`, imagens com
  tag. Nunca `latest`.

Antes de entregar, na sua máquina, só com valores fictícios (nunca o `.env` real):

```bash
docker build -f deploy/Dockerfile --target api -t teste-api .
docker build -f deploy/Dockerfile --target front --build-arg VITE_API_URL=https://api-teste.invalid -t teste-front .
docker build -f deploy/Dockerfile .            # tem que falhar no sem-estagio
```

- A `api` com um Postgres descartável e variáveis falsas: `/health` responde 200 e o contêiner fica `healthy`.
- Com `-e DOPPLER_TOKEN=dp.st.falso`, a `api` sai na hora com `Doppler Error: Invalid Auth token`.
- O `front` aberto no navegador sobe sem erro no console. `healthy` do nginx não prova a página.

## 4. Variáveis

**Nome novo** entra no mesmo commit em três lugares:
- `server/src/config/env.ts`, com Zod (nunca `process.env` direto);
- `.env.example`, só o nome;
- o bloco do Doppler da Application (`deploy/doppler/<config>.env.example`).

| O quê | Onde fica |
|---|---|
| Segredo e o que a `api` lê ao rodar | Doppler, `prd_api` |
| Valor igual em duas ou mais Applications | Doppler, raiz `prd` |
| `VITE_*` | Build-time Arguments do `front` |
| `PORT`, `NODE_ENV` | Na imagem |
| Aba Environment da Application | Só o `DOPPLER_TOKEN`. "Create Env File" desligado |

**Valores de produção da `api`:** `deploy/doppler/prd_api.env.example` é a fonte
única (fixos, `GERAR` e `PEDIR`). Fora dele, só o `VITE_API_URL` do build do
`front`: `https://api-<cliente>.letsup.cloud`.

- **Chamada entre Applications:** `http://<App Name>:3000`, com o App Name que
  aparece embaixo do título da Application. Nunca o domínio público.
- **Liga/desliga:** chave booleana sai de `z.enum(['true', 'false'])`, como a
  `S3_FORCE_PATH_STYLE`. Nunca `z.coerce.boolean()`, que lê o texto `"false"`
  como verdadeiro.
- **Rotina de fundo nova** (`@Cron`, worker) ganha uma chave de liga/desliga: sobe
  desligada e liga depois da conferência, sem disparar nada para fora antes.

## 5. Doppler

Projeto `<cliente>` na workplace **"UP Desenvolvedora"**, só com o ambiente
`prd`: a raiz `prd` e uma branch config `prd_<application>` por Application com
segredo em execução. Aqui é só a `prd_api`: o `front` em nginx não tem config. Com
uma Application só, tudo vai na `prd_api`, e a raiz fica vazia. Os blocos ficam
em `deploy/doppler/<config>.env.example`; o passo a passo, no `docs/projeto-novo.md`,
seção 1.

- **Claude, pelo MCP:** cria projeto e configs, apaga o `dev` e o `stg` que o
  Doppler cria (com confirmação), grava os Trusted IPs (com confirmação) e
  confere por nomes (`configs_list`, `secrets_names`). Nunca lê valor nem cria
  token.
- **Pessoa, pelo script:** `scripts/provisionar.ps1 -Cliente <cliente>` grava o
  bloco de cada config (pelo `scripts/enviar-envs-doppler.ps1`): gera os
  `GERAR`, pede os `PEDIR` sem eco e só grava o que falta (rodar de novo não
  troca segredo). Nenhum valor passa pelo chat nem pela tela. Mudança depois que
  o `0.0.0.0/0` sai: pelo painel.
- **Token:** um só de leitura por branch, `dokploy-<application>`, criado pelo
  `provisionar.ps1` e gravado na aba Environment da Application como
  `DOPPLER_TOKEN`.
- **Admin inicial:** `SEED_ADMIN_PASSWORD` com 12+ caracteres, senão a `api` não
  sobe. O seed só roda com o banco vazio; admin errado depois disso se corrige
  pelo pgAdmin (`docs/projeto-novo.md`, seção 2.5).
- **Trusted IPs:** `181.215.253.34/32` e `2804:7110:5100:10a:2c60:f5ff:fe00:71f2/128`
  em cada config, na criação. O `0.0.0.0/0` sai por último, depois dos valores,
  do token e da conferência: daí em diante, o MCP e o CLI da máquina do time
  recebem `403`, e mudança de valor é só pelo painel.
- **Numa branch config, nunca apague uma chave que a raiz também tem.** A branch
  não volta ao valor da raiz: ela fica sem a chave (`docs/03`,
  parede 128). Valor comum muda na raiz.
- **Token vazado:** revogue no Doppler e gere outro.
- **Schedule Job** chama o `com-segredos` depois do `timeout`:
  `flock -n /tmp/<job>.lock timeout <segundos> com-segredos <comando>`. O
  `docker exec` do Schedule Job não passa pelo `ENTRYPOINT`.

## 6. Dokploy

Pelo MCP do Dokploy, com confirmação por pacote nas ações críticas (deploy,
domínio, Schedule Job, variável de produção, Auto Deploy). Passo a passo:
`docs/projeto-novo.md`, seções 2 a 5.

- **Banco:** Postgres do Dokploy, `db`, imagem `postgres:18`, a mesma versão
  principal do `docker-compose.yml` e do CI. Criado pelo `provisionar.ps1`, da
  máquina da pessoa (a senha não passa pelo Claude). Depois:
  - os usuários `backup_ro` e `consulta`, só de leitura: também pelo
    `provisionar.ps1`, na Application temporária `usuarios-db` com o
    `scripts/criar-backup-ro-dokploy.sh`, apagada depois de rodar;
  - o cadastro no Databasus, pela pessoa: nome `<cliente>`, Storage `databases-r2`,
    criptografia ligada, diário às 06:00 UTC, retenção **"count" de 7**; e o
    primeiro backup conferido cifrado (`PGRSUS01`).
- **Bucket e chave:** pelo `provisionar.ps1` (que chama o
  `scripts/criar-bucket-rustfs.ps1`), da máquina do dev, **pela tailnet**
  (Tailscale conectado). Depois, o bucket entra
  no `MAPA_BUCKETS` dos Composes `backup-buckets` e `metricas` (`<cliente>=<cliente>`,
  com redeploy): bucket fora do mapa não tem backup. Upload direto do navegador
  (`PUT` assinado) exige a origem do front no `RUSTFS_CORS_ALLOWED_ORIGINS` do
  Compose `rustfs`.
- **Cada Application:**
  - criada com Auto Deploy desligado e 0 réplicas; o Auto Deploy (push da GitHub
    App) só liga depois do primeiro deploy conferido;
  - Build Type Dockerfile, `deploy/Dockerfile`, Docker Context Path `.` (digite
    o ponto: em branco, o Dokploy usa a pasta do Dockerfile), Docker Build Stage =
    nome da Application;
  - Watch Paths, **a mesma lista na `api` e no `front`**: `server/**`,
    `client/**`, `package.json`, `pnpm-lock.yaml`, `pnpm-workspace.yaml`,
    `.npmrc`, `deploy/Dockerfile`, `deploy/Dockerfile.dockerignore`,
    `deploy/nginx-spa.conf`. Todo deploy, inclusive o que só muda o front, sobe
    a `api` e roda o `ticket-sync`, que fecha os chamados concluídos e avisa os
    autores. Serviço novo (worker, cron) ganha a lista própria;
  - Domains com Container Port 3000, HTTPS e **Certificate None**: o certificado
    é o de origem do Cloudflare, já no Traefik (SSL Full strict). Na
    `letsup.cloud`, o curinga `*` já aponta para o servidor: nada a criar no DNS;
  - limite de memória em todas. Ponto de partida do Rubik: `db` 1 GiB, `api`
    640 MiB, `front` 512 MiB;
  - Swarm: `api` e `front` no padrão do Dokploy (`start-first`), worker e cron em
    `stop-first`.
- **Cron:** o `@Cron` interno (`ticket-cleanup`, às 04:00) fica no app. Cron que
  é processo próprio vira uma Application parada à espera (`sleep infinity`), com
  um Schedule Job. Estágio de worker e cron: `FROM api`, com `HEALTHCHECK NONE`.
- **Projeto e tag:** o projeto `<cliente>` leva a tag do dev responsável: é o
  filtro do painel "Uso por projeto" do Grafana.
- **Painéis** (Dokploy, Databasus, Grafana, pgAdmin, storage): só pela tailnet,
  em `https://up.tail2fa376.ts.net[:porta]`.

## 7. Antes de dizer "está no ar"

"Done" no deploy não basta. Confira (a "Conferência ao subir" do playbook;
`docs/projeto-novo.md`, seção 7):
- o log mostra o serviço no ar, e o contêiner fica `healthy`;
- `https://api-<cliente>.letsup.cloud/health` responde 200;
- o bundle do `front` (`/assets/index-*.js`) tem o `VITE_API_URL` certo;
- login **e** uma tela de dados abrem sem erro no console, inclusive no Safari
  (cookie entre `<cliente>.` e `api-<cliente>.`);
- upload e download de arquivo funcionam;
- o `provisionar.ps1` terminou com `Pronto`;
- o login aceita 5 senhas erradas por pessoa, não para todos (`licoes.md`, L9);
- cron: o processo 1 é `sleep infinity`, e o Schedule Job roda à mão;
- o primeiro backup do banco está no R2, cifrado.

Diga o que **não** conferiu.
