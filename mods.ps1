# Aba Mods do DGTA Launcher: Z-ROX (menu de mods) e Coop (4PlayersCoop). Carregado pelo CNF-Launcher.ps1.
# O botao Jogar normal so carrega os mods da pasta bin\mods do motor quando a chave "Mods ligados" esta ligada
# (options.ini: mods = 1; desligada por padrao). O cartao principal mostra esses mods como o pacote "Imoveis" (Homestead +
# Wardrobe Studio, instalados pelo instalar-imoveis.ps1): a chave liga e desliga os dois juntos. O VODKA com mods roda numa COPIA (C:\Jogos\VODKA-MODS), o Coop numa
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
  <Border x:Name="Caixa" Background="#F7160C26" BorderBrush="#30FFFFFF" BorderThickness="1" CornerRadius="18" Width="620" MaxHeight="770" VerticalAlignment="Center" HorizontalAlignment="Center" Padding="30,24">
    <ScrollViewer VerticalScrollBarVisibility="Auto">
    <StackPanel>
      <DockPanel>
        <Button x:Name="Fechar" DockPanel.Dock="Right" Content="Fechar" VerticalAlignment="Top"/>
        <StackPanel>
          <TextBlock Text="Mods" FontSize="26" FontWeight="Bold" Foreground="White"/>
          <TextBlock x:Name="NmTitulo" Foreground="#B9A8D0" FontSize="12.5" Margin="0,2,0,0"/>
        </StackPanel>
      </DockPanel>

      <Border x:Name="NmCartao" CornerRadius="14" Padding="22,20" Margin="0,20,0,0" Background="#14FFFFFF" BorderBrush="#30FFFFFF" BorderThickness="1.5">
        <StackPanel>
          <DockPanel>
            <CheckBox x:Name="NmLigado" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="16,0,0,0">
              <CheckBox.LayoutTransform><ScaleTransform ScaleX="1.35" ScaleY="1.35"/></CheckBox.LayoutTransform>
            </CheckBox>
            <StackPanel>
              <TextBlock x:Name="NmEstado" FontSize="20" FontWeight="Bold" Foreground="White"/>
              <TextBlock x:Name="NmExplica" Foreground="#B9A8D0" FontSize="12.5" TextWrapping="Wrap" Margin="0,4,0,0"/>
            </StackPanel>
          </DockPanel>
          <Border Height="1" Background="#20FFFFFF" Margin="0,16,0,14"/>
          <WrapPanel x:Name="NmLista"/>
          <TextBlock x:Name="NmOutros" Foreground="#B9A8D0" FontSize="12" TextWrapping="Wrap" Margin="0,4,0,0"/>
          <WrapPanel Margin="0,10,0,0">
            <Button x:Name="NmInstalar" Content="Instalar Imóveis"/>
            <Button x:Name="NmTraduzir" Content="Traduzir para português" Visibility="Collapsed"/>
            <Button x:Name="NmPasta" Content="Abrir a pasta dos mods"/>
          </WrapPanel>
        </StackPanel>
      </Border>

      <TextBlock x:Name="Aviso" Foreground="#FFB86B" FontSize="12.5" Margin="2,10,0,0" TextWrapping="Wrap"/>
      <TextBlock Foreground="#B9A8D0" FontSize="12" Margin="2,2,0,0" TextWrapping="Wrap"
                 Text="Dica: o instalador guarda uma cópia dos seus saves antes. Se algo der errado, é só desligar aqui que o jogo volta ao normal. Salve logo depois de comprar uma casa."/>

      <Button x:Name="BtnAvancado" Content="Mostrar opções avançadas" HorizontalAlignment="Left" Margin="0,18,0,0"/>
      <StackPanel x:Name="PainelAvancado" Visibility="Collapsed" Margin="0,6,0,0">

        <Border x:Name="CartaoVm" CornerRadius="12" Padding="18,14" Margin="0,8,0,0" Background="#0DFFFFFF" BorderBrush="#20FFFFFF" BorderThickness="1">
          <StackPanel>
            <TextBlock Text="VODKA com mods (cópia separada)" FontSize="14" FontWeight="Bold" Foreground="White"/>
            <TextBlock Text="Uma cópia do VODKA só para brincar, com save próprio. Não mexe no seu jogo." Foreground="#B9A8D0" FontSize="12" TextWrapping="Wrap" Margin="0,3,0,0"/>
            <TextBlock x:Name="VmStatus" Foreground="#E0D6EE" FontSize="12" Margin="0,6,0,8" TextWrapping="Wrap"/>
            <WrapPanel>
              <Button x:Name="VmJogar" Content="Jogar com mods"/>
              <Button x:Name="VmCriar" Content="Criar cópia"/>
              <Button x:Name="VmKerosene" Content="Instalar Kerosene (zip)"/>
              <Button x:Name="VmBaixar" Content="Página do Kerosene"/>
            </WrapPanel>
          </StackPanel>
        </Border>

        <Border CornerRadius="12" Padding="18,14" Margin="0,8,0,0" Background="#0DFFFFFF" BorderBrush="#20FFFFFF" BorderThickness="1">
          <StackPanel>
            <TextBlock Text="Z-ROX (menu de trapaças)" FontSize="14" FontWeight="Bold" Foreground="White"/>
            <TextBlock Text="No jogo: F4 ou RB + D-pad esquerda. Só para um jogador." Foreground="#B9A8D0" FontSize="12" TextWrapping="Wrap" Margin="0,3,0,0"/>
            <TextBlock x:Name="ZroxArq" Foreground="#E0D6EE" FontSize="12" Margin="0,6,0,8" TextWrapping="Wrap"/>
            <CheckBox x:Name="ZroxAuto" Margin="0,0,0,10"/>
            <WrapPanel>
              <Button x:Name="ZroxEscolher" Content="Escolher Z-ROX.exe"/>
              <Button x:Name="ZroxAbrir" Content="Abrir agora"/>
              <Button x:Name="ZroxBaixar" Content="Página de download"/>
            </WrapPanel>
          </StackPanel>
        </Border>

        <Border CornerRadius="12" Padding="18,14" Margin="0,8,0,0" Background="#0DFFFFFF" BorderBrush="#20FFFFFF" BorderThickness="1">
          <StackPanel>
            <TextBlock Text="Coop local (4PlayersCoop)" FontSize="14" FontWeight="Bold" Foreground="White"/>
            <TextBlock Text="Vários jogadores no mesmo PC. Roda numa pasta separada. No jogo: F8 ou L3 + R3." Foreground="#B9A8D0" FontSize="12" TextWrapping="Wrap" Margin="0,3,0,0"/>
            <TextBlock x:Name="CoopDir" Foreground="#E0D6EE" FontSize="12" Margin="0,6,0,8" TextWrapping="Wrap"/>
            <WrapPanel>
              <Button x:Name="CoopJogar" Content="Jogar Coop"/>
              <Button x:Name="CoopEscolher" Content="Escolher pasta do coop"/>
              <Button x:Name="CoopSaveVodka" Content="Copiar save do VODKA"/>
              <Button x:Name="CoopSaveCnf" Content="Copiar save do CNF"/>
              <Button x:Name="CoopBaixar" Content="Página de download"/>
            </WrapPanel>
          </StackPanel>
        </Border>

      </StackPanel>
    </StackPanel>
    </ScrollViewer>
  </Border>
</Grid>
'@
$painelMods = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xamlMods))
$m = @{}
foreach ($n in 'NmTitulo', 'NmCartao', 'NmEstado', 'NmExplica', 'NmLista', 'NmOutros', 'NmInstalar', 'NmTraduzir', 'NmLigado', 'NmPasta', 'BtnAvancado', 'PainelAvancado', 'Fechar', 'VmStatus', 'VmJogar', 'VmCriar', 'VmKerosene', 'VmBaixar', 'ZroxArq', 'ZroxAuto', 'ZroxEscolher', 'ZroxAbrir', 'ZroxBaixar', 'CoopDir', 'CoopJogar', 'CoopEscolher', 'CoopSaveVodka', 'CoopSaveCnf', 'CoopBaixar', 'Aviso') { $m[$n] = $painelMods.FindName($n) }
$estiloLink = $janela.FindResource('Link'); $estiloSel = $janela.FindResource('Seletor')
$m.Fechar.Style = $estiloLink
foreach ($n in 'NmInstalar', 'NmTraduzir', 'NmPasta', 'VmJogar', 'VmCriar', 'VmKerosene', 'ZroxEscolher', 'ZroxAbrir', 'CoopJogar', 'CoopEscolher', 'CoopSaveVodka', 'CoopSaveCnf') { $m[$n].Style = $estiloSel; $m[$n].Margin = '0,0,8,8' }
foreach ($n in 'VmBaixar', 'ZroxBaixar', 'CoopBaixar', 'BtnAvancado') { $m[$n].Style = $estiloLink }
$m.BtnAvancado.Margin = '-10,16,0,0'
$m.ZroxAuto.Style = $janela.FindResource('Chave'); $m.NmLigado.Style = $m.ZroxAuto.Style
$m.BtnAvancado.Add_Click({
    $abrir = $m.PainelAvancado.Visibility -ne 'Visible'
    $m.PainelAvancado.Visibility = $(if ($abrir) { 'Visible' } else { 'Collapsed' })
    $m.BtnAvancado.Content = $(if ($abrir) { 'Esconder opções avançadas' } else { 'Mostrar opções avançadas' })
})
# Cartao principal: o pacote "Imoveis" (Homestead + Wardrobe Studio + o carregador ViceHook) como uma coisa so.
# A chave liga/desliga todos os mods da pasta bin\mods do motor juntos (options.ini: mods = 1/0).
$ArqImoveis = 'homestead.dll', 'ViceHook.dll', 'UiKit.dll', 'WardrobeStudio.asi', 'WardrobeStudioArchives.dll'
function Get-EstadoImoveis {
    $d = Get-PastaModsNormal
    $casa = Test-Path -LiteralPath (Join-Path $d 'homestead.dll')
    $roupa = (Test-Path -LiteralPath (Join-Path $d 'WardrobeStudio-setup-state.json')) -and (Test-Path -LiteralPath (Join-Path $d 'ViceHook.dll'))
    $outros = @(Get-ChildItem -LiteralPath $d -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.dll', '.asi' -and $_.Name -notin $ArqImoveis } | ForEach-Object { $_.BaseName })
    @{ casa = $casa; roupa = $roupa; completo = ($casa -and $roupa); algum = ($casa -or $roupa); outros = $outros }
}
# Homestead ainda em ingles, na versao que o launcher sabe traduzir? (SHA-256 "original" do mods-ptbr\homestead-ptbr.patch)
function Test-FaltaTraduzir {
    try {
        $dll = Join-Path (Get-PastaModsNormal) 'homestead.dll'
        $patch = Join-Path $Raiz 'mods-ptbr\homestead-ptbr.patch'
        if (-not (Test-Path -LiteralPath $dll) -or -not (Test-Path -LiteralPath $patch)) { return $false }
        $l = Select-String -LiteralPath $patch -Pattern '^original ([0-9a-fA-F]{64})' | Select-Object -First 1
        return [bool]($l -and (Get-FileHash -LiteralPath $dll -Algorithm SHA256).Hash -eq $l.Matches[0].Groups[1].Value)
    } catch { return $false }
}
function Update-CartaoMods {
    $liga = Get-OpcaoMods $JogoDir
    $e = Get-EstadoImoveis
    $m.NmLigado.IsChecked = $liga
    $m.NmLigado.IsEnabled = $e.algum -or $e.outros.Count -or $liga
    $m.NmEstado.Text = $(if (-not $e.algum) { 'Imóveis' } elseif ($liga) { 'Imóveis ligado' } else { 'Imóveis desligado' })
    $m.NmExplica.Text = $(if (-not $e.algum) { 'Compre casas, mobilie, adote um pet e troque de roupa no guarda-roupa. Ainda não está instalado neste motor.' }
        elseif (-not $e.completo) { 'Falta uma parte. Clique em "Instalar Imóveis" para completar.' }
        elseif ($liga) { 'Casas, pets e guarda-roupa entram junto quando o jogo abrir.' }
        else { 'O jogo abre normal, sem casas nem guarda-roupa. Ligue para usar.' })
    $m.NmCartao.BorderBrush = $(if ($liga -and $e.algum) { $janela.FindResource('Accent') } else { New-Brush '#30FFFFFF' })
    $m.NmLista.Children.Clear()
    foreach ($p in @(@('Casas, móveis e pets', $e.casa), @('Guarda-roupa', $e.roupa))) {
        $b = New-Object Windows.Controls.Border
        $b.CornerRadius = 12; $b.Padding = '12,5'; $b.Margin = '0,0,8,8'
        $b.Background = New-Brush $(if ($p[1] -and $liga) { '#33FF2E88' } else { '#1AFFFFFF' })
        $t = New-Object Windows.Controls.TextBlock; $t.FontSize = 13; $t.FontWeight = 'SemiBold'
        $t.Text = $(if ($p[1]) { $p[0] } else { $p[0] + ' · não instalado' })
        $t.Foreground = New-Brush $(if ($p[1] -and $liga) { '#FFFFFF' } else { '#B9A8D0' })
        $b.Child = $t
        [void]$m.NmLista.Children.Add($b)
    }
    $m.NmOutros.Text = $(if ($e.outros.Count) { 'Também na pasta, e liga junto: ' + ($e.outros -join ', ') } else { '' })
    $m.NmOutros.Visibility = $(if ($e.outros.Count) { 'Visible' } else { 'Collapsed' })
    $m.NmInstalar.Visibility = $(if ($e.completo) { 'Collapsed' } else { 'Visible' })
    $m.NmInstalar.Content = $(if ($e.algum) { 'Completar Imóveis' } else { 'Instalar Imóveis' })
    $m.NmTraduzir.Visibility = $(if (Test-FaltaTraduzir) { 'Visible' } else { 'Collapsed' })
}
[Windows.Controls.Grid]::SetRowSpan($painelMods, 10); [Windows.Controls.Grid]::SetColumnSpan($painelMods, 10)
[void]$ui.Raiz.Children.Add($painelMods)

function Test-ZroxArq { $script:mods.zrox -and (Test-Path -LiteralPath $script:mods.zrox -PathType Leaf) }
function Test-VmPronta { Test-Path -LiteralPath (Join-Path $VodkaMods 'bin\launch.ps1') }
function Test-VmKerosene { Test-Path -LiteralPath (Join-Path $VodkaMods 'bin\mods\ViceHook.dll') }

# Mods no jogo normal: chave "mods" no options.ini do motor em uso, lida pelo bin\launch.ps1. Sem a chave = desligado.
function Get-PastaModsNormal { Join-Path $JogoDir 'bin\mods' }
function Get-OpcaoMods([string]$pasta) {
    $v = '0'
    try { foreach ($l in [IO.File]::ReadAllLines((Join-Path $pasta 'options.ini'))) { if ($l -match '^\s*mods\s*=\s*(\S+)') { $v = $matches[1] } } } catch {}
    $v -eq '1'
}
function Set-OpcaoMods([string]$pasta, [bool]$ligado) {
    $p = Join-Path $pasta 'options.ini'
    $val = $(if ($ligado) { '1' } else { '0' })
    $t = $(if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllText($p) } else { '' })
    $re = '(?m)^[ \t]*mods[ \t]*=.*?(?=\r?$)'
    if ([regex]::IsMatch($t, $re)) { $t = [regex]::Replace($t, $re, "mods = $val", 1) }
    elseif ($t.Trim()) { $t = $t.TrimEnd() + "`nmods = $val`n" }
    else { $t = "mods = $val`n" }
    [IO.File]::WriteAllText($p, $t, (New-Object Text.UTF8Encoding $false))
}
function Get-ModsNormais {
    $d = Get-PastaModsNormal
    if (-not (Test-Path -LiteralPath $d)) { return @() }
    @(Get-ChildItem -LiteralPath $d -File | Where-Object { $_.Extension -in '.dll', '.asi' } | ForEach-Object { $_.BaseName.Substring(0, 1).ToUpper() + $_.BaseName.Substring(1) })
}
function Update-BotaoMods { if ($btnMods) { $btnMods.Content = $(if (Get-OpcaoMods $JogoDir) { 'Mods · ligados' } else { 'Mods' }) } }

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
    $m.NmTitulo.Text = 'No jogo que você abre pelo botão Jogar  ·  ' + (Get-NomeMotor)
    Update-CartaoMods
    Update-BotaoMods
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
Update-BotaoMods

$m.NmLigado.Add_Click({
    try {
        $liga = [bool]$m.NmLigado.IsChecked
        Set-OpcaoMods $JogoDir $liga
        Update-CartaoMods; Update-BotaoMods
        $m.Aviso.Text = $(if (Get-Process larp -ErrorAction SilentlyContinue) { 'O jogo está aberto agora: a mudança vale quando ele abrir de novo.' } else { '' })
    } catch { $m.Aviso.Text = 'Não deu para salvar: ' + $_.Exception.Message; Update-Mods }
})
$m.NmInstalar.Add_Click({
    try {
        if (Get-Process larp -ErrorAction SilentlyContinue) { $m.Aviso.Text = 'Feche o jogo antes de instalar o Imóveis.'; return }
        Start-Process powershell.exe -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "{0}" -Pasta "{1}"' -f (Join-Path $Raiz 'instalar-imoveis.ps1'), $JogoDir)
        $m.Aviso.Text = 'Instalando na outra janela (uns 10 minutos). Quando terminar, feche e abra a janela Mods de novo.'
    } catch { $m.Aviso.Text = 'Não deu para instalar: ' + $_.Exception.Message }
})
$m.NmTraduzir.Add_Click({
    try {
        if (Get-Process larp -ErrorAction SilentlyContinue) { $m.Aviso.Text = 'Feche o jogo antes de traduzir.'; return }
        $p = Start-Process powershell.exe -WindowStyle Hidden -Wait -PassThru -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "{0}" -Pasta "{1}"' -f (Join-Path $Raiz 'mods-ptbr\aplicar-homestead-ptbr.ps1'), $JogoDir)
        Update-CartaoMods
        $m.Aviso.Text = $(if ($p.ExitCode -eq 0) { 'Pronto! As casas estão em português e os móveis giram de 5 em 5 graus (1 em 1 segurando LT ou Shift).' } else { 'Não deu para traduzir. O mod não mudou e continua funcionando em inglês.' })
    } catch { $m.Aviso.Text = 'Não deu para traduzir: ' + $_.Exception.Message }
})
$m.NmPasta.Add_Click({
    try { $d = Get-PastaModsNormal; New-Item -ItemType Directory -Force $d | Out-Null; Start-Process explorer.exe -ArgumentList ('"{0}"' -f $d) }
    catch { $m.Aviso.Text = $_.Exception.Message }
})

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
        Set-OpcaoMods $VodkaMods $true   # a copia e para brincar com mods: o launch.ps1 novo so carrega mods com "mods = 1"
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
