<#
.SYNOPSIS
    Leva as variáveis de produção para o Doppler, a partir dos blocos de deploy/doppler/.

.DESCRIPTION
    Um arquivo deploy/doppler/<config>.env.example por config do Doppler (prd_api, prd_worker-x;
    prd, a raiz, se existir, vai primeiro). Cada linha do arquivo:
      NOME=valor   valor fixo, gravado como está; <cliente> vira o -Cliente
      NOME=        vazio
      NOME=GERAR   segredo aleatório (32 bytes em hexadecimal), gerado aqui
      NOME=PEDIR   o script pede o valor, sem eco (cole com o botão direito)

    Só grava o que a config ainda não tem: rodar de novo não troca segredo nenhum. Para regravar
    uma chave que já existe, passe -Substituir NOME (GERAR gera outro valor; PEDIR pede de novo).

    -Valores (NOME -> valor) vale no lugar do que o bloco diz para aquela chave. É por onde o
    scripts/provisionar.ps1 passa a DATABASE_URL do banco e o S3_SECRET_ACCESS_KEY da chave do bucket.

    Nenhum valor aparece na tela nem vai para a linha de comando: cada segredo chega ao CLI do
    Doppler pela entrada padrão, com --silent (sem a tabela de valores que o CLI imprime).

    Antes de gravar, mostra o plano (só os nomes) e pede confirmação: responder "n" é o ensaio.

    Precisa do CLI do Doppler com login (doppler login) e do projeto e das configs já criados
    (docs/projeto-novo.md, seção 1). Depois que o 0.0.0.0/0 sai dos Trusted IPs, o Doppler recusa
    a sua máquina: mudança de valor passa a ser pelo painel.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\scripts\enviar-envs-doppler.ps1 -Cliente loja-azul

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\scripts\enviar-envs-doppler.ps1 -Cliente loja-azul -Substituir S3_SECRET_ACCESS_KEY
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[a-z0-9][a-z0-9-]{0,61}[a-z0-9]$')]
    [string] $Cliente,

    # Projeto no Doppler; o padrão é o próprio <cliente>.
    [string] $Projeto,

    [string[]] $Substituir = @(),

    [hashtable] $Valores = @{},

    [string] $Pasta
)

$ErrorActionPreference = 'Stop'
# Chamado com -File, o PowerShell 5.1 deixa o $PSScriptRoot vazio no valor padrão do param().
if (-not $Pasta) { $Pasta = Join-Path (Split-Path $PSScriptRoot -Parent) 'deploy\doppler' }
if (-not $Projeto) { $Projeto = $Cliente }

if (-not (Get-Command doppler -ErrorAction SilentlyContinue)) {
    throw 'CLI do Doppler não encontrado. Instale (https://docs.doppler.com/docs/install-cli) e rode "doppler login".'
}

$arquivos = @(Get-ChildItem -Path $Pasta -Filter '*.env.example' -File -ErrorAction SilentlyContinue |
    Sort-Object @{ Expression = { $_.Name -ne 'prd.env.example' } }, Name)
if ($arquivos.Count -eq 0) {
    throw "Nenhum bloco em $Pasta (esperado: <config>.env.example)."
}

function Ler-Bloco([System.IO.FileInfo] $arquivo) {
    $chaves = [ordered]@{}
    $n = 0
    foreach ($linha in [System.IO.File]::ReadAllLines($arquivo.FullName)) {
        $n++
        $texto = $linha.Trim()
        if ($texto -eq '' -or $texto.StartsWith('#')) { continue }
        if ($texto -notmatch '^([A-Z][A-Z0-9_]*)=(.*)$') {
            throw "$($arquivo.Name), linha ${n}: esperado NOME=valor."
        }
        $nome = $Matches[1]
        $valor = $Matches[2].Trim()
        if ($valor -eq '""') { $valor = '' }
        if ($chaves.Contains($nome)) { throw "$($arquivo.Name): $nome aparece duas vezes." }
        if ($valor -eq 'TROCAR') { throw "$($arquivo.Name): $nome está como TROCAR. Use PEDIR ou GERAR." }
        if ($valor -notin @('GERAR', 'PEDIR') -and $valor -match '[\s"]') {
            throw "$($arquivo.Name): $nome tem espaço ou aspas no valor fixo; grave pelo painel."
        }
        $chaves[$nome] = $valor.Replace('<cliente>', $Cliente)
    }
    return $chaves
}

function Nomes-Na-Config([string] $config) {
    # Erro do doppler sai no stderr; com "Stop", ele viraria exceção antes da mensagem abaixo.
    $ErrorActionPreference = 'Continue'
    $json = & doppler secrets --only-names --json --project $Projeto --config $config
    if ($LASTEXITCODE -ne 0) {
        throw "Sem acesso à config $config do projeto $Projeto. Confira o login (doppler login), se o projeto e a config existem e se a sua máquina está nos Trusted IPs."
    }
    return @(($json -join "`n" | ConvertFrom-Json).PSObject.Properties.Name)
}

function Gerar-Segredo {
    $bytes = New-Object byte[] 32
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    return -join ($bytes | ForEach-Object { $_.ToString('x2') })
}

function Pedir-Valor([string] $config, [string] $nome) {
    while ($true) {
        $seguro = Read-Host -AsSecureString -Prompt "$config / $nome"
        $ponteiro = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($seguro)
        try { $valor = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ponteiro) }
        finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ponteiro) }
        $valor = $valor.Trim()
        if ($valor -ne '' -and $valor -ne 'TROCAR') { return $valor }
        Write-Host '  Vazio não vale aqui. Cole o valor de novo.'
    }
}

$planos = @()
foreach ($arquivo in $arquivos) {
    $config = $arquivo.Name -replace '\.env\.example$', ''
    $bloco = Ler-Bloco $arquivo
    $existentes = Nomes-Na-Config $config
    $gravar = [ordered]@{}
    $mantidas = @()
    foreach ($nome in $bloco.Keys) {
        if ($existentes -contains $nome -and $Substituir -notcontains $nome) { $mantidas += $nome; continue }
        $gravar[$nome] = $bloco[$nome]
    }
    $planos += [pscustomobject]@{ Config = $config; Gravar = $gravar; Mantidas = $mantidas }
}

$desconhecidas = @($Substituir | Where-Object { $nome = $_; -not ($planos | Where-Object { $_.Gravar.Contains($nome) }) })
if ($desconhecidas.Count -gt 0) {
    throw "Fora dos blocos: $($desconhecidas -join ', ')."
}
$foraDosBlocos = @($Valores.Keys | Where-Object { $nome = $_; -not ($planos | Where-Object { $_.Gravar.Contains($nome) -or $_.Mantidas -contains $nome }) })
if ($foraDosBlocos.Count -gt 0) {
    throw "Valores fora dos blocos: $($foraDosBlocos -join ', ')."
}

Write-Host "Projeto $Projeto no Doppler:"
foreach ($plano in $planos) {
    Write-Host "  $($plano.Config)"
    foreach ($nome in $plano.Gravar.Keys) {
        $tipo = switch ($plano.Gravar[$nome]) { 'GERAR' { 'gerado' } 'PEDIR' { 'pedido' } '' { 'vazio' } default { 'fixo' } }
        if ($Valores.ContainsKey($nome)) { $tipo = 'informado' }
        Write-Host "    grava   $nome ($tipo)"
    }
    foreach ($nome in $plano.Mantidas) { Write-Host "    mantém  $nome (já existe)" }
}
if (-not ($planos | Where-Object { $_.Gravar.Count -gt 0 })) {
    Write-Host 'Nada a gravar.'
    return
}
if ((Read-Host -Prompt 'Gravar? (s/n)') -ne 's') {
    Write-Host 'Nada gravado.'
    return
}

# O segredo vai pela entrada padrão do doppler, em UTF-8 sem BOM. O padrão do Windows PowerShell
# 5.1 é ASCII (acento vira "?"), e ele só respeita o $OutputEncoding do escopo global: troca aqui e
# volta no fim.
$encodingAnterior = $global:OutputEncoding
$global:OutputEncoding = New-Object System.Text.UTF8Encoding $false
try {
foreach ($plano in $planos) {
    foreach ($nome in @($plano.Gravar.Keys)) {
        $valor = $plano.Gravar[$nome]
        if ($Valores.ContainsKey($nome)) { $valor = [string]$Valores[$nome] }
        elseif ($valor -eq 'GERAR') { $valor = Gerar-Segredo }
        elseif ($valor -eq 'PEDIR') { $valor = Pedir-Valor $plano.Config $nome }
        $ErrorActionPreference = 'Continue'
        if ($valor -eq '') {
            & doppler secrets set "$nome=" --project $Projeto --config $plano.Config --silent | Out-Null
        } else {
            $valor | & doppler secrets set $nome --project $Projeto --config $plano.Config --silent | Out-Null
        }
        $valor = $null
        $ErrorActionPreference = 'Stop'
        if ($LASTEXITCODE -ne 0) { throw "Falhou ao gravar $nome em $($plano.Config). O que foi gravado antes fica; rode de novo depois de corrigir." }
        Write-Host "  ok  $($plano.Config) / $nome"
    }
}
} finally {
    $global:OutputEncoding = $encodingAnterior
}

$faltando = @()
foreach ($plano in $planos) {
    $agora = Nomes-Na-Config $plano.Config
    $faltando += @($plano.Gravar.Keys | Where-Object { $agora -notcontains $_ } | ForEach-Object { "$($plano.Config) / $_" })
}
if ($faltando.Count -gt 0) { throw "Não apareceram no Doppler: $($faltando -join ', ')." }
Write-Host 'Pronto: todas as chaves dos blocos estão no Doppler.'
