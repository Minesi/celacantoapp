# Publica uma versão nova do app para Windows. Os computadores com o app instalado se atualizam
# sozinhos na próxima abertura (lib/atualizacao_windows_service.dart).
#
# Uso (na raiz do projeto, depois de subir a versão no pubspec.yaml, ex.: 1.3.3+7):
#   powershell -ExecutionPolicy Bypass -File scripts/publicar_windows.ps1 -Notas "Correções na revisão"
#   ... -SemPublicar   gera o instalador e o manifesto, mas não envia ao Firebase
Param(
  [string]$Notas = '',
  [switch]$SemPublicar
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$linha = Select-String -Path pubspec.yaml -Pattern '^version:\s*([0-9.]+)\+([0-9]+)' | Select-Object -First 1
if (-not $linha) { throw 'Versão não encontrada no pubspec.yaml (formato 1.2.3+4).' }
$versao = $linha.Matches[0].Groups[1].Value
$build = [int]$linha.Matches[0].Groups[2].Value
Write-Host "Versão $versao (build $build)"

flutter build windows --release
if ($LASTEXITCODE -ne 0) { throw 'flutter build windows falhou.' }

$iscc = @(
  "$env:ProgramFiles\Inno Setup 7\ISCC.exe",
  "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
  "$env:ProgramFiles\Inno Setup 6\ISCC.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { throw 'Inno Setup (ISCC.exe) não encontrado.' }
& $iscc "/DAppVersion=$versao" windows\installer\CelacantoRelatorios.iss
if ($LASTEXITCODE -ne 0) { throw 'Inno Setup falhou.' }

$pasta = Join-Path $root 'hosting\atualizacoes\windows'
New-Item -ItemType Directory -Force $pasta | Out-Null
# Só a versão atual fica publicada (o Hosting guarda o histórico de deploys).
Get-ChildItem $pasta -Filter '*.exe' | Remove-Item -Force
$nome = "CelacantoRelatorios-Setup-$versao.exe"
$instalador = Join-Path $pasta $nome
Copy-Item build\windows\installer\CelacantoRelatorios-Setup.exe $instalador

$manifesto = [ordered]@{
  versao = $versao
  build  = $build
  url    = "https://ocrion-eda2a.web.app/atualizacoes/windows/$nome"
  sha256 = (Get-FileHash $instalador -Algorithm SHA256).Hash.ToLower()
  notas  = $Notas
  publicadoEm = (Get-Date).ToString('s')
}
$json = $manifesto | ConvertTo-Json
[System.IO.File]::WriteAllText((Join-Path $pasta 'versao.json'), $json, (New-Object System.Text.UTF8Encoding $false))
Write-Host $json

if ($SemPublicar) {
  Write-Host 'Instalador e manifesto gerados; nada foi publicado (-SemPublicar).'
  exit 0
}
firebase deploy --only hosting --project ocrion-eda2a
if ($LASTEXITCODE -ne 0) { throw 'firebase deploy falhou.' }
Write-Host "Versão $versao publicada. Os computadores se atualizam na próxima abertura do app."
