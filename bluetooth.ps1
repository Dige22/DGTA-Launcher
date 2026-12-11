# Tela de Bluetooth do modo TV (carregada pelo tv.ps1). A parte que fala com o Windows e o bluetooth.cs.
$btPainel = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml]@'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Background="#DD000000" Visibility="Collapsed">
  <Border Background="#F2160C26" BorderBrush="#30FFFFFF" BorderThickness="1" CornerRadius="18" Width="780" MaxHeight="760" Margin="0,30" VerticalAlignment="Center" Padding="34,26">
    <DockPanel>
      <DockPanel DockPanel.Dock="Top">
        <Button x:Name="X" DockPanel.Dock="Right" VerticalAlignment="Center"/>
        <TextBlock Text="Bluetooth" FontSize="32" FontWeight="Bold"/>
      </DockPanel>
      <TextBlock x:Name="Aviso" DockPanel.Dock="Top" FontSize="17" Foreground="#B9A8D0" Margin="0,4,0,12" TextWrapping="Wrap" MinHeight="46"/>
      <UniformGrid DockPanel.Dock="Top" Rows="1" Margin="-5,0,-5,10">
        <Button x:Name="Chave" Margin="5"/>
        <Button x:Name="Busca" Margin="5"/>
      </UniformGrid>
      <ScrollViewer VerticalScrollBarVisibility="Hidden" Height="400"><StackPanel x:Name="Lista"/></ScrollViewer>
    </DockPanel>
  </Border>
</Grid>
'@)))
$btAcao = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml]@'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Background="#B0000000" Visibility="Collapsed">
  <Border Background="#FF1E1032" BorderBrush="#40FFFFFF" BorderThickness="1" CornerRadius="18" Width="540" VerticalAlignment="Center" Padding="34,28">
    <StackPanel>
      <TextBlock x:Name="Titulo" FontSize="27" FontWeight="Bold" TextWrapping="Wrap" Margin="0,0,0,14"/>
      <Button x:Name="B1" Margin="0,5"/><Button x:Name="B2" Margin="0,5"/><Button x:Name="B3" Margin="0,18,0,0"/>
    </StackPanel>
  </Border>
</Grid>
'@)))
$btUi = @{}
foreach ($n in 'X', 'Aviso', 'Chave', 'Busca', 'Lista') { $btUi[$n] = $btPainel.FindName($n) }
foreach ($n in 'Titulo', 'B1', 'B2', 'B3') { $btUi[$n] = $btAcao.FindName($n) }
foreach ($n in 'X', 'Chave', 'Busca', 'B1', 'B2', 'B3') {
    $btUi[$n].Style = $tvEstilo
    $t = New-Object Windows.Controls.TextBlock; $t.FontSize = 21; $t.FontWeight = 'SemiBold'; $btUi[$n].Content = $t
}
$btUi.X.Content.Text = 'Fechar'; $btUi.X.Content.FontSize = 17
foreach ($x in $btPainel, $btAcao) { $ui.Raiz.Children.Insert($ui.Raiz.Children.IndexOf($tvCamada), $x) }      # embaixo do destaque do controle
$script:btLinhas = @{}; $script:btOrdem = ''; $script:btFaz = @(); $script:btPedido = ''

function Import-Bt {
    if ('DGTA.Bt' -as [type]) { return }
    $src = Join-Path $Raiz 'bluetooth.cs'; $dll = Join-Path $DadosRaiz 'bluetooth.dll'; $marca = "$dll.txt"
    $hash = (Get-FileHash $src).Hash
    if (-not (Test-Path $dll) -or -not (Test-Path $marca) -or (Get-Content $marca -TotalCount 1) -ne $hash) {
        $md = "$env:windir\System32\WinMetadata"
        $fac = { param($n) (Get-ChildItem "$env:windir\Microsoft.NET\assembly\GAC_MSIL\$n" -Recurse -Filter "$n.dll" | Select-Object -First 1).FullName }
        Remove-Item $dll -Force -ErrorAction SilentlyContinue
        # direto no compilador: o Add-Type nao aceita as bibliotecas .winmd do Windows
        $cp = New-Object System.CodeDom.Compiler.CompilerParameters (, [string[]]@('System.dll', 'System.Core.dll', "$md\Windows.Devices.winmd", "$md\Windows.Foundation.winmd",
            (& $fac 'System.Runtime.WindowsRuntime'), (& $fac 'System.Runtime'), (& $fac 'System.Runtime.InteropServices.WindowsRuntime'), (& $fac 'System.Threading.Tasks')))
        $cp.GenerateExecutable = $false; $cp.OutputAssembly = $dll
        $res = (New-Object Microsoft.CSharp.CSharpCodeProvider).CompileAssemblyFromSource($cp, [string[]]@([IO.File]::ReadAllText($src)))
        if ($res.Errors.HasErrors) { throw (($res.Errors | Where-Object { -not $_.IsWarning } | Select-Object -First 4 | ForEach-Object { "$($_.Line): $($_.ErrorText)" }) -join ' | ') }
        Set-Content $marca $hash
    }
    [void][Reflection.Assembly]::Load([IO.File]::ReadAllBytes($dll))      # da memoria: nao prende o arquivo
}
function Set-BtAviso([string]$t, [bool]$ruim) { Set-TvTexto $btUi.Aviso $t; $btUi.Aviso.Foreground = New-Brush $(if ($ruim) { '#FFB86B' } else { '#B9A8D0' }) }
function Show-Bluetooth {
    $btPainel.Visibility = 'Visible'; Set-BtAviso 'Abrindo...' $false
    $btUi.Chave.Content.Text = 'Bluetooth'; $btUi.Busca.Content.Text = 'Procurar aparelhos'; $btUi.Busca.IsEnabled = $false
    # deixa a tela aparecer antes: na primeira vez demora um pouco
    [void]$janela.Dispatcher.BeginInvoke([Action] {
        try { Import-Bt; [DGTA.Bt]::Abrir(); $btTimer.Start(); Update-Bt } catch { Set-BtAviso ('O Bluetooth não abriu: ' + $_.Exception.Message) $true }
    }, [Windows.Threading.DispatcherPriority]::ApplicationIdle)
}
function Hide-Bluetooth { $btTimer.Stop(); Hide-BtAcao; $btPainel.Visibility = 'Collapsed'; if ('DGTA.Bt' -as [type]) { [DGTA.Bt]::Fechar() } }

# Pergunta por cima da tela: titulo e ate dois botoes com o que cada um faz. O terceiro sempre cancela.
function Show-BtAcao([string]$titulo, $opcoes, [string]$sair = 'Cancelar') {
    $btUi.Titulo.Text = $titulo; $script:btFaz = @($opcoes)
    for ($i = 0; $i -lt 2; $i++) {
        $b = $btUi["B$($i + 1)"]
        if ($i -lt $script:btFaz.Count) { $b.Content.Text = $script:btFaz[$i].nome; $b.Visibility = 'Visible' } else { $b.Visibility = 'Collapsed' }
    }
    $btUi.B3.Content.Text = $sair; $btAcao.Visibility = 'Visible'
}
function Hide-BtAcao { $btAcao.Visibility = 'Collapsed'; if ($script:btPedido) { $script:btPedido = ''; [DGTA.Bt]::Responder($false) } }
function Invoke-BtAcao([int]$i) {
    $o = $script:btFaz[$i]; $script:btPedido = ''; $btAcao.Visibility = 'Collapsed'
    switch ($o.faz) {
        'conectar' { [DGTA.Bt]::Conectar($o.mac) }
        'desconectar' { [DGTA.Bt]::Desconectar($o.mac) }
        'remover?' { Show-BtAcao ("Remover $($o.aparelho)? Para usar de novo, vai ter que emparelhar.") @(@{ nome = 'Remover'; faz = 'remover'; mac = $o.mac }) }
        'remover' { [DGTA.Bt]::Remover($o.mac) }
        'desligar' { [DGTA.Bt]::Ligar($false) }
        'sim' { [DGTA.Bt]::Responder($true) }
    }
    Update-Bt
}
$btUi.B1.Add_Click({ Invoke-BtAcao 0 }); $btUi.B2.Add_Click({ Invoke-BtAcao 1 }); $btUi.B3.Add_Click({ Hide-BtAcao })
$btUi.X.Add_Click({ Hide-Bluetooth })
$btUi.Busca.Add_Click({ try { [DGTA.Bt]::Msg = ''; [DGTA.Bt]::Procurar(); Update-Bt } catch { Set-BtAviso $_.Exception.Message $true } })
$btUi.Chave.Add_Click({
    if (-not ('DGTA.Bt' -as [type])) { return }
    if ([DGTA.Bt]::Radio -eq 'desligado') { [DGTA.Bt]::Ligar($true) }
    elseif ([DGTA.Bt]::Radio -eq 'ligado') {
        $c = @([DGTA.Bt]::Lista() | Where-Object Conectado)
        if ($c.Count) { Show-BtAcao ('Desligar o Bluetooth? Vai desconectar: ' + (($c | ForEach-Object Nome) -join ', ') + '.') @(@{ nome = 'Desligar'; faz = 'desligar' }) } else { [DGTA.Bt]::Ligar($false) }
    }
    Update-Bt
})
function Select-BtAparelho([string]$mac) {
    $a = [DGTA.Bt]::Lista() | Where-Object Mac -eq $mac | Select-Object -First 1
    if (-not $a -or [DGTA.Bt]::Ocupado) { return }
    if (-not $a.Pareado) { [DGTA.Bt]::Conectar($mac); Update-Bt; return }
    $l = @($(if ($a.Conectado) { @{ nome = 'Desconectar'; faz = 'desconectar'; mac = $mac } } else { @{ nome = 'Conectar'; faz = 'conectar'; mac = $mac } }),
        @{ nome = 'Remover aparelho'; faz = 'remover?'; mac = $mac; aparelho = $a.Nome })
    $script:btUltimo = $script:btLinhas[$mac].btn; Show-BtAcao $a.Nome $l
}
function Get-BtIcone([string]$tipo) {
    if ($tipo -match 'Head|Earphone') { 0xE7F6 } elseif ($tipo -match 'Audio|Speaker') { 0xE7F5 } elseif ($tipo -match 'Gam|Joystick') { 0xE7FC }
    elseif ($tipo -match 'Keyboard') { 0xE765 } elseif ($tipo -match 'Mouse|Pointing') { 0xE962 } elseif ($tipo -match 'Phone') { 0xE8EA } else { 0xE702 }
}
function Update-Bt {
    $r = [DGTA.Bt]::Radio
    Set-TvTexto $btUi.Chave.Content $(switch ($r) { 'ligado' { 'Bluetooth: Ligado' } 'desligado' { 'Bluetooth: Desligado' } 'ausente' { 'Sem Bluetooth' } default { 'Um momento...' } })
    $btUi.Chave.Content.Foreground = New-Brush $(if ($r -eq 'ligado') { '#3DDC84' } else { '#FFFFFF' })
    $btUi.Busca.IsEnabled = ($r -eq 'ligado')
    Set-TvTexto $btUi.Busca.Content $(if ([DGTA.Bt]::Procurando) { 'Procurando...' } else { 'Procurar aparelhos' })
    $l = @([DGTA.Bt]::Lista())
    $m = [DGTA.Bt]::Msg
    if ($m) { Set-BtAviso $m ([DGTA.Bt]::MsgRuim) }
    elseif ($r -eq 'desligado') { Set-BtAviso 'Ligue o Bluetooth para ver os aparelhos.' $false }
    elseif ($r -eq 'ausente') { Set-BtAviso 'Este PC não tem Bluetooth, ou ele está desativado no Windows.' $true }
    elseif ($r -eq 'ligado') { Set-BtAviso 'Para um aparelho novo aparecer, coloque ele no modo de emparelhar (a luz fica piscando).' $false }
    foreach ($a in $l) {
        if (-not $script:btLinhas[$a.Mac]) {
            $b = New-Object Windows.Controls.Button; $b.Style = $tvEstilo; $b.Margin = '4,4'; $b.Tag = $a.Mac
            $d = New-Object Windows.Controls.DockPanel
            $s = New-Object Windows.Controls.TextBlock; $s.FontSize = 17; $s.VerticalAlignment = 'Center'; $s.Margin = '14,0,0,0'; [Windows.Controls.DockPanel]::SetDock($s, 'Right')
            $i = New-Object Windows.Controls.TextBlock; $i.FontFamily = 'Segoe MDL2 Assets'; $i.FontSize = 22; $i.Foreground = New-Brush '#FF9F43'; $i.VerticalAlignment = 'Center'; $i.Margin = '0,0,14,0'
            $t = New-Object Windows.Controls.TextBlock; $t.FontSize = 20; $t.FontWeight = 'SemiBold'; $t.VerticalAlignment = 'Center'; $t.TextTrimming = 'CharacterEllipsis'
            foreach ($x in $s, $i, $t) { [void]$d.Children.Add($x) }
            $b.Content = $d; $b.HorizontalContentAlignment = 'Stretch'
            $b.Add_Click({ param($s) try { Select-BtAparelho $s.Tag } catch { Set-BtAviso $_.Exception.Message $true } })
            $script:btLinhas[$a.Mac] = @{ btn = $b; estado = $s; icone = $i; nome = $t }
        }
        $q = $script:btLinhas[$a.Mac]
        Set-TvTexto $q.nome $a.Nome; Set-TvTexto $q.icone ([string][char](Get-BtIcone $a.Tipo))
        Set-TvTexto $q.estado $(if ([DGTA.Bt]::Ocupado -eq $a.Mac) { 'Um momento...' } elseif ($a.Conectado) { 'Conectado' } elseif ($a.Pareado) { 'Emparelhado' } else { 'Novo' })
        $q.estado.Foreground = New-Brush $(if ($a.Conectado) { '#3DDC84' } else { '#B9A8D0' })
    }
    $ordem = ($l | ForEach-Object Mac) -join ','
    if ($ordem -ne $script:btOrdem) {
        $script:btOrdem = $ordem
        $btUi.Lista.Children.Clear()
        foreach ($a in $l) { [void]$btUi.Lista.Children.Add($script:btLinhas[$a.Mac].btn) }
    }
    $p = [DGTA.Bt]::Pedido
    if ($p -and $p -ne $script:btPedido) { $script:btPedido = $p; Show-BtAcao $p @(@{ nome = 'Sim, é o mesmo'; faz = 'sim' }) 'Não' }
    elseif (-not $p -and $script:btPedido) { $script:btPedido = ''; $btAcao.Visibility = 'Collapsed' }
}
$btTimer = New-Object Windows.Threading.DispatcherTimer; $btTimer.Interval = [TimeSpan]::FromMilliseconds(400)
$script:btVez = 0
$btTimer.Add_Tick({ try { if ((++$script:btVez) % 8 -eq 0) { [DGTA.Bt]::Atualizar() }; Update-Bt } catch {} })
$janela.Add_Closed({ if ('DGTA.Bt' -as [type]) { [DGTA.Bt]::Fechar() } })
