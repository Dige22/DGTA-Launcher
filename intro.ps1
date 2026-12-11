# Abertura do launcher (tela cheia, com som). Carregado pelo CNF-Launcher.ps1; o programa que toca e o intro.cs.
# Usa a arte do proprio jogo (xbs_splash.png). Se o usuario escolher um video dele, ele fica em dados\intro-video.* e toca no lugar.
# As escolhas ficam em dados\intro.json.
$IntroExe = Join-Path $DadosRaiz 'dgta-intro.exe'
$IntroSom = Join-Path $DadosRaiz 'intro.wav'
$IntroFile = Join-Path $DadosRaiz 'intro.json'
$script:introLigada = $true
try { $introLido = Get-Content $IntroFile -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json; if ($null -ne $introLido.ligada) { $script:introLigada = [bool]$introLido.ligada } } catch {}
$script:introProc = $null
$introPronto = New-Object System.Threading.EventWaitHandle($false, 'ManualReset', 'DGTAIntroPronto')   # o launcher avisa que ja abriu por baixo

function Get-IntroVideo { Get-ChildItem $DadosRaiz -File -Filter 'intro-video.*' -ErrorAction SilentlyContinue | Select-Object -First 1 }
function Build-Intro {
    $src = Join-Path $Raiz 'intro.cs'
    $marca = "$IntroExe.txt"                           # de qual versao do .cs ele foi compilado
    $hash = (Get-FileHash $src).Hash
    if ((Test-Path $IntroExe) -and (Test-Path $IntroSom) -and (Test-Path $marca) -and (Get-Content $marca -TotalCount 1) -eq $hash) { return }
    Remove-Item $IntroExe, $marca -Force -ErrorAction SilentlyContinue
    Add-Type -TypeDefinition (Get-Content $src -Raw -Encoding UTF8) -Language CSharp -OutputAssembly $IntroExe -OutputType WindowsApplication `
        -ReferencedAssemblies PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System
    Start-Process $IntroExe -ArgumentList ('som "{0}"' -f $IntroSom) -Wait
    Set-Content $marca $hash
}
function Start-Intro {
    if (-not $script:introLigada) { return }
    if (Get-Process larp -ErrorAction SilentlyContinue) { return }
    $img = Join-Path $GameDir 'xbs_splash.png'
    if (-not (Test-Path $img)) { return }
    Build-Intro
    [void]$introPronto.Reset()
    $arg = 'tocar "{0}" "{1}"' -f $img, $IntroSom
    $v = Get-IntroVideo; if ($v) { $arg += ' "{0}"' -f $v.FullName }
    $script:introProc = Start-Process $IntroExe -ArgumentList $arg -PassThru
}
function Test-Intro { [bool]($script:introProc -and -not $script:introProc.HasExited) }

# Chave e botao na tela normal (chamado depois que a janela existe)
function Add-IntroTela {
    $linha = New-Object Windows.Controls.StackPanel; $linha.Orientation = 'Horizontal'; $linha.Margin = '0,10,0,0'
    $chk = New-Object Windows.Controls.CheckBox
    $chk.Style = $janela.FindResource('Chave'); $chk.Content = 'Abertura com vídeo e som'; $chk.IsChecked = $script:introLigada; $chk.VerticalAlignment = 'Center'
    $chk.ToolTip = 'Toca quando o launcher abre. Qualquer botão pula.'
    $chk.Add_Click({ param($s) $script:introLigada = [bool]$s.IsChecked; try { @{ ligada = $script:introLigada } | ConvertTo-Json | Set-Content $IntroFile -Encoding UTF8 } catch {} })
    $btn = New-Object Windows.Controls.Button
    $btn.Style = $janela.FindResource('Link'); $btn.Margin = '16,0,0,0'; $btn.VerticalAlignment = 'Center'
    $btn.ToolTip = 'Grave o começo do jogo (Win + Alt + R) e escolha o vídeo aqui.'
    $btn.Content = $(if (Get-IntroVideo) { 'Voltar à abertura padrão' } else { 'Usar meu vídeo' })
    $btn.Add_Click({
        param($s)
        try {
            $v = Get-IntroVideo
            if ($v) { Remove-Item $v.FullName -Force; $s.Content = 'Usar meu vídeo'; Show-Aviso 'A abertura voltou a ser a padrão.'; return }
            $d = New-Object Microsoft.Win32.OpenFileDialog
            $d.Title = 'Escolha o vídeo da abertura'; $d.Filter = 'Vídeo|*.mp4;*.wmv;*.m4v;*.mov'
            $cap = Join-Path ([Environment]::GetFolderPath('MyVideos')) 'Captures'; if (Test-Path $cap) { $d.InitialDirectory = $cap }
            if (-not $d.ShowDialog($janela)) { return }
            Copy-Item -LiteralPath $d.FileName -Destination (Join-Path $DadosRaiz ('intro-video' + [IO.Path]::GetExtension($d.FileName).ToLower())) -Force
            $s.Content = 'Voltar à abertura padrão'; Show-Aviso 'Pronto: esse vídeo toca quando o launcher abrir.'
        } catch { Show-Aviso ('Não deu para usar o vídeo: ' + $_.Exception.Message) }
    })
    [void]$linha.Children.Add($chk); [void]$linha.Children.Add($btn)
    [void]$ui.ChkJoy.Parent.Parent.Children.Add($linha)
    # o launcher terminou de abrir: a abertura pode sair quando acabar
    $janela.Add_ContentRendered({ [void]$introPronto.Set() })
    $janela.Add_Closed({ [void]$introPronto.Set() })
}
