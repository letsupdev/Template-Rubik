# Deploy — Dokploy + Doppler

Projeto que nasce deste template sobe no **Dokploy** da letsup, com os segredos no
**Doppler**: o mesmo desenho dos projetos migrados do Railway. O detalhe de cada
passo mora no repositório central da migração (`migracao-dokploy`); esta rule é o
que não pode faltar.

| Assunto | No repositório central |
|---|---|
| Guia do dev (Dockerfile, variáveis, tipos de serviço, problemas) | `docs/guia.md` |
| Nomes | `docs/01-arquitetura.md`, seção 5 |
| Doppler (MCP, estrutura, passo a passo, pegadinhas) | `docs/14-doppler.md` |
| Configurar no Dokploy e conferir a subida | `docs/02-playbook.md`, Fase 2 e "Conferência ao subir" |
| Problemas já vividos, com a solução | `docs/03-railway-para-dokploy.md`, seção 9 (paredes) |

**Railway não entra.** `server/railway.json`, `client/railway.json` e os
Dockerfiles de `server/` e `client/` são herança do template. O deploy é só pelo
`deploy/Dockerfile`. O `docs/deploy-dokploy.md` deste repositório é a ficha do
próprio Rubik: o projeto derivado escreve a dele (seção 8).

## 1. Quem faz o quê

| Quem | Faz | Nunca |
|---|---|---|
| Claude | Código, `deploy/Dockerfile`, `.env.example`, os blocos do Doppler; pelo MCP do Doppler, cria projeto, ambiente e configs e grava só blocos **sem segredo** em config vazia; confere nomes (`configs_list`, `secrets_names`) | Ler valor de segredo sem a pessoa aprovar **cada** chamada; criar service token; gravar valor real; executar contra produção (Dokploy, DNS, banco, bucket, `git push`) sem a pessoa pedir. Escreve os passos, e a pessoa executa |
| Pessoa | Valores reais no painel do Doppler, tokens, Applications, DNS, deploy | Colar segredo ou token no chat ou em commit |

O MCP do Dokploy só é usado onde a pessoa autorizar (`docs/13-mcp-dokploy.md`).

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
- o bloco do Doppler (seção 5).

| O quê | Onde fica |
|---|---|
| Segredo e o que a `api` lê ao rodar | Doppler, `prd_api` |
| Valor igual em duas ou mais Applications | Doppler, raiz `prd` |
| `VITE_*` | Build-time Arguments do `front` |
| `PORT`, `NODE_ENV` | Na imagem |
| Aba Environment da Application | Só o `DOPPLER_TOKEN`. "Create Env File" desligado |

Valores deste template em produção:

| Variável | Valor |
|---|---|
| `DATABASE_URL` | Internal Connection URL do `db` no Dokploy, nunca um endereço público |
| `BETTER_AUTH_URL` | `https://api-<cliente>.letsup.cloud` |
| `CORS_ORIGIN` | `https://<cliente>.letsup.cloud` |
| `BETTER_AUTH_SECRET`, `INTEGRATION_API_KEY` | Gerados (`openssl rand -hex 32`), um por projeto. Nunca o valor de exemplo |
| `S3_ENDPOINT`, `S3_REGION`, `S3_FORCE_PATH_STYLE` | `https://s3.letsup.cloud`, `us-east-1`, `true` |
| `S3_BUCKET`, `S3_ACCESS_KEY_ID` | `<cliente>` |
| `S3_SECRET_ACCESS_KEY` | O que o script do bucket mostra (seção 6) |
| `TICKET_WEBHOOK_URL` | Vazio desliga a central de chamados; preencha só quando o projeto usar |
| `SEED_ADMIN_EMAIL`, `SEED_ADMIN_PASSWORD` | Só na primeira subida, com banco vazio. Depois, `""` |
| `VITE_API_URL` (build do `front`) | `https://api-<cliente>.letsup.cloud` |

- **Chamada entre Applications:** `http://<App Name>:3000`, com o App Name que
  aparece embaixo do título da Application. Nunca o domínio público.
- **Liga/desliga:** chave booleana sai de `z.enum(['true', 'false'])`, como a
  `S3_FORCE_PATH_STYLE`. Nunca `z.coerce.boolean()`, que lê o texto `"false"`
  como verdadeiro.
- **Rotina de fundo nova** (`@Cron`, worker) ganha uma chave de liga/desliga, para
  um ensaio com dados reais não disparar nada para fora.

## 5. Doppler

Projeto `<cliente>` na workplace **"UP Desenvolvedora"**, só com o ambiente
`prd`: a raiz `prd` e uma branch config `prd_<application>` por Application com
segredo em execução. Aqui é só a `prd_api`: o `front` em nginx não tem config. Com
uma Application só, tudo vai na `prd_api`, e a raiz fica vazia.

1. **Claude, pelo MCP:** `projects_create`; `environments_list`. O Doppler cria
   `dev` e `stg`, que o Claude apaga com a confirmação da pessoa. Depois,
   `configs_create` de cada branch e `configs_list` para conferir.
2. **Claude:** escreve o bloco de Import de cada config. Segredo e tudo o que
   aponta para fora vão como `TROCAR`; valor da infra (seção 4), preenchido;
   integração de saída, vazia. O arquivo fica no repositório central, em
   `docs/doppler/<cliente>.md`, com uma linha na tabela da seção 3 do
   `docs/14-doppler.md`.
3. **Pessoa, no painel:** Import da raiz primeiro e depois de cada branch. Em
   seguida, troca todo `TROCAR` pelo valor real. **Nenhum `TROCAR` chega ao
   deploy:** o app lê `TROCAR` como valor, então uma integração com `TROCAR` no
   token acha que está ligada, e uma URL com `TROCAR` derruba o boot.
4. **Pessoa, o token:** um só de leitura por branch, chamado `dokploy-<application>`,
   colado na aba Environment da Application como `DOPPLER_TOKEN`. Há dois
   caminhos:
   - pelo painel do Doppler: Access → Service Tokens → Generate, acesso Read;
   - pelo `scripts/doppler-migracao.py tokens --projeto <cliente> --aplicar --deploy`
     do repositório central. Ele precisa de uma entrada no `docs/doppler/mapa.json`,
     sem `rascunho`, e recusa config que ainda tenha `TROCAR`.
5. **Trusted IPs:** o IP do servidor de produção em cada config (o Claude aplica
   pelo MCP, com a confirmação da pessoa) e a retirada do `0.0.0.0/0`.

- **Numa branch config, nunca apague uma chave que a raiz também tem.** A branch
  não volta ao valor da raiz: ela fica sem a chave (`docs/03-railway-para-dokploy.md`,
  parede 128). Valor comum muda na raiz.
- **Token vazado:** revogue no Doppler e gere outro.
- **Schedule Job** chama o `com-segredos` depois do `timeout`:
  `flock -n /tmp/<job>.lock timeout <segundos> com-segredos <comando>`. O
  `docker exec` do Schedule Job não passa pelo `ENTRYPOINT`.

## 6. Dokploy (a pessoa executa)

O passo a passo está na Fase 2 do `docs/02-playbook.md`.

- **Banco:** Postgres do Dokploy, `db`, na mesma versão principal do
  `docker-compose.yml` (paridade dev/prod), com senha forte. Depois, criar:
  - o usuário `consulta`, só de leitura;
  - o usuário `backup_ro` e o cadastro no Databasus, diário às 06:00 UTC, com 90
    dias de retenção e criptografia ligada (`docs/08-infra.md`, seção 3.2).
- **Bucket e chave:** `scripts/criar-bucket-rustfs.ps1 -Cliente <cliente>`, do
  repositório central, rodado na máquina do dev, a partir do IP liberado. O backup
  noturno dos buckets pega o bucket novo sozinho.
- **Cada Application:**
  - Build Type Dockerfile, `deploy/Dockerfile`, Docker Context Path `.` (digite
    o ponto: em branco, o Dokploy usa a pasta do Dockerfile), Docker Build Stage =
    nome da Application;
  - Watch Paths, **a mesma lista na `api` e no `front`**: `server/**`,
    `client/**`, `package.json`, `pnpm-lock.yaml`, `pnpm-workspace.yaml`,
    `.npmrc`, `deploy/Dockerfile`, `deploy/Dockerfile.dockerignore`,
    `deploy/nginx-spa.conf`. Todo deploy, inclusive o que só muda o front, sobe
    a `api` e roda o `ticket-sync`, que fecha os chamados concluídos e avisa os
    autores. Serviço novo (worker, cron) ganha a lista própria;
  - Domains com Container Port 3000, DNS no Cloudflare com proxy e o certificado
    de origem do Cloudflare (SSL Full strict);
  - limite de memória em todas. Ponto de partida do Rubik: `api` 640 MiB, `front`
    512 MiB;
  - Swarm: `api` e `front` no padrão do Dokploy (`start-first`), worker e cron em
    `stop-first`.
- **Cron:** o `@Cron` interno (`ticket-cleanup`, às 04:00) fica no app. Cron que
  é processo próprio vira uma Application parada à espera (`sleep infinity`), com
  um Schedule Job.
- **Painéis** (Dokploy, storage, pgAdmin, Databasus): só por túnel SSH.

## 7. Antes de dizer "está no ar"

"Done" no deploy não basta. Confira (a "Conferência ao subir" do playbook):
- o log mostra o serviço no ar, e o contêiner fica `healthy`;
- `https://api-<cliente>.letsup.cloud/health` responde 200;
- o bundle do `front` (`/assets/index-*.js`) tem o `VITE_API_URL` certo;
- login **e** uma tela de dados abrem sem erro no console, inclusive no Safari
  (cookie entre `<cliente>.` e `api-<cliente>.`);
- upload e download de arquivo funcionam;
- nenhum `TROCAR` sobrou nas configs (conferência por nomes);
- cron: o processo 1 é `sleep infinity`, e o Schedule Job roda à mão.

Diga o que **não** conferiu.

## 8. Ficha

O projeto derivado escreve o `docs/deploy-dokploy.md` dele, a partir do
`templates/ficha-deploy.md` do repositório central. A ficha registra serviços,
variáveis (só nomes), Doppler, domínios, banco, bucket e o que foi conferido. O
`docs/deploy-dokploy.md` herdado do template é o do Rubik: substitua, não edite.
