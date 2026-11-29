# Mini-Git: prepara o Windows para compilar e rodar o minigit.exe.
#
# Verifica o que ja esta instalado e PERGUNTA antes de baixar cada coisa
# que falta. Nada e instalado sem a sua confirmacao.
#
# Uso (PowerShell, na pasta do repositorio):
#   powershell -ExecutionPolicy Bypass -File .\setup.ps1
#
# O que pode ser instalado:
#   1. MSYS2 (via winget)                  -> C:\msys64
#   2. pacotes do MSYS2 (via pacman)       -> make, gcc (mingw64), pdcurses

$ErrorActionPreference = 'Stop'

function Perguntar([string]$texto) {
    while ($true) {
        $r = Read-Host "$texto [s/n]"
        if ($r -match '^(s|sim|y|yes)$') { return $true }
        if ($r -match '^(n|nao|no)$')    { return $false }
    }
}

function Ok([string]$t)    { Write-Host "  [ok] $t" -ForegroundColor Green }
function Falta([string]$t) { Write-Host "  [falta] $t" -ForegroundColor Yellow }

$Msys     = if ($env:MSYS2_ROOT) { $env:MSYS2_ROOT } else { 'C:\msys64' }
$Bash     = Join-Path $Msys 'usr\bin\bash.exe'
$Pacotes  = @('make', 'mingw-w64-x86_64-gcc', 'mingw-w64-x86_64-pdcurses')

Write-Host ''
Write-Host '== Mini-Git: verificando dependencias ==' -ForegroundColor Cyan

# ---------------------------------------------------------------- 1. MSYS2
if (Test-Path $Bash) {
    Ok "MSYS2 em $Msys"
} else {
    Falta "MSYS2 (procurado em $Msys)"
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Write-Host '  winget nao encontrado. Instale o MSYS2 manualmente em https://www.msys2.org/'
        Write-Host '  e rode este script de novo.'
        exit 1
    }
    if (-not (Perguntar '  Instalar o MSYS2 agora com o winget (~500 MB)?')) {
        Write-Host '  Sem o MSYS2 nao da para compilar. Saindo.'
        exit 1
    }
    winget install -e --id MSYS2.MSYS2 --accept-package-agreements --accept-source-agreements
    if (-not (Test-Path $Bash)) {
        Write-Host "  O MSYS2 nao apareceu em $Msys. Se instalou em outro lugar, rode:"
        Write-Host '    $env:MSYS2_ROOT = "D:\caminho\msys64"; .\setup.ps1'
        exit 1
    }
    # primeira execucao: o MSYS2 cria o ambiente e as chaves do pacman
    Write-Host '  Inicializando o MSYS2 (primeira vez demora um pouco)...'
    & $Bash -lc 'true' | Out-Null
    Ok 'MSYS2 instalado'
}

# ------------------------------------------------------- 2. pacotes pacman
$faltando = @()
foreach ($p in $Pacotes) {
    # o redirecionamento fica DENTRO do bash: no Windows PowerShell 5.1, redirecionar
    # o stderr de um programa nativo (2>, *>) vira erro e, com 'Stop', mata o script
    & $Bash -lc "pacman -Q $p >/dev/null 2>&1"
    if ($LASTEXITCODE -eq 0) { Ok $p } else { Falta $p; $faltando += $p }
}

if ($faltando.Count -gt 0) {
    $lista = $faltando -join ' '
    if (-not (Perguntar "  Instalar via pacman: $lista ?")) {
        Write-Host '  Sem esses pacotes nao da para compilar. Saindo.'
        exit 1
    }
    & $Bash -lc "pacman -S --needed --noconfirm $lista"
    if ($LASTEXITCODE -ne 0) {
        Write-Host '  O pacman falhou. Abra o terminal "MSYS2 MINGW64", rode "pacman -Syu" e tente de novo.'
        exit 1
    }
    Ok 'pacotes instalados'
}

# ------------------------------------------------- 3. PATH desta sessao
$bins = @((Join-Path $Msys 'mingw64\bin'), (Join-Path $Msys 'usr\bin'))
$env:Path = ($bins -join ';') + ';' + $env:Path

Write-Host ''
Write-Host 'Tudo pronto.' -ForegroundColor Cyan

# ------------------------------------------------------------- 4. compilar
if (Perguntar 'Compilar o minigit.exe agora (make)?') {
    Push-Location $PSScriptRoot
    try {
        make
        if ($LASTEXITCODE -ne 0) { Write-Host 'A compilacao falhou.' -ForegroundColor Red; exit 1 }
        Ok 'minigit.exe gerado'
        if (Perguntar 'Rodar o minigit.exe agora?') { & .\minigit.exe }
    } finally {
        Pop-Location
    }
}

Write-Host ''
Write-Host 'Para compilar de novo em outro PowerShell, rode antes:'
Write-Host "  `$env:Path = `"$($bins -join ';');`" + `$env:Path"
Write-Host 'e depois: make   /   .\minigit.exe'
