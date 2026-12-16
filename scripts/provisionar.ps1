<#
.SYNOPSIS
    Sobe a base de um projeto novo num comando só: banco, usuários de leitura, valores no Doppler,
    bucket e chave no storage, e o DOPPLER_TOKEN de cada Application.

.DESCRIPTION
    Roda da máquina do dev, com o Tailscale conectado, o CLI do Doppler com login (doppler login) e,
    já criados (docs/projeto-novo.md, seções 1.1, 2.1 e 2.3): o projeto e as configs no Doppler, e o
    projeto e as Applications no Dokploy. Pede sem eco a chave da API do Dokploy e a conta e a chave
    raiz do storage.

    Etapas, nesta ordem. Toda etapa pode rodar de novo: o que já existe fica como está.
      1. Banco: o Postgres "db" do Dokploy (<cliente>-db, banco e usuário <cliente_db>), com a senha
         gerada aqui, o limite de memória e o deploy. A senha não aparece: fica no Dokploy.
      2. Doppler: o scripts/enviar-envs-doppler.ps1, com a DATABASE_URL lida do banco e o
         S3_SECRET_ACCESS_KEY gerado aqui (ou o que o Doppler já tem). Ele mostra o plano e pergunta.
      3. Bucket e chave: o scripts/criar-bucket-rustfs.ps1, com o segredo que está no Doppler. O
         Doppler é gravado antes da chave: se a chave falhar, rodar de novo usa o mesmo segredo.
      4. backup_ro e consulta: a Application temporária usuarios-db (scripts/criar-backup-ro-dokploy.sh),
         criada, rodada e apagada. Só quando o banco nasce nesta rodada, ou com -Usuarios (senhas
         novas: o cadastro do Databasus tem de ser refeito). As duas senhas aparecem uma vez, no fim.
      5. Token: para cada config prd_<application> dos blocos, o token só de leitura
         dokploy-<application>, gravado como DOPPLER_TOKEN na aba Environment da Application. Só
         quando a aba está vazia: o script nunca regrava o que já está lá.

    Nenhum segredo aparece na tela nem vai para a linha de comando, fora as duas senhas do fim.
    O deploy das Applications não é daqui: é o passo seguinte do guia.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\scripts\provisionar.ps1 -Cliente loja-azul

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\scripts\provisionar.ps1 -Cliente loja-azul -Usuarios
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$')]
    [string] $Cliente,

    [ValidatePattern('^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$')]
    [string[]] $Buckets,

    [switch] $Usuarios,

    [string] $DokployUrl = 'https://up.tail2fa376.ts.net/api',

    [string] $RustfsEndpoint = 'https://up.tail2fa376.ts.net:9000',

    [string] $Imagem = 'postgres:18',

    [long] $MemoriaBanco = 1073741824,

    [string] $Pasta
)

$ErrorActionPreference = 'Stop'
# Chamado com -File, o PowerShell 5.1 deixa o $PSScriptRoot vazio no valor padrão do param().
if (-not $Pasta) { $Pasta = Join-Path (Split-Path $PSScriptRoot -Parent) 'deploy\doppler' }
$DokployUrl = $DokployUrl.TrimEnd('/')
if (-not $Buckets) { $Buckets = @($Cliente) }
$nomeBanco = $Cliente.Replace('-', '_')
$ESPERA_SEGUNDOS = 300
$MEMORIA_USUARIOS_DB = '134217728'
$SCRIPT_USUARIOS_DB = Join-Path $PSScriptRoot 'criar-backup-ro-dokploy.sh'
$MONTAGEM_USUARIOS_DB = '/scripts/criar-backup-ro-dokploy.sh'
# O Bun SQL lê o nome do banco como caminho quando ele é igual a uma pasta da raiz da imagem
# (docs/03, parede 135).
$PASTAS_DA_RAIZ = @('app', 'bin', 'boot', 'dev', 'etc', 'home', 'lib', 'media', 'mnt', 'opt', 'proc',
    'root', 'run', 'sbin', 'server', 'srv', 'sys', 'tmp', 'usr', 'var')

if ($PASTAS_DA_RAIZ -contains $nomeBanco) {
    throw "O banco não pode se chamar '$nomeBanco': é o nome de uma pasta da raiz da imagem."
}
if (-not (Get-Command doppler -ErrorAction SilentlyContinue)) {
    throw 'CLI do Doppler não encontrado. Instale (https://docs.doppler.com/docs/install-cli) e rode "doppler login".'
}
$versaoCurl = [regex]::Match((& curl.exe --version | Select-Object -First 1), '^curl (\d+\.\d+)')
if (-not $versaoCurl.Success -or [version]$versaoCurl.Groups[1].Value -lt [version]'8.3') {
    throw 'O script precisa do curl.exe 8.3 ou mais novo (curl.exe --version). Atualize o Windows ou instale o curl.'
}
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

# ---------------------------------------------------------------- utilidades

function Get-TextoSeguro([System.Security.SecureString] $seguro) {
    (New-Object System.Management.Automation.PSCredential('x', $seguro)).GetNetworkCredential().Password
}

function New-Senha {
    # Só letras e números: entra em URL e em KEY=valor sem escape.
    $alfabeto = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789'
    $gerador = [Security.Cryptography.RandomNumberGenerator]::Create()
    $byte = New-Object byte[] 1
    $senha = ''
    while ($senha.Length -lt 32) {
        $gerador.GetBytes($byte)
        if ($byte[0] -lt 248) { $senha += $alfabeto[$byte[0] % 62] }
    }
    $senha
}

function New-SegredoChave {
    # O mesmo formato do criar-bucket-rustfs.ps1: 20 bytes em hexadecimal.
    $bytes = New-Object byte[] 20
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    -join ($bytes | ForEach-Object { $_.ToString('x2') })
}

function Invoke-Dokploy {
    param(
        [Parameter(Mandatory = $true)] [string] $Rota,
        [hashtable] $Consulta,
        $Corpo
    )
    $url = "$DokployUrl/$Rota"
    if ($Consulta) {
        $url += '?' + (($Consulta.GetEnumerator() | ForEach-Object {
            [uri]::EscapeDataString($_.Key) + '=' + [uri]::EscapeDataString([string]$_.Value) }) -join '&')
    }
    $pedido = @{
        Uri = $url; Method = 'Get'; UseBasicParsing = $true; TimeoutSec = 60
        Headers = @{ 'x-api-key' = $script:chaveDokploy; Accept = 'application/json' }
    }
    if ($null -ne $Corpo) {
        $pedido.Method = 'Post'
        # Exatamente 'application/json': com '; charset=utf-8', a API do Dokploy ignora o corpo e responde
        # 400 com todos os campos undefined. O corpo continua indo em UTF-8.
        $pedido.ContentType = 'application/json'
        $pedido.Body = [Text.Encoding]::UTF8.GetBytes(($Corpo | ConvertTo-Json -Depth 10 -Compress))
    }
    try {
        $resposta = Invoke-WebRequest @pedido
    } catch {
        $codigo = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 0 }
        $detalhe = "$($_.ErrorDetails.Message)".Trim()
        if (-not $detalhe) { $detalhe = $_.Exception.Message }
        if ($detalhe.Length -gt 300) { $detalhe = $detalhe.Substring(0, 300) + '...' }
        if ($codigo -eq 401 -or $codigo -eq 403) {
            throw "Dokploy recusou a chave da API em $Rota (HTTP $codigo). Confira a chave (Dokploy, Profile, API/CLI)."
        }
        throw "Dokploy, ${Rota}: HTTP ${codigo}: $detalhe"
    }
    $texto = [Text.Encoding]::UTF8.GetString($resposta.RawContentStream.ToArray())
    if (-not $texto.Trim()) { return $null }
    try { $dados = $texto | ConvertFrom-Json } catch { return $texto }
    $campos = @($dados.PSObject.Properties.Name)
    if ($dados -is [pscustomobject] -and $campos -contains 'data' -and $campos.Count -le 3) { return $dados.data }
    $dados
}

function Get-Ambiente {
    foreach ($projeto in @(Invoke-Dokploy -Rota 'project.all')) {
        if ($projeto.name -ne $Cliente) { continue }
        foreach ($ambiente in @($projeto.environments)) {
            if ($ambiente.name -eq 'production') { return $ambiente }
        }
    }
    throw "Projeto '$Cliente' (ambiente production) não encontrado no Dokploy. Crie antes (docs/projeto-novo.md, seção 2.1)."
}

function Wait-Pronto([string] $rota, [hashtable] $consulta, [string] $descricao) {
    $limite = (Get-Date).AddSeconds($ESPERA_SEGUNDOS)
    while ((Get-Date) -lt $limite) {
        $estado = (Invoke-Dokploy -Rota $rota -Consulta $consulta).applicationStatus
        if ($estado -eq 'done') { return }
        if ($estado -eq 'error') { throw "${descricao}: o deploy terminou com erro (veja o log no painel)." }
        Start-Sleep -Seconds 5
    }
    throw "${descricao}: o deploy não terminou em $ESPERA_SEGUNDOS s."
}

function Invoke-DopplerCli {
    # Erro do doppler sai no stderr; com "Stop", ele viraria exceção antes da mensagem abaixo.
    param([Parameter(Mandatory = $true)] [string[]] $Argumentos, [Parameter(Mandatory = $true)] [string] $Acao)
    $ErrorActionPreference = 'Continue'
    $saida = & doppler @Argumentos 2>$null
    if ($LASTEXITCODE -ne 0) {
        throw "Doppler: falhou $Acao. Confira o login (doppler login), se o projeto e a config existem e se a sua máquina está nos Trusted IPs."
    }
    ($saida -join "`n")
}

function Get-NomesNaConfig([string] $config) {
    $json = Invoke-DopplerCli -Argumentos @('secrets', '--only-names', '--json', '--project', $Cliente, '--config', $config) -Acao "ao ler os nomes de $config"
    @(($json | ConvertFrom-Json).PSObject.Properties.Name)
}

function Get-EnvLinhas([string] $texto) {
    @("$texto" -split "`r?`n" | Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') })
}

# ---------------------------------------------------------------- blocos do Doppler

$blocos = @(Get-ChildItem -Path $Pasta -Filter '*.env.example' -File -ErrorAction SilentlyContinue)
if ($blocos.Count -eq 0) { throw "Nenhum bloco em $Pasta (esperado: <config>.env.example)." }
$configs = @($blocos | ForEach-Object { $_.Name -replace '\.env\.example$', '' })
$chavesPorConfig = @{}
foreach ($bloco in $blocos) {
    $config = $bloco.Name -replace '\.env\.example$', ''
    $chavesPorConfig[$config] = @([IO.File]::ReadAllLines($bloco.FullName) |
        Where-Object { $_ -match '^\s*([A-Z][A-Z0-9_]*)=' } | ForEach-Object { $Matches[1] })
}
$configsComBanco = @($configs | Where-Object { $chavesPorConfig[$_] -contains 'DATABASE_URL' })
$configsComChave = @($configs | Where-Object { $chavesPorConfig[$_] -contains 'S3_SECRET_ACCESS_KEY' })

# ---------------------------------------------------------------- credenciais e leitura

$script:chaveDokploy = Get-TextoSeguro (Read-Host 'Chave da API do Dokploy' -AsSecureString)
$contaRustfs = Read-Host 'Conta raiz do storage (RUSTFS_ACCESS_KEY)'
$credencialRustfs = New-Object System.Management.Automation.PSCredential($contaRustfs, (Read-Host 'Chave raiz do storage (RUSTFS_SECRET_KEY)' -AsSecureString))

$nomesPorConfig = @{}
foreach ($config in $configs) { $nomesPorConfig[$config] = Get-NomesNaConfig $config }

$ambiente = Get-Ambiente
if (@($ambiente.applications | Where-Object { $_.name -eq 'usuarios-db' }).Count -gt 0) {
    throw 'Ainda há uma Application usuarios-db no projeto, de uma rodada que não terminou (o Environment dela tem senhas). Apague no painel e rode de novo.'
}
$banco = @($ambiente.postgres | Where-Object { $_.name -eq 'db' }) | Select-Object -First 1
$bancoNasce = -not $banco
$rodarUsuarios = $bancoNasce -or $Usuarios

$tokens = @()
foreach ($config in @($configs | Where-Object { $_ -like 'prd_*' })) {
    $nomeApp = $config.Substring(4)
    $resumo = @($ambiente.applications | Where-Object { $_.name -eq $nomeApp }) | Select-Object -First 1
    $situacao = 'criar'
    $app = $null
    if (-not $resumo) {
        $situacao = 'sem Application'
    } else {
        $app = Invoke-Dokploy -Rota 'application.one' -Consulta @{ applicationId = $resumo.applicationId }
        $mascarados = @('env', 'buildArgs', 'buildSecrets' | Where-Object { $app.$_ -eq '[REDACTED]' })
        if ($mascarados) { throw "A API do Dokploy devolveu $($mascarados -join ', ') da $nomeApp mascarado: nada foi mexido." }
        $linhas = Get-EnvLinhas $app.env
        if (@($linhas | Where-Object { $_ -match '^\s*DOPPLER_TOKEN=' }).Count -gt 0) { $situacao = 'já tem' }
        elseif ($linhas.Count -gt 0) { $situacao = 'Environment com outras variáveis' }
    }
    $tokens += [pscustomobject]@{ Config = $config; App = $nomeApp; Situacao = $situacao; Dados = $app }
}

# ---------------------------------------------------------------- plano

Write-Host ''
Write-Host "Projeto $Cliente"
Write-Host '  1. Banco'
if ($bancoNasce) {
    Write-Host "     criar db ($Cliente-db, banco e usuário $nomeBanco, $Imagem, limite $([math]::Round($MemoriaBanco / 1MB)) MiB) e subir"
} else {
    Write-Host "     db já existe ($($banco.appName)): fica como está (sobe, se nunca subiu)"
}
Write-Host '  2. Doppler'
Write-Host "     o que falta em $($configs -join ', '): o plano aparece antes de gravar"
if ($configsComBanco.Count -gt 0) { Write-Host '     DATABASE_URL lida do banco' }
if ($configsComChave.Count -gt 0) { Write-Host '     S3_SECRET_ACCESS_KEY gerado aqui, se o Doppler ainda não tem' }
Write-Host '  3. Bucket e chave'
Write-Host "     bucket(s) $($Buckets -join ', ') e chave $Cliente em $RustfsEndpoint, criados se faltarem; a chave é testada com o segredo do Doppler"
Write-Host '  4. backup_ro e consulta'
if ($rodarUsuarios) {
    Write-Host '     usuarios-db criada, rodada e apagada; senhas novas, mostradas no fim'
} else {
    Write-Host '     pulado: o banco já existia (-Usuarios refaz, com senhas novas)'
}
Write-Host '  5. Tokens'
foreach ($t in $tokens) {
    $texto = switch ($t.Situacao) {
        'criar' { "criar dokploy-$($t.App) e gravar o DOPPLER_TOKEN na Application $($t.App)" }
        'já tem' { "a Application $($t.App) já tem DOPPLER_TOKEN: fica" }
        'sem Application' { "pulado: não há Application $($t.App) no projeto" }
        default { "pulado: a aba Environment da $($t.App) tem outras variáveis; o script não regrava" }
    }
    Write-Host "     $($t.Config): $texto"
}
Write-Host ''
if ((Read-Host -Prompt 'Seguir? (s/n)') -ne 's') {
    Write-Host 'Nada feito.'
    return
}

# ---------------------------------------------------------------- 1. banco

Write-Host ''
Write-Host '== 1. Banco'
if ($bancoNasce) {
    Invoke-Dokploy -Rota 'postgres.create' -Corpo ([ordered]@{
        name = 'db'; appName = "$Cliente-db"; databaseName = $nomeBanco; databaseUser = $nomeBanco
        databasePassword = (New-Senha); dockerImage = $Imagem; environmentId = $ambiente.environmentId
    }) | Out-Null
    $banco = @((Get-Ambiente).postgres | Where-Object { $_.name -eq 'db' }) | Select-Object -First 1
    if (-not $banco) { throw 'O banco db não apareceu no projeto depois de criado.' }
    Invoke-Dokploy -Rota 'postgres.update' -Corpo ([ordered]@{ postgresId = $banco.postgresId; memoryLimit = [string]$MemoriaBanco }) | Out-Null
    Write-Host '  db criado'
}
$consultaBanco = @{ postgresId = $banco.postgresId }
if ((Invoke-Dokploy -Rota 'postgres.one' -Consulta $consultaBanco).applicationStatus -ne 'done') {
    Invoke-Dokploy -Rota 'postgres.deploy' -Corpo @{ postgresId = $banco.postgresId } | Out-Null
    Wait-Pronto 'postgres.one' $consultaBanco 'db'
}
$banco = Invoke-Dokploy -Rota 'postgres.one' -Consulta $consultaBanco
if ($banco.databasePassword -in @($null, '', '[REDACTED]')) { throw 'O Dokploy não devolveu a senha do banco: a DATABASE_URL não tem como ser montada.' }
$urlBanco = "postgresql://$($banco.databaseUser):$([uri]::EscapeDataString($banco.databasePassword))@$($banco.appName):5432/$($banco.databaseName)"
Write-Host "  db no ar ($($banco.appName))"

# ---------------------------------------------------------------- 2. Doppler

Write-Host ''
Write-Host '== 2. Doppler'
$valores = @{}
if ($configsComBanco.Count -gt 0) { $valores['DATABASE_URL'] = $urlBanco }
$origemChave = @($configsComChave | Where-Object { $nomesPorConfig[$_] -contains 'S3_SECRET_ACCESS_KEY' }) | Select-Object -First 1
if ($origemChave) {
    $valores['S3_SECRET_ACCESS_KEY'] = Invoke-DopplerCli -Argumentos @('secrets', 'get', 'S3_SECRET_ACCESS_KEY', '--plain', '--project', $Cliente, '--config', $origemChave) -Acao "ao ler o S3_SECRET_ACCESS_KEY de $origemChave"
} elseif ($configsComChave.Count -gt 0) {
    $valores['S3_SECRET_ACCESS_KEY'] = New-SegredoChave
}
& (Join-Path $PSScriptRoot 'enviar-envs-doppler.ps1') -Cliente $Cliente -Valores $valores -Pasta $Pasta
foreach ($config in $configs) {
    $agora = Get-NomesNaConfig $config
    $faltam = @($chavesPorConfig[$config] | Where-Object { $agora -notcontains $_ })
    if ($faltam.Count -gt 0) { throw "O Doppler não foi gravado ($config sem $($faltam -join ', ')). O banco fica; rode de novo para seguir." }
}

# ---------------------------------------------------------------- 3. bucket e chave

Write-Host ''
Write-Host '== 3. Bucket e chave'
if ($valores.ContainsKey('S3_SECRET_ACCESS_KEY')) {
    $segredoChave = ConvertTo-SecureString $valores['S3_SECRET_ACCESS_KEY'] -AsPlainText -Force
    & (Join-Path $PSScriptRoot 'criar-bucket-rustfs.ps1') -Cliente $Cliente -Buckets $Buckets -Endpoint $RustfsEndpoint -Credencial $credencialRustfs -SegredoChave $segredoChave
} else {
    Write-Host '  pulado: nenhum bloco pede S3_SECRET_ACCESS_KEY'
}
$valores = $null

# ---------------------------------------------------------------- 4. backup_ro e consulta

Write-Host ''
Write-Host '== 4. backup_ro e consulta'
$senhaRo = $null
$senhaConsulta = $null
if (-not $rodarUsuarios) {
    Write-Host '  pulado: o banco já existia (-Usuarios refaz, com senhas novas)'
} else {
    $senhaRo = New-Senha
    $senhaConsulta = New-Senha
    Invoke-Dokploy -Rota 'application.create' -Corpo ([ordered]@{
        name = 'usuarios-db'; appName = "$Cliente-usuarios-db"; environmentId = $ambiente.environmentId
        sourceType = 'docker'; description = 'backup_ro e consulta (scripts/provisionar.ps1); apagada ao fim'
    }) | Out-Null
    $idUsuarios = (@((Get-Ambiente).applications | Where-Object { $_.name -eq 'usuarios-db' }) | Select-Object -First 1).applicationId
    if (-not $idUsuarios) { throw 'A usuarios-db não apareceu no projeto depois de criada.' }
    try {
        Invoke-Dokploy -Rota 'application.update' -Corpo ([ordered]@{
            applicationId = $idUsuarios; autoDeploy = $false; memoryLimit = $MEMORIA_USUARIOS_DB
            command = 'sh'; args = @($MONTAGEM_USUARIOS_DB); restartPolicySwarm = @{ Condition = 'none' }
        }) | Out-Null
        Invoke-Dokploy -Rota 'application.saveDockerProvider' -Corpo ([ordered]@{
            applicationId = $idUsuarios; dockerImage = $Imagem; username = $null; password = $null; registryUrl = $null
        }) | Out-Null
        # O checkout no Windows pode trazer CRLF, e o sh do contêiner não aceita.
        $conteudo = [IO.File]::ReadAllText($SCRIPT_USUARIOS_DB, [Text.Encoding]::UTF8).Replace("`r`n", "`n")
        Invoke-Dokploy -Rota 'mounts.create' -Corpo ([ordered]@{
            type = 'file'; mountPath = $MONTAGEM_USUARIOS_DB; filePath = 'criar-backup-ro-dokploy.sh'
            content = $conteudo; serviceId = $idUsuarios; serviceType = 'application'
        }) | Out-Null
        $variaveis = "BACKUP_RO_SENHA=$senhaRo`nCONSULTA_SENHA=$senhaConsulta`nBANCO_1=$urlBanco"
        Invoke-Dokploy -Rota 'application.saveEnvironment' -Corpo ([ordered]@{
            applicationId = $idUsuarios; env = $variaveis; buildArgs = $null; buildSecrets = $null; createEnvFile = $false
        }) | Out-Null
        $variaveis = $null
        Invoke-Dokploy -Rota 'application.deploy' -Corpo @{ applicationId = $idUsuarios } | Out-Null
        $limite = (Get-Date).AddSeconds($ESPERA_SEGUNDOS)
        while ($true) {
            $log = ''
            try {
                $dados = Invoke-Dokploy -Rota 'application.readLogs' -Consulta @{ applicationId = $idUsuarios; tail = 200; since = 'all' }
                $log = if ($dados -is [string]) { $dados } else { @($dados) -join "`n" }
            } catch {
                Write-Verbose "log ainda indisponível: $($_.Exception.Message)"
            }
            $fim = [regex]::Match($log, '== FIM: (\d+) banco\(s\) ok, (\d+) falha\(s\) ==')
            if ($fim.Success) { break }
            if ((Get-Date) -gt $limite) { throw "A usuarios-db não terminou em $ESPERA_SEGUNDOS s (sem o '== FIM' no log)." }
            Start-Sleep -Seconds 5
        }
        $log -split "`n" | Where-Object { $_ -match '\[(ok|FALHA)\] |== FIM:' } | ForEach-Object { Write-Host "  $($_.Trim())" }
        if ([int]$fim.Groups[2].Value -ne 0 -or [int]$fim.Groups[1].Value -ne 1) {
            throw 'A usuarios-db terminou com falha. Rode de novo com -Usuarios (senhas novas).'
        }
    } finally {
        try {
            Invoke-Dokploy -Rota 'application.delete' -Corpo @{ applicationId = $idUsuarios } | Out-Null
            Write-Host '  usuarios-db apagada'
        } catch {
            Write-Warning "A usuarios-db NÃO foi apagada ($($_.Exception.Message)). Apague no painel agora: o Environment dela tem senhas."
        }
    }
}

# ---------------------------------------------------------------- 5. tokens

Write-Host ''
Write-Host '== 5. Tokens'
foreach ($t in $tokens) {
    if ($t.Situacao -ne 'criar') { Write-Host "  $($t.Config): $($t.Situacao), pulado"; continue }
    $nomeToken = "dokploy-$($t.App)"
    # O ConvertFrom-Json do PowerShell 5.1 entrega a lista inteira como um item só: guardar antes de filtrar.
    $lista = Invoke-DopplerCli -Argumentos @('configs', 'tokens', '--project', $Cliente, '--config', $t.Config, '--json') -Acao "ao listar os tokens de $($t.Config)" | ConvertFrom-Json
    $antigos = @($lista | Where-Object { $_.name -eq $nomeToken })
    $criado = Invoke-DopplerCli -Argumentos @('configs', 'tokens', 'create', '--name', $nomeToken, '--access', 'read', '--project', $Cliente, '--config', $t.Config, '--json') -Acao "ao criar o token $nomeToken" | ConvertFrom-Json
    if (-not $criado.token) { throw "O Doppler não devolveu a chave do token $nomeToken." }
    try {
        Invoke-Dokploy -Rota 'application.saveEnvironment' -Corpo ([ordered]@{
            applicationId = $t.Dados.applicationId; env = "DOPPLER_TOKEN=$($criado.token)"; buildArgs = $t.Dados.buildArgs
            buildSecrets = $t.Dados.buildSecrets; createEnvFile = $false
        }) | Out-Null
    } catch {
        throw "$($_.Exception.Message). O token $nomeToken foi criado e não está em uso: revogue com doppler configs tokens revoke --slug $($criado.slug) --project $Cliente --config $($t.Config)"
    }
    $criado = $null
    Write-Host "  $($t.Config): token $nomeToken gravado na Application $($t.App)"
    foreach ($antigo in $antigos) {
        Write-Warning "Havia outro token $nomeToken, sem uso no Dokploy. Revogue: doppler configs tokens revoke --slug $($antigo.slug) --project $Cliente --config $($t.Config)"
    }
}

# ---------------------------------------------------------------- fim

Write-Host ''
Write-Host "Pronto. Próximo passo: domínios e primeiro deploy (docs/projeto-novo.md, seção 2.4)."
if ($senhaRo) {
    Write-Host ''
    Write-Host ('=' * 78)
    Write-Host 'SENHAS DESTA RODADA. Só aparecem aqui: leve ao cofre agora. NÃO cole este bloco no chat'
    Write-Host 'nem em arquivo do repositório.'
    Write-Host ''
    Write-Host "Databasus (Databases, novo, PostgreSQL): cadastro '$Cliente', Storage databases-r2,"
    Write-Host 'criptografia ligada, diário às 06:00 UTC, retenção "count" de 7.'
    Write-Host "  Host             $($banco.appName)"
    Write-Host '  Porta            5432'
    Write-Host '  Nome de usuário  backup_ro'
    Write-Host "  Senha            $senhaRo"
    Write-Host "  Nome do BD       $($banco.databaseName)"
    Write-Host '  Modo SSL         Desativado'
    Write-Host ''
    Write-Host "Só no cofre: usuário consulta, senha $senhaConsulta (mesmo host e banco; pgAdmin)."
    Write-Host ('=' * 78)
}
