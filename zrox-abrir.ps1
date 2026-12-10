# Espera o jogo abrir e entao abre o Z-ROX. Chamado pelo mods.ps1 (o launcher fecha antes disso).
param([Parameter(Mandatory)][string]$Exe)
$limite = (Get-Date).AddMinutes(5)
while (-not (Get-Process larp -ErrorAction SilentlyContinue)) {
    if ((Get-Date) -gt $limite) { exit }
    Start-Sleep -Seconds 2
}
Start-Sleep -Seconds 20
if (-not (Get-Process larp -ErrorAction SilentlyContinue)) { exit }
if (Get-Process ([IO.Path]::GetFileNameWithoutExtension($Exe)) -ErrorAction SilentlyContinue) { exit }
Start-Process -FilePath $Exe -WorkingDirectory (Split-Path $Exe)
