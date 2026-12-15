<#
.SYNOPSIS
    Cria o bucket, a política e a chave de um cliente no RustFS, pela API de administração, sem SSH.

.DESCRIPTION
    CÓPIA ADAPTADA. A fonte da verdade é o repositório central letsupdev/migracao-dokploy,
    scripts/criar-bucket-rustfs.ps1 (commit ed7fabd, 14/12/2026). Mudança de lógica vai primeiro lá
    e depois é copiada para cá. Aqui mudam só este parágrafo, o seguinte, a mensagem final (sem as
    ferramentas de migração do central) e o parâmetro -SegredoChave, que é do scripts/provisionar.ps1.
    Os caminhos docs/... abaixo são do repositório central; o passo a passo do projeto novo está em
    docs/projeto-novo.md deste repositório.

    Roda da máquina do dev (Windows PowerShell 5.1 ou PowerShell 7), só com o curl.exe 8.3+ do Windows.
    A API de administração fica bloqueada na internet pelo WAF do Cloudflare (docs/10-servidor.md, passo 6):
    o padrão é o endereço da tailnet (https://up.tail2fa376.ts.net:9000): rode com o Tailscale conectado
    (docs/08-infra.md, seção 4).

    Quem roda é o scripts/provisionar.ps1, com -SegredoChave: o segredo já gravado no Doppler
    (S3_SECRET_ACCESS_KEY). Ele vira o segredo da chave, se ela ainda não existir, e o autoteste roda
    sempre com ele, o que prova que o Doppler abre a chave. Nesse modo, o segredo não aparece.
    Sozinho, sem -SegredoChave, o script gera o segredo e o mostra uma vez.

    Pode rodar de novo sem efeito colateral:
      - bucket que já existe fica como está;
      - a política <cliente> é regravada com os buckets informados;
      - a chave <cliente> só é criada se não existir. O segredo de uma chave existente nunca muda.

    Autoteste, só quando a chave é criada: com a chave nova, grava, lê e apaga um arquivo em cada
    bucket, e confere que ela é recusada na API de administração e ao criar outro bucket.

    A chave raiz é pedida sem eco e chega ao curl por uma variável de ambiente que só existe
    durante cada chamada: não fica em disco, no histórico nem na linha de comando.
    O segredo de uma chave nova aparece uma vez e vai para a área de transferência.

.EXAMPLE
    .\scripts\criar-bucket-rustfs.ps1 -Cliente rubik

.EXAMPLE
    .\scripts\criar-bucket-rustfs.ps1 -Cliente carvalle -Buckets carvalle,carvalle-midia

.EXAMPLE
    .\scripts\criar-bucket-rustfs.ps1 -Cliente rubik -Endpoint https://up.tail2fa376.ts.net:9000
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$')]
    [string] $Cliente,

    [ValidatePattern('^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$')]
    [string[]] $Buckets,

    [string] $Endpoint = 'https://up.tail2fa376.ts.net:9000',

    [System.Management.Automation.PSCredential] $Credencial,

    [System.Security.SecureString] $SegredoChave
)

$ErrorActionPreference = 'Stop'
$NOMES_RESERVADOS = @('rustfs', 'minio')

if (-not $Buckets) { $Buckets = @($Cliente) }
$Buckets = @($Buckets | Select-Object -Unique)
$Endpoint = $Endpoint.TrimEnd('/')

foreach ($nome in @($Cliente) + $Buckets) {
    if ($NOMES_RESERVADOS -contains $nome) {
        throw "O nome '$nome' é reservado: os caminhos /$nome/ são da administração do RustFS e ficam bloqueados no WAF."
    }
}

$versaoCurl = [regex]::Match((& curl.exe --version | Select-Object -First 1), '^curl (\d+\.\d+)')
if (-not $versaoCurl.Success -or [version]$versaoCurl.Groups[1].Value -lt [version]'8.3') {
    throw 'O script precisa do curl.exe 8.3 ou mais novo (curl.exe --version). Atualize o Windows ou instale o curl.'
}

if (-not $Credencial) {
    $conta = Read-Host 'Conta raiz do RustFS (RUSTFS_ACCESS_KEY)'
    $chave = Read-Host 'Chave raiz do RustFS (RUSTFS_SECRET_KEY)' -AsSecureString
    $Credencial = New-Object System.Management.Automation.PSCredential($conta, $chave)
}
$contaRaiz = $Credencial.UserName
if ($contaRaiz -eq $Cliente) {
    throw "A chave do cliente não pode ter o mesmo nome da conta raiz ('$contaRaiz')."
}

function Invoke-Rustfs {
    param(
        [Parameter(Mandatory = $true)] [string] $Metodo,
        [Parameter(Mandatory = $true)] [string] $Caminho,
        [string] $Corpo,
        [string] $Conta = $contaRaiz,
        [string] $Segredo = $Credencial.GetNetworkCredential().Password
    )
    $argumentos = @(
        '-s', '-S', '--max-time', '30',
        '--variable', '%RUSTFS_CURL_USUARIO', '--expand-user', '{{RUSTFS_CURL_USUARIO}}',
        '--aws-sigv4', 'aws:amz:us-east-1:s3', '-X', $Metodo, '-H', 'Content-Type: application/json',
        '-w', "`n%{http_code}"
    )
    $env:RUSTFS_CURL_USUARIO = $Conta + ':' + $Segredo
    if ($Corpo) {
        $env:RUSTFS_CURL_CORPO = $Corpo
        $argumentos += '--variable', '%RUSTFS_CURL_CORPO', '--expand-data-binary', '{{RUSTFS_CURL_CORPO}}'
    }

    $ErrorActionPreference = 'Continue'
    try {
        $saida = & curl.exe @argumentos "$Endpoint$Caminho"
    } finally {
        Remove-Item Env:RUSTFS_CURL_USUARIO
        if (Test-Path Env:RUSTFS_CURL_CORPO) { Remove-Item Env:RUSTFS_CURL_CORPO }
    }
    if ($LASTEXITCODE -ne 0) {
        throw "Sem resposta de $Endpoint (curl saiu com $LASTEXITCODE; o erro está logo acima)."
    }
    $texto = ($saida | Out-String).TrimEnd()
    $quebra = $texto.LastIndexOf("`n")
    [pscustomobject]@{
        Codigo = [int]$texto.Substring($quebra + 1)
        Corpo  = $texto.Substring(0, [Math]::Max($quebra, 0)).Trim()
    }
}

function Assert-Resposta($resposta, [string] $acao) {
    if ($resposta.Codigo -eq 200) { return }
    if ($resposta.Corpo -match 'cloudflare') {
        throw "$acao foi bloqueado pelo Cloudflare (HTTP $($resposta.Codigo)). Confira se o seu IP está liberado na regra do WAF da API de administração."
    }
    if ($resposta.Codigo -eq 403) {
        throw "$acao foi recusado (HTTP 403). Confira a conta e a chave raiz. Resposta: $($resposta.Corpo)"
    }
    throw "$acao falhou (HTTP $($resposta.Codigo)). Resposta: $($resposta.Corpo)"
}

function Test-ChaveCliente([string] $segredo) {
    $falhas = @()
    $arquivo = '_autoteste-criar-bucket.txt'
    foreach ($bucket in $Buckets) {
        $caminho = "/$bucket/$arquivo"
        $gravou = Invoke-Rustfs -Metodo PUT -Caminho $caminho -Corpo 'ok' -Conta $Cliente -Segredo $segredo
        if ($gravou.Codigo -ne 200) { $falhas += "gravar em '$bucket' deu HTTP $($gravou.Codigo)"; continue }
        $leu = Invoke-Rustfs -Metodo GET -Caminho $caminho -Conta $Cliente -Segredo $segredo
        if ($leu.Codigo -ne 200 -or $leu.Corpo -ne 'ok') { $falhas += "ler em '$bucket' deu HTTP $($leu.Codigo)" }
        $apagou = Invoke-Rustfs -Metodo DELETE -Caminho $caminho -Conta $Cliente -Segredo $segredo
        if ($apagou.Codigo -ne 204) { $falhas += "apagar '$arquivo' em '$bucket' deu HTTP $($apagou.Codigo); apague-o no console" }
    }
    $admin = Invoke-Rustfs -Metodo GET -Caminho '/rustfs/admin/v3/list-users' -Conta $Cliente -Segredo $segredo
    if ($admin.Codigo -ne 403) { $falhas += "a chave do cliente usou a API de administração (HTTP $($admin.Codigo))" }
    $criou = Invoke-Rustfs -Metodo PUT -Caminho '/autoteste-bucket-negado' -Conta $Cliente -Segredo $segredo
    if ($criou.Codigo -ne 403) { $falhas += "a chave do cliente criou um bucket fora dos dela (HTTP $($criou.Codigo)); apague 'autoteste-bucket-negado' no console" }
    $falhas
}

$info = Invoke-Rustfs -Metodo GET -Caminho "/rustfs/admin/v3/user-info?accessKey=$Cliente"
$chaveExiste = $info.Codigo -eq 200
if (-not $chaveExiste -and -not ($info.Codigo -eq 404 -and $info.Corpo -match 'NoSuchResource')) {
    Assert-Resposta $info "A consulta da chave '$Cliente'"
}

foreach ($bucket in $Buckets) {
    $resposta = Invoke-Rustfs -Metodo PUT -Caminho "/$bucket"
    if ($resposta.Codigo -eq 409 -and $resposta.Corpo -match 'BucketAlreadyOwnedByYou') { continue }
    Assert-Resposta $resposta "A criação do bucket '$bucket'"
}

$recursos = @()
foreach ($bucket in $Buckets) { $recursos += "arn:aws:s3:::$bucket", "arn:aws:s3:::$bucket/*" }
$politica = [ordered]@{
    Version   = '2012-10-17'
    Statement = @([ordered]@{ Effect = 'Allow'; Action = @('s3:*'); Resource = $recursos })
} | ConvertTo-Json -Depth 5 -Compress
Assert-Resposta (Invoke-Rustfs -Metodo PUT -Caminho "/rustfs/admin/v3/add-canned-policy?name=$Cliente" -Corpo $politica) "A gravação da política '$Cliente'"

$segredoInformado = $null
if ($SegredoChave) {
    $segredoInformado = (New-Object System.Management.Automation.PSCredential('chave', $SegredoChave)).GetNetworkCredential().Password
}

$segredoNovo = $null
if (-not $chaveExiste) {
    if ($segredoInformado) {
        $segredoNovo = $segredoInformado
    } else {
        $bytes = New-Object byte[] 20
        [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
        $segredoNovo = -join ($bytes | ForEach-Object { $_.ToString('x2') })
    }
    $usuario = [ordered]@{ secretKey = $segredoNovo; status = 'enabled' } | ConvertTo-Json -Compress
    Assert-Resposta (Invoke-Rustfs -Metodo PUT -Caminho "/rustfs/admin/v3/add-user?accessKey=$Cliente" -Corpo $usuario) "A criação da chave '$Cliente'"
}

Assert-Resposta (Invoke-Rustfs -Metodo PUT -Caminho "/rustfs/admin/v3/set-user-or-group-policy?policyName=$Cliente&userOrGroup=$Cliente&isGroup=false") "A associação da política à chave '$Cliente'"

$conferencia = Invoke-Rustfs -Metodo GET -Caminho "/rustfs/admin/v3/user-info?accessKey=$Cliente"
Assert-Resposta $conferencia "A conferência da chave '$Cliente'"
$estado = $conferencia.Corpo | ConvertFrom-Json
if ($estado.policyName -ne $Cliente -or $estado.status -ne 'enabled') {
    throw "A chave '$Cliente' ficou com a política '$($estado.policyName)' e o status '$($estado.status)'. Esperado: '$Cliente' e 'enabled'."
}

$falhas = @()
if ($segredoInformado) { $falhas = @(Test-ChaveCliente $segredoInformado) }
elseif ($segredoNovo) { $falhas = @(Test-ChaveCliente $segredoNovo) }

Write-Host ''
Write-Host "Pronto em $Endpoint"
Write-Host "  Buckets:              $($Buckets -join ', ')"
Write-Host "  S3_ACCESS_KEY_ID:     $Cliente"
if ($segredoInformado) {
    $origem = if ($segredoNovo) { 'chave criada agora' } else { 'a chave já existia' }
    Write-Host "  S3_SECRET_ACCESS_KEY: o do Doppler ($origem)"
    if ($falhas.Count -gt 0) {
        throw "Autoteste da chave com o segredo do Doppler falhou: $($falhas -join '; '). Se a chave já existia, ela foi criada com outro segredo: apague a chave '$Cliente' no console do RustFS (pela tailnet) e rode de novo."
    }
    Write-Host 'Autoteste com o segredo do Doppler: ok. Grava, lê e apaga nos buckets dela; recusada na administração e ao criar bucket.'
} elseif ($segredoNovo) {
    Set-Clipboard -Value $segredoNovo
    Write-Host "  S3_SECRET_ACCESS_KEY: $segredoNovo"
    Write-Host ''
    Write-Host 'Chave nova. O segredo acima já está na área de transferência e não aparece de novo:'
    Write-Host 'guarde no cofre; o scripts/enviar-envs-doppler.ps1 o pede como S3_SECRET_ACCESS_KEY e grava no Doppler.'
    Write-Host ''
    if ($falhas.Count -eq 0) {
        Write-Host 'Autoteste da chave: ok. Grava, lê e apaga nos buckets dela; recusada na administração e ao criar bucket.'
    } else {
        throw "Autoteste da chave falhou (a chave foi criada e o segredo está acima): $($falhas -join '; ')."
    }
} else {
    Write-Host '  S3_SECRET_ACCESS_KEY: (a chave já existia; o segredo não mudou)'
    Write-Host 'Autoteste: só na criação da chave, porque o segredo de uma chave existente não passa por aqui.'
}
