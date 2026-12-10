# Aba Mods do DGTA Launcher: Z-ROX (menu de mods) e Coop (4PlayersCoop). Carregado pelo CNF-Launcher.ps1.
# O botao Jogar normal nunca usa mods. O VODKA com mods roda numa COPIA (C:\Jogos\VODKA-MODS), o Coop numa
# pasta separada, e a copia de save so LE o save de origem. Os mods nao vem junto: cada pessoa baixa o seu e aponta aqui.
# As escolhas ficam em dados\mods.json.

$ModsFile = Join-Path $DadosRaiz 'mods.json'
$VodkaMods = 'C:\Jogos\VODKA-MODS'
$script:mods = [ordered]@{ zrox = ''; zrox_junto = $false; coop = '' }
try {
    $j = Get-Content $ModsFile -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
    foreach ($k in @($script:mods.Keys)) { if ($null -ne $j.$k) { $script:mods[$k] = $j.$k } }
} catch {}
function Save-Mods { $script:mods | ConvertTo-Json | Set-Content $ModsFile -Encoding UTF8 }

[xml]$xamlMods = @'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
      xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
      Background="#CC000000" Visibility="Collapsed">
  <Border x:Name="Caixa" Background="#F2160C26" CornerRadius="16" Width="720" MaxHeight="780" VerticalAlignment="Center" HorizontalAlignment="Center" Padding="26,20">
    <ScrollViewer VerticalScrollBarVisibility="Auto">
    <StackPanel>
      <DockPanel>
        <Button x:Name="Fechar" DockPanel.Dock="Right" Content="Fechar"/>
        <TextBlock Text="Mods" FontSize="22" FontWeight="Bold" Foreground="White" VerticalAlignment="Center"/>
      </DockPanel>
      <TextBlock x:Name="Aviso" Foreground="#FFB86B" Margin="0,8,0,0" TextWrapping="Wrap"/>

      <TextBlock Text="VODKA com mods (para brincar)" FontSize="15" FontWeight="Bold" Foreground="White" Margin="0,14,0,4"/>
      <TextBlock Text="Cópia separada do VODKA, com save próprio. O Jogar normal não muda. Sem os atalhos do D-pad." Foreground="#B9A8D0" TextWrapping="Wrap"/>
      <TextBlock x:Name="VmStatus" Foreground="#E0D6EE" Margin="0,6,0,0" TextWrapping="Wrap"/>
      <WrapPanel Margin="0,8,0,0">
        <Button x:Name="VmJogar" Content="Jogar com mods"/>
        <Button x:Name="VmCriar" Content="Criar cópia"/>
        <Button x:Name="VmKerosene" Content="Instalar Kerosene (zip)"/>
        <Button x:Name="VmBaixar" Content="Página do Kerosene"/>
      </WrapPanel>

      <TextBlock Text="Z-ROX (menu de mods)" FontSize="15" FontWeight="Bold" Foreground="White" Margin="0,16,0,4"/>
      <TextBlock Text="Menu no jogo: F4 ou RB + D-pad esquerda. Só para um jogador. Faça backup do save." Foreground="#B9A8D0" TextWrapping="Wrap"/>
      <TextBlock x:Name="ZroxArq" Foreground="#E0D6EE" Margin="0,6,0,6" TextWrapping="Wrap"/>
      <CheckBox x:Name="ZroxAuto" Foreground="#E0D6EE"/>
      <WrapPanel Margin="0,8,0,0">
        <Button x:Name="ZroxEscolher" Content="Escolher Z-ROX.exe"/>
        <Button x:Name="ZroxAbrir" Content="Abrir agora"/>
        <Button x:Name="ZroxBaixar" Content="Página de download"/>
      </WrapPanel>

      <TextBlock Text="Coop local (4PlayersCoop)" FontSize="15" FontWeight="Bold" Foreground="White" Margin="0,20,0,4"/>
      <TextBlock Text="Roda numa pasta separada, com LARP próprio. Não usa o VODKA. Menu no jogo: F8 ou L3 + R3." Foreground="#B9A8D0" TextWrapping="Wrap"/>
      <TextBlock x:Name="CoopDir" Foreground="#E0D6EE" Margin="0,6,0,0" TextWrapping="Wrap"/>
      <WrapPanel Margin="0,8,0,0">
        <Button x:Name="CoopJogar" Content="Jogar Coop"/>
        <Button x:Name="CoopEscolher" Content="Escolher pasta do coop"/>
        <Button x:Name="CoopSaveVodka" Content="Copiar save do VODKA"/>
        <Button x:Name="CoopSaveCnf" Content="Copiar save do CNF"/>
        <Button x:Name="CoopBaixar" Content="Página de download"/>
      </WrapPanel>

    </StackPanel>
    </ScrollViewer>
  </Border>
</Grid>
'@
$painelMods = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xamlMods))
$m = @{}
foreach ($n in 'Fechar', 'VmStatus', 'VmJogar', 'VmCriar', 'VmKerosene', 'VmBaixar', 'ZroxArq', 'ZroxAuto', 'ZroxEscolher', 'ZroxAbrir', 'ZroxBaixar', 'CoopDir', 'CoopJogar', 'CoopEscolher', 'CoopSaveVodka', 'CoopSaveCnf', 'CoopBaixar', 'Aviso') { $m[$n] = $painelMods.FindName($n) }
$estiloLink = $janela.FindResource('Link'); $estiloSel = $janela.FindResource('Seletor')
$m.Fechar.Style = $estiloLink
foreach ($n in 'VmJogar', 'VmCriar', 'VmKerosene', 'ZroxEscolher', 'ZroxAbrir', 'CoopJogar', 'CoopEscolher', 'CoopSaveVodka', 'CoopSaveCnf') { $m[$n].Style = $estiloSel; $m[$n].Margin = '0,0,8,8' }
foreach ($n in 'VmBaixar', 'ZroxBaixar', 'CoopBaixar') { $m[$n].Style = $estiloLink }
$m.ZroxAuto.Style = $janela.FindResource('Chave')
[Windows.Controls.Grid]::SetRowSpan($painelMods, 10); [Windows.Controls.Grid]::SetColumnSpan($painelMods, 10)
[void]$ui.Raiz.Children.Add($painelMods)

function Test-ZroxArq { $script:mods.zrox -and (Test-Path -LiteralPath $script:mods.zrox -PathType Leaf) }
function Test-VmPronta { Test-Path -LiteralPath (Join-Path $VodkaMods 'bin\launch.ps1') }
function Test-VmKerosene { Test-Path -LiteralPath (Join-Path $VodkaMods 'bin\mods\ViceHook.dll') }

# Devolve o que falta na pasta do coop ('' = tudo certo).
function Test-PastaCoop([string]$p) {
    if (-not $p -or -not (Test-Path -LiteralPath $p -PathType Container)) { return 'Escolha a pasta onde você extraiu o coop.' }
    $cheio = [IO.Path]::GetFullPath($p).TrimEnd('\')
    foreach ($proibida in $VodkaDir, $CnfDir) {
        $x = [IO.Path]::GetFullPath($proibida).TrimEnd('\')
        if ($cheio -eq $x -or $cheio.StartsWith("$x\", [StringComparison]::OrdinalIgnoreCase)) { return 'Essa é a pasta que você usa para jogar. Faça uma CÓPIA da pasta do CNF e ponha o coop nela.' }
    }
    $larp = Join-Path $p 'LarpCity'
    if (-not (Test-Path -LiteralPath $larp -PathType Container)) { $larp = $p }
    if (-not (Test-Path -LiteralPath (Join-Path $p 'Play-Coop.cmd'))) { return 'Falta o Play-Coop.cmd nessa pasta.' }
    if (-not (Test-Path -LiteralPath (Join-Path $p 'scripts\launch-coop.ps1'))) { return 'Falta a pasta scripts do coop.' }
    if (-not (Test-Path -LiteralPath (Join-Path $larp 'bin\larp-coop.exe')) -and -not (Test-Path -LiteralPath (Join-Path $p 'larp-coop.exe'))) { return 'Falta o larp-coop.exe (ponha em bin\).' }
    if (-not (Test-Path -LiteralPath (Join-Path $larp 'game-dir.txt'))) { return 'Falta o game-dir.txt (copie do CNF).' }
    return ''
}

function Update-Mods {
    $m.ZroxArq.Text = $(if (Test-ZroxArq) { $script:mods.zrox } else { 'Nenhum Z-ROX.exe escolhido.' })
    $temVodka = Test-Path -LiteralPath (Join-Path $VodkaDir 'bin\launch.ps1')
    $pronta = Test-VmPronta
    $m.VmStatus.Text = $(if (-not $temVodka) { 'O VODKA não está instalado.' } elseif (-not $pronta) { 'Ainda sem cópia. Criar leva alguns minutos e ocupa espaço no disco.' } elseif (Test-VmKerosene) { 'Cópia pronta, com Kerosene (menu no jogo: F4).' } else { 'Cópia pronta, ainda sem o Kerosene.' })
    $m.VmCriar.IsEnabled = $temVodka -and -not $pronta
    $m.VmKerosene.IsEnabled = $pronta
    $m.VmJogar.IsEnabled = $pronta
    $m.ZroxAuto.Content = 'Abrir junto no "Jogar com mods" (não testado no VODKA)'
    $m.ZroxAuto.IsChecked = [bool]$script:mods.zrox_junto
    $m.ZroxAuto.IsEnabled = [bool](Test-ZroxArq)
    $m.ZroxAbrir.IsEnabled = [bool](Test-ZroxArq)
    $falta = Test-PastaCoop $script:mods.coop
    $m.CoopDir.Text = $(if ($falta) { $falta } else { 'Pronto: ' + $script:mods.coop })
    $m.CoopJogar.IsEnabled = -not $falta
    $m.CoopSaveVodka.IsEnabled = -not $falta -and (Test-Path -LiteralPath (Get-PastaSaves $VodkaDir))
    $m.CoopSaveCnf.IsEnabled = -not $falta -and (Test-Path -LiteralPath (Get-PastaSaves $CnfDir))
}

function Test-JogoRodando { [bool](Get-Process larp, larp-coop -ErrorAction SilentlyContinue) }

function Copy-SaveCoop([string]$origemMotor, [string]$nome) {
    if (Test-JogoRodando) { $m.Aviso.Text = 'Feche o jogo antes de copiar o save.'; return }
    $falta = Test-PastaCoop $script:mods.coop
    if ($falta) { $m.Aviso.Text = $falta; return }
    $ok = [Windows.MessageBox]::Show("Copiar o save do $nome para o coop? O save do $nome não muda. O save que já estiver no coop é guardado.", 'Mods', 'YesNo', 'Question')
    if ($ok -ne 'Yes') { return }
    $origem = Get-PastaSaves $origemMotor
    $destino = Join-Path $script:mods.coop 'profile\data\7952987A\saves'
    New-Item -ItemType Directory -Force (Split-Path $destino) | Out-Null
    if (Test-Path -LiteralPath $destino) { Rename-Item -LiteralPath $destino -NewName ('saves.antes-' + (Get-Date).ToString('yyyyMMdd-HHmmss')) }
    Copy-Item -LiteralPath $origem -Destination $destino -Recurse
    $m.Aviso.Text = "Save do $nome copiado para o coop."
}

# Botao "Mods" no cabecalho, ao lado de "Saves"
$btnMods = New-Object Windows.Controls.Button
$btnMods.Style = $estiloLink; $btnMods.Content = 'Mods'
$barra = $ui.BtnSaves.Parent
$barra.Children.Insert($barra.Children.IndexOf($ui.BtnSaves) + 1, $btnMods)
$btnMods.Add_Click({ try { $m.Aviso.Text = ''; Update-Mods } catch { $m.Aviso.Text = $_.Exception.Message }; $painelMods.Visibility = 'Visible' })
$m.Fechar.Add_Click({ $painelMods.Visibility = 'Collapsed' })

$m.ZroxEscolher.Add_Click({
    try {
        $dlg = New-Object Microsoft.Win32.OpenFileDialog
        $dlg.Title = 'Onde está o Z-ROX.exe?'; $dlg.Filter = 'Z-ROX|*.exe'
        if ($dlg.ShowDialog($janela)) { $script:mods.zrox = $dlg.FileName; Save-Mods; Update-Mods }
    } catch { $m.Aviso.Text = $_.Exception.Message }
})
$m.ZroxAuto.Add_Click({ try { $script:mods.zrox_junto = [bool]$m.ZroxAuto.IsChecked; Save-Mods } catch { $m.Aviso.Text = $_.Exception.Message } })
$m.ZroxAbrir.Add_Click({
    try {
        if (-not (Get-Process larp -ErrorAction SilentlyContinue)) { $m.Aviso.Text = 'Abra o jogo primeiro.'; return }
        Start-Process -FilePath $script:mods.zrox -WorkingDirectory (Split-Path $script:mods.zrox)
    } catch { $m.Aviso.Text = 'Não deu para abrir o Z-ROX: ' + $_.Exception.Message }
})
$m.ZroxBaixar.Add_Click({ Start-Process 'https://github.com/x225franc/Z-ROX-Mod-Menu' })

$m.CoopEscolher.Add_Click({
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = 'Pasta onde você extraiu o coop (a que tem o Play-Coop.cmd)'
        if ($dlg.ShowDialog() -eq 'OK') { $script:mods.coop = $dlg.SelectedPath; Save-Mods; $m.Aviso.Text = ''; Update-Mods }
    } catch { $m.Aviso.Text = $_.Exception.Message }
})
$m.CoopJogar.Add_Click({
    try {
        if (Test-JogoRodando) { $m.Aviso.Text = 'Já tem um jogo aberto.'; return }
        $falta = Test-PastaCoop $script:mods.coop
        if ($falta) { $m.Aviso.Text = $falta; return }
        Start-Process -FilePath (Join-Path $script:mods.coop 'Play-Coop.cmd') -WorkingDirectory $script:mods.coop
        $m.Aviso.Text = 'Abrindo o coop. A janela preta mostra os erros, se houver.'
    } catch { $m.Aviso.Text = 'Não deu para abrir o coop: ' + $_.Exception.Message }
})
$m.CoopSaveVodka.Add_Click({ try { Copy-SaveCoop $VodkaDir 'VODKA' } catch { $m.Aviso.Text = 'Não deu para copiar o save: ' + $_.Exception.Message } })
$m.CoopSaveCnf.Add_Click({ try { Copy-SaveCoop $CnfDir 'CNF' } catch { $m.Aviso.Text = 'Não deu para copiar o save: ' + $_.Exception.Message } })
$m.CoopBaixar.Add_Click({ Start-Process 'https://github.com/vyksav/4PlayersCoop/releases' })

# ---------- VODKA com mods (copia separada; o Jogar normal nunca passa por aqui) ----------
$m.VmCriar.Add_Click({
    try {
        if (Test-JogoRodando) { $m.Aviso.Text = 'Feche o jogo antes de criar a cópia.'; return }
        Start-Process powershell.exe -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "{0}"' -f (Join-Path $Raiz 'mods-copiar.ps1'))
        $m.Aviso.Text = 'Copiando na outra janela. Quando terminar, feche e abra a aba Mods.'
    } catch { $m.Aviso.Text = 'Não deu para criar a cópia: ' + $_.Exception.Message }
})
$m.VmKerosene.Add_Click({
    $tmp = Join-Path $env:TEMP ('dgta-kero-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    try {
        if (Test-JogoRodando) { $m.Aviso.Text = 'Feche o jogo antes de instalar o Kerosene.'; return }
        $dlg = New-Object Microsoft.Win32.OpenFileDialog
        $dlg.Title = 'Escolha o zip do Kerosene para larp (Kerosene-...-larp.zip)'; $dlg.Filter = 'Zip|*.zip'
        if (-not $dlg.ShowDialog($janela)) { return }
        Expand-Archive -LiteralPath $dlg.FileName -DestinationPath $tmp -Force
        $dll = Get-ChildItem $tmp -Recurse -File -Filter 'xinput1_4.dll' | Where-Object { $_.Directory.Name -eq 'bin' } | Select-Object -First 1
        if (-not $dll) { throw 'esse zip não parece ser o do Kerosene para larp (sem bin\xinput1_4.dll).' }
        $origemMods = Join-Path $dll.Directory.Parent.FullName 'mods'
        if (-not (Test-Path -LiteralPath (Join-Path $origemMods 'ViceHook.dll'))) { throw 'esse zip não tem mods\ViceHook.dll.' }
        $bin = Join-Path $VodkaMods 'bin'
        $atual = Join-Path $bin 'xinput1_4.dll'
        if ((Test-Path -LiteralPath $atual) -and -not (Test-Path -LiteralPath "$atual.dgta")) { Copy-Item -LiteralPath $atual -Destination "$atual.dgta" }
        New-Item -ItemType Directory -Force (Join-Path $bin 'mods') | Out-Null
        Copy-Item (Join-Path $origemMods '*') (Join-Path $bin 'mods') -Recurse -Force
        Copy-Item -LiteralPath $dll.FullName -Destination $atual -Force
        Update-Mods
        $m.Aviso.Text = 'Kerosene instalado só na cópia.'
    } catch { $m.Aviso.Text = 'Não deu para instalar: ' + $_.Exception.Message }
    finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
})
$m.VmJogar.Add_Click({
    try {
        if (Test-JogoRodando) { $m.Aviso.Text = 'Já tem um jogo aberto.'; return }
        if (-not (Test-VmPronta)) { $m.Aviso.Text = 'Crie a cópia primeiro.'; return }
        $arg = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Minimized -File "{0}"' -f (Join-Path $VodkaMods 'bin\launch.ps1')
        if ($cfg.perfil -ne 'series-x') { $arg += ' -SeriesS' }
        $antes = $env:SHIM_MCCOMPAT
        if ($cfg.perfil -eq 'series-s-nvidia') { $env:SHIM_MCCOMPAT = '0x800000001' }
        try { Start-Process powershell.exe -ArgumentList $arg -WorkingDirectory $VodkaMods -WindowStyle Minimized }
        finally { $env:SHIM_MCCOMPAT = $antes }
        if ($script:mods.zrox_junto -and (Test-ZroxArq)) {
            Start-Process powershell.exe -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -Exe "{1}"' -f (Join-Path $Raiz 'zrox-abrir.ps1'), $script:mods.zrox)
        }
        $m.Aviso.Text = 'Abrindo o VODKA com mods. Se não abrir, veja ' + (Join-Path $VodkaMods 'logs\play.log')
    } catch { $m.Aviso.Text = 'Não deu para abrir: ' + $_.Exception.Message }
})
$m.VmBaixar.Add_Click({ Start-Process 'https://github.com/ACDevkit/Kerosene/releases/latest' })
