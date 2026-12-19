# As chaves de mods do options.ini do motor (mods = 1/0 e coop = 1/0). Usado pelo mods.ps1 e pelos instaladores.
function Get-OpcaoMods([string]$pasta, [string]$chave = 'mods') {
    $v = '0'
    try { foreach ($l in [IO.File]::ReadAllLines((Join-Path $pasta 'options.ini'))) { if ($l -match "^\s*$chave\s*=\s*(\S+)") { $v = $matches[1] } } } catch {}
    $v -eq '1'
}
function Set-OpcaoMods([string]$pasta, [bool]$ligado, [string]$chave = 'mods') {
    $p = Join-Path $pasta 'options.ini'
    $val = $(if ($ligado) { '1' } else { '0' })
    $t = $(if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllText($p) } else { '' })
    $re = "(?m)^[ \t]*$chave[ \t]*=.*?(?=\r?`$)"
    if ([regex]::IsMatch($t, $re)) { $t = [regex]::Replace($t, $re, "$chave = $val", 1) }
    elseif ($t.Trim()) { $t = $t.TrimEnd() + "`n$chave = $val`n" }
    else { $t = "$chave = $val`n" }
    [IO.File]::WriteAllText($p, $t, (New-Object Text.UTF8Encoding $false))
}
# O coop vem dentro do pacote do DGelo, na pasta bin
function Test-TemCoop([string]$pasta) { Test-Path -LiteralPath (Join-Path $pasta 'bin\runtime\shvi\plugins\story_probe.asi') }
