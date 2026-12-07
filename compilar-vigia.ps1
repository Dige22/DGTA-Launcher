# Compila vigia.cs em vigia.exe (usa o compilador do .NET que ja vem no Windows).
$ErrorActionPreference = 'Stop'
$src = Join-Path $PSScriptRoot 'vigia.cs'
$exe = Join-Path $PSScriptRoot 'vigia.exe'
if (Test-Path $exe) { Remove-Item $exe }
Add-Type -TypeDefinition (Get-Content $src -Raw) -Language CSharp -OutputAssembly $exe -OutputType WindowsApplication `
    -ReferencedAssemblies System.Windows.Forms, System.Drawing
Write-Host "ok: $exe"
