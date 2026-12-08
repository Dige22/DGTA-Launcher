# Compila o DGTA-Launcher-Instalador.exe: o instalador leva dentro um zip com os arquivos do launcher.
# Rode de novo sempre que mudar o launcher, para o instalador levar a versao nova.
$ErrorActionPreference = 'Stop'
$Raiz = Split-Path $PSScriptRoot
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$tmp = Join-Path $env:TEMP ('dgta-inst-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$dst = Join-Path $tmp 'launcher'
New-Item -ItemType Directory -Force $dst | Out-Null
try {
    Get-ChildItem $Raiz -File | Where-Object { $_.Name -notmatch '\.antes-|\.backup\.' -and $_.Name -ne 'DGTA-Launcher-Instalador.exe' -and
        $_.Extension -in '.ps1', '.vbs', '.ico', '.cmd', '.exe', '.cs', '.md', '.html' } | Copy-Item -Destination $dst
    foreach ($p in 'xinput-r3', 'para-a-pasta-do-CNF') { if (Test-Path (Join-Path $Raiz $p)) { Copy-Item (Join-Path $Raiz $p) $dst -Recurse } }
    Get-ChildItem $dst -Recurse -File | Where-Object { $_.Extension -in '.obj', '.exp', '.lib' } | Remove-Item -Force
    $ver = Join-Path $Raiz 'dados\launcher-versao.txt'
    if (Test-Path $ver) { New-Item -ItemType Directory -Force (Join-Path $dst 'dados') | Out-Null; Copy-Item $ver (Join-Path $dst 'dados') }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = Join-Path $tmp 'launcher.zip'
    [IO.Compression.ZipFile]::CreateFromDirectory($dst, $zip, [IO.Compression.CompressionLevel]::Optimal, $false)

    $exe = Join-Path $Raiz 'DGTA-Launcher-Instalador.exe'
    $args = @('/nologo', '/target:winexe', '/optimize+', "/out:$exe", "/win32icon:$(Join-Path $Raiz 'icone.ico')",
        "/resource:$zip,launcher.zip", '/r:System.dll', '/r:System.Core.dll', '/r:System.Drawing.dll', '/r:System.Windows.Forms.dll',
        '/r:System.IO.Compression.dll', '/r:System.IO.Compression.FileSystem.dll', '/r:System.Web.Extensions.dll', '/r:Microsoft.CSharp.dll',
        (Join-Path $PSScriptRoot 'Instalador.cs'))
    & $csc @args
    if ($LASTEXITCODE) { throw "csc falhou ($LASTEXITCODE)" }
    Write-Host ("ok: {0} ({1:N0} KB)" -f $exe, ((Get-Item $exe).Length / 1KB))
} finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
