# Compila a xinput1_4.dll intermediaria (R3 pedido pelo ajudante) com o Visual Studio Build Tools.
$ErrorActionPreference = 'Stop'
$vsw = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vsw -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
$vc = Join-Path $vs 'VC\Auxiliary\Build\vcvars64.bat'
Push-Location $PSScriptRoot
try {
    cmd /c "`"$vc`" >nul && cl /nologo /LD /O2 /MT /W3 xinput_r3.c /link /DEF:xinput_r3.def /OUT:xinput1_4.dll kernel32.lib"
    if ($LASTEXITCODE) { throw "falhou ($LASTEXITCODE)" }
    Remove-Item *.obj, *.exp, *.lib -ErrorAction SilentlyContinue
    Write-Host "ok: $(Join-Path $PSScriptRoot 'xinput1_4.dll')"
} finally { Pop-Location }
