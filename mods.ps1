# Tela Mods do DGTA Launcher: so liga e desliga os mods do jogo aberto pelo botao Jogar. Carregado pelo CNF-Launcher.ps1.
# Cada chave muda uma linha do options.ini do motor em uso, lida pelo bin\launch.ps1 quando o jogo abre (sem a linha = desligado):
#   Imoveis (mods = 1/0): os mods da pasta bin\mods (Homestead + Wardrobe Studio, instalados pelo instalar-imoveis.ps1).
#   Coop (coop = 1/0): o 4PlayersCoop da pasta bin\runtime\shvi. So existe no DGelo (vem no pacote dele).
# Ligar um mod que ainda nao esta no PC baixa e instala sozinho, sem janela: o andamento aparece no proprio cartao.

. (Join-Path $Raiz 'opcoes-mods.ps1')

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
          <Button x:Name="NmTraduzir" Content="Traduzir para português" HorizontalAlignment="Left" Visibility="Collapsed"/>
        </StackPanel>
      </Border>

      <Border x:Name="CoCartao" CornerRadius="14" Padding="22,20" Margin="0,12,0,0" Background="#14FFFFFF" BorderBrush="#30FFFFFF" BorderThickness="1.5">
        <DockPanel>
          <CheckBox x:Name="CoLigado" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="16,0,0,0">
            <CheckBox.LayoutTransform><ScaleTransform ScaleX="1.35" ScaleY="1.35"/></CheckBox.LayoutTransform>
          </CheckBox>
          <StackPanel>
            <TextBlock x:Name="CoEstado" FontSize="20" FontWeight="Bold" Foreground="White"/>
            <TextBlock x:Name="CoExplica" Foreground="#B9A8D0" FontSize="12.5" TextWrapping="Wrap" Margin="0,4,0,0"/>
          </StackPanel>
        </DockPanel>
      </Border>

      <TextBlock x:Name="Aviso" Foreground="#FFB86B" FontSize="12.5" Margin="2,10,0,0" TextWrapping="Wrap"/>
      <TextBlock Foreground="#B9A8D0" FontSize="12" Margin="2,2,0,0" TextWrapping="Wrap"
                 Text="Ligue o que quiser e abra o jogo pelo botão Jogar. O save é sempre o mesmo. Se algo der errado, é só desligar aqui."/>
    </StackPanel>
    </ScrollViewer>
  </Border>
</Grid>
'@
$painelMods = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xamlMods))
$m = @{}
foreach ($n in 'NmTitulo', 'NmCartao', 'NmEstado', 'NmExplica', 'NmLista', 'NmOutros', 'NmTraduzir', 'NmLigado', 'CoCartao', 'CoLigado', 'CoEstado', 'CoExplica', 'Fechar', 'Aviso') { $m[$n] = $painelMods.FindName($n) }
$estiloLink = $janela.FindResource('Link'); $estiloSel = $janela.FindResource('Seletor')
$m.Fechar.Style = $estiloLink
$m.NmTraduzir.Style = $estiloSel; $m.NmTraduzir.Margin = '0,4,0,0'
foreach ($n in 'NmLigado', 'CoLigado') { $m[$n].Style = $janela.FindResource('Chave') }
# Cartao principal: o pacote "Imoveis" (Homestead + Wardrobe Studio + o carregador ViceHook) como uma coisa so.
# A chave liga/desliga todos os mods da pasta bin\mods do motor juntos (options.ini: mods = 1/0).
$ArqImoveis = 'homestead.dll', 'ViceHook.dll', 'UiKit.dll', 'WardrobeStudio.asi', 'WardrobeStudioArchives.dll'
function Get-EstadoImoveis {
    $d = Get-PastaModsNormal
    $casa = Test-Path -LiteralPath (Join-Path $d 'homestead.dll')
    $roupa = (Test-Path -LiteralPath (Join-Path $d 'WardrobeStudio-setup-state.json')) -and (Test-Path -LiteralPath (Join-Path $d 'ViceHook.dll'))
    $outros = @(Get-ChildItem -LiteralPath $d -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.dll', '.asi' -and $_.Name -notin $ArqImoveis } | ForEach-Object { $_.BaseName })
    # o guarda-roupa mora na pasta do jogo, que e uma so: instalado por outro motor, aqui ficam so as casas e os pets
    $roupaFora = $false
    if (-not $roupa) { try { $roupaFora = Test-Path -LiteralPath (Join-Path ((Get-Content -LiteralPath (Join-Path $JogoDir 'game-dir.txt') -TotalCount 1).Trim()) 'pack\wardrobe000') } catch {} }
    @{ falta = -not ($casa -and ($roupa -or $roupaFora)); casa = $casa; roupa = $roupa; completo = ($casa -and $roupa); algum = ($casa -or $roupa); outros = $outros }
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
    $m.NmLigado.IsEnabled = -not $script:modInst
    $inst = $script:modInst -and $script:modInst.qual -eq 'imoveis'
    if ($inst) { $m.NmLigado.IsChecked = $true }
    $m.NmEstado.Text = $(if ($inst) { 'Instalando Imóveis...' } elseif (-not $e.algum) { 'Imóveis' } elseif ($liga) { 'Imóveis ligado' } else { 'Imóveis desligado' })
    $m.NmExplica.Text = $(if ($inst) { $script:modInst.texto }
        elseif (-not $e.algum) { 'Compre casas, mobilie, adote um pet e troque de roupa no guarda-roupa. Ligue para baixar e instalar sozinho (uns 10 minutos).' }
        elseif ($e.falta) { 'Falta uma parte. Desligue e ligue a chave para baixar o resto.' }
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
    $m.NmTraduzir.Visibility = $(if (Test-FaltaTraduzir) { 'Visible' } else { 'Collapsed' })
}
function Update-CartaoCoop {
    $dg = $Motor -eq 'dgelo'
    $tem = $dg -and (Test-TemCoop $JogoDir)
    $liga = $tem -and (Get-OpcaoMods $JogoDir 'coop')
    $inst = $script:modInst -and $script:modInst.qual -eq 'coop'
    $m.CoLigado.IsChecked = $liga -or $inst
    $m.CoLigado.IsEnabled = $dg -and -not $script:modInst
    $m.CoEstado.Text = $(if ($inst) { 'Instalando Coop...' } elseif (-not $tem) { 'Coop' } elseif ($liga) { 'Coop ligado' } else { 'Coop desligado' })
    $m.CoExplica.Text = $(if ($inst) { $script:modInst.texto }
        elseif (-not $dg) { 'Dois jogadores no mesmo PC. Funciona no DGelo: escolha o motor DGELO na tela inicial para usar.' }
        elseif (-not $tem) { 'Dois jogadores no mesmo PC. Ligue para baixar sozinho: vem na versão nova do DGelo (uns 17 MB). Na primeira vez o jogo prepara os shaders de novo, e isso pode demorar.' }
        elseif ($liga) { 'No jogo, ligue o controle 2 e aperte Start: a Lucia entra ao seu lado. Para sair, segure Start.' }
        else { 'O jogo abre normal, para um jogador. Ligue para jogar em dois no mesmo PC.' })
    $m.CoCartao.BorderBrush = $(if ($liga -or $inst) { $janela.FindResource('Accent') } else { New-Brush '#30FFFFFF' })
}

# ---------- Instalar sozinho ao ligar a chave ----------
$script:modInst = $null   # o que esta instalando agora: @{ qual; proc; log; texto }
$script:modTimer = New-Object Windows.Threading.DispatcherTimer; $script:modTimer.Interval = [TimeSpan]::FromMilliseconds(700)
function Start-InstalarMod([string]$qual) {
    if (Get-Process larp -ErrorAction SilentlyContinue) { $m.Aviso.Text = 'Feche o jogo antes: o mod ainda vai ser baixado e instalado.'; Update-Mods; return }
    if ($script:updProc -or $script:modInst) { $m.Aviso.Text = 'Espere terminar a instalação que está rodando.'; Update-Mods; return }
    $log = Join-Path $Dados "instalar-$qual.log"
    New-Item -ItemType Directory -Force $Dados | Out-Null
    Remove-Item -LiteralPath $log, $UpdStatus, (Join-Path $Dados 'coop-erro.txt') -Force -ErrorAction SilentlyContinue
    $arg = $(if ($qual -eq 'coop') { '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Pasta "{1}" -Dados "{2}"' -f (Join-Path $Raiz 'instalar-coop.ps1'), $JogoDir, $Dados }
        else { '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Pasta "{1}" -Automatico' -f (Join-Path $Raiz 'instalar-imoveis.ps1'), $JogoDir })
    $p = Start-Process powershell.exe -ArgumentList $arg -WindowStyle Hidden -RedirectStandardOutput $log -PassThru
    $null = $p.Handle   # sem isto o ExitCode vem vazio
    $script:modInst = @{ qual = $qual; proc = $p; log = $log; texto = 'Começando...' }
    $m.Aviso.Text = ''
    $ui.BtnJogar.IsEnabled = $false
    Update-Mods
    $script:modTimer.Start()
}
function Read-LogMod([string]$arq) {
    # o instalador ainda esta escrevendo: abre sem travar o arquivo. A saida vem na pagina de codigo do console.
    try { $f = [IO.File]::Open($arq, 'Open', 'Read', 'ReadWrite'); try { (New-Object IO.StreamReader($f, [Text.Encoding]::GetEncoding([Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage))).ReadToEnd() } finally { $f.Close() } } catch { '' }
}
$script:modTimer.Add_Tick({
    try {
        $i = $script:modInst
        if (-not $i) { $this.Stop(); return }
        if (-not $i.proc.HasExited) {
            if ($i.qual -eq 'coop') {
                $st = Read-UpdJson $UpdStatus
                if ($st -and $st.mensagem) { $i.texto = [string]$st.mensagem + $(if ([double]$st.progresso -gt 0) { ' ({0:N0}%)' -f [double]$st.progresso } else { '' }) }
            } else {
                $etapa = @([regex]::Matches((Read-LogMod $i.log), '(?m)^([1-4])/4  ([^\r\n]+)')) | Select-Object -Last 1
                if ($etapa) { $i.texto = 'Etapa {0} de 4: {1}' -f $etapa.Groups[1].Value, $(switch ($etapa.Groups[1].Value) { '1' { 'guardando uma cópia dos seus saves' } '2' { 'casas, móveis e pets' } '3' { 'carregador dos mods' } default { 'guarda-roupa (é a parte mais demorada, uns 10 minutos)' } }) }
            }
            Update-CartaoMods; Update-CartaoCoop
            return
        }
        $this.Stop()
        $ok = $i.proc.ExitCode -eq 0
        $erro = ''
        if (-not $ok) {
            if ($i.qual -eq 'coop') { try { $erro = [IO.File]::ReadAllText((Join-Path $Dados 'coop-erro.txt')) } catch {} }
            else { $x = [regex]::Match((Read-LogMod $i.log), 'Nao deu certo: ([^\r\n]+)'); if ($x.Success) { $erro = $x.Groups[1].Value } }
        }
        $script:modInst = $null
        $ui.BtnJogar.IsEnabled = $true
        if ($i.qual -eq 'coop') { $ui.TxtSubtitulo.Text = 'Build de Xbox Series rodando no PC  ·  ' + (Get-NomeMotor); $ui.TxtAtualizarStatus.Text = ''; Update-PainelAtualizar }
        Update-Mods
        $m.Aviso.Text = $(if ($ok) { $(if ($i.qual -eq 'coop') { 'Coop instalado e ligado. Agora é só abrir o jogo.' } else { 'Imóveis instalado e ligado. Agora é só abrir o jogo.' }) }
            else { 'Não deu para instalar: ' + $(if ($erro) { $erro -replace '^Não deu certo: ' } else { 'a instalação parou antes de terminar. Ligue a chave para tentar de novo.' }) })
    } catch { $m.Aviso.Text = $_.Exception.Message }
})
[Windows.Controls.Grid]::SetRowSpan($painelMods, 10); [Windows.Controls.Grid]::SetColumnSpan($painelMods, 10)
[void]$ui.Raiz.Children.Add($painelMods)

function Get-PastaModsNormal { Join-Path $JogoDir 'bin\mods' }
function Update-BotaoMods { if ($btnMods) { $btnMods.Content = $(if ((Get-OpcaoMods $JogoDir) -or ((Test-TemCoop $JogoDir) -and (Get-OpcaoMods $JogoDir 'coop'))) { 'Mods · ligados' } else { 'Mods' }) } }

function Update-Mods {
    $m.NmTitulo.Text = 'No jogo que você abre pelo botão Jogar  ·  ' + (Get-NomeMotor)
    Update-CartaoMods
    Update-CartaoCoop
    Update-BotaoMods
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
        if ($liga -and (Get-EstadoImoveis).falta) { Start-InstalarMod 'imoveis'; return }
        Set-OpcaoMods $JogoDir $liga
        Update-CartaoMods; Update-BotaoMods
        $m.Aviso.Text = $(if (Get-Process larp -ErrorAction SilentlyContinue) { 'O jogo está aberto agora: a mudança vale quando ele abrir de novo.' } else { '' })
    } catch { $m.Aviso.Text = 'Não deu para salvar: ' + $_.Exception.Message; Update-Mods }
})
$m.CoLigado.Add_Click({
    try {
        if ($m.CoLigado.IsChecked -and -not (Test-TemCoop $JogoDir)) { Start-InstalarMod 'coop'; return }
        Set-OpcaoMods $JogoDir ([bool]$m.CoLigado.IsChecked) 'coop'
        Update-CartaoCoop; Update-BotaoMods
        $m.Aviso.Text = $(if (Get-Process larp -ErrorAction SilentlyContinue) { 'O jogo está aberto agora: a mudança vale quando ele abrir de novo.' } else { '' })
    } catch { $m.Aviso.Text = 'Não deu para salvar: ' + $_.Exception.Message; Update-Mods }
})
$m.NmTraduzir.Add_Click({
    try {
        if (Get-Process larp -ErrorAction SilentlyContinue) { $m.Aviso.Text = 'Feche o jogo antes de traduzir.'; return }
        $p = Start-Process powershell.exe -WindowStyle Hidden -Wait -PassThru -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "{0}" -Pasta "{1}"' -f (Join-Path $Raiz 'mods-ptbr\aplicar-homestead-ptbr.ps1'), $JogoDir)
        Update-CartaoMods
        $m.Aviso.Text = $(if ($p.ExitCode -eq 0) { 'Pronto! As casas estão em português e os móveis giram de 5 em 5 graus (1 em 1 segurando LT ou Shift).' } else { 'Não deu para traduzir. O mod não mudou e continua funcionando em inglês.' })
    } catch { $m.Aviso.Text = 'Não deu para traduzir: ' + $_.Exception.Message }
})
# Modo de teste (-CapturaPainel mods)
if ($CapturaPainel -eq 'mods') { Update-Mods; $painelMods.Visibility = 'Visible' }
