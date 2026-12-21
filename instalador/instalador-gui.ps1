# Janela do instalador do Painel de Skills. O trabalho é feito por instalar.ps1, que roda escondido.
param([string]$Raiz = $env:USERPROFILE, [switch]$Teste, [string]$AutoTest)

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$Here   = Split-Path -Parent $MyInvocation.MyCommand.Path
$Engine = Join-Path $Here 'instalar.ps1'
$PS     = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

$Steps = @(
    'Conferir o computador e o pacote', 'Node.js', 'GitHub CLI', 'Painel de Skills', 'Plugins auditados',
    'Biblioteca MengTo', 'Configurações do Claude Code', 'Instalar os plugins no Claude', 'Atalhos', 'Verificação final')

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Instalar Painel de Skills" Width="720" Height="660" ResizeMode="CanMinimize"
        WindowStartupLocation="CenterScreen" Background="White" FontFamily="Segoe UI" FontSize="14">
  <Window.Resources>
    <Style x:Key="Btn" TargetType="Button">
      <Setter Property="Background" Value="#E5E5E5"/><Setter Property="BorderThickness" Value="2"/>
      <Setter Property="BorderBrush" Value="Transparent"/><Setter Property="Padding" Value="22,6"/>
      <Setter Property="Margin" Value="10,0,0,0"/><Setter Property="Cursor" Value="Hand"/><Setter Property="MinWidth" Value="110"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="B" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}">
            <ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="Center"/></Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="BorderBrush" Value="#999"/></Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Accent" TargetType="Button" BasedOn="{StaticResource Btn}">
      <Setter Property="Background" Value="#0078D4"/><Setter Property="Foreground" Value="White"/>
    </Style>
  </Window.Resources>
  <DockPanel>
    <!-- Cabeçalho -->
    <Border DockPanel.Dock="Top" Background="#0078D4" Padding="28,20">
      <StackPanel Orientation="Horizontal">
        <TextBlock Text="&#xEA86;" FontFamily="Segoe MDL2 Assets" FontSize="36" Foreground="White" VerticalAlignment="Center"/>
        <StackPanel Margin="18,0,0,0">
          <TextBlock Text="Painel de Skills do Claude" FontSize="24" FontFamily="Segoe UI Light" Foreground="White"/>
          <TextBlock x:Name="Sub" Text="Instalação" Foreground="#DDEEFF"/>
        </StackPanel>
      </StackPanel>
    </Border>
    <!-- Rodapé -->
    <Border DockPanel.Dock="Bottom" Background="#F3F3F3" Padding="24,14">
      <DockPanel>
        <TextBlock x:Name="Foot" Foreground="#666" FontSize="12" VerticalAlignment="Center"/>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
          <Button x:Name="BtnLog" Content="Ver log" Style="{StaticResource Btn}" Visibility="Collapsed"/>
          <Button x:Name="BtnCancel" Content="Cancelar" Style="{StaticResource Btn}"/>
          <Button x:Name="BtnMain" Content="Instalar" Style="{StaticResource Accent}"/>
        </StackPanel>
      </DockPanel>
    </Border>
    <Grid Margin="32,22,32,10">
      <!-- Página 1: boas-vindas -->
      <StackPanel x:Name="P1">
        <TextBlock Text="O que vai ser instalado" FontSize="18" FontFamily="Segoe UI Semilight" Margin="0,0,0,12"/>
        <TextBlock TextWrapping="Wrap" LineHeight="23">
          • O painel, com atalho no desktop e no Menu Iniciar.<LineBreak/>
          • 11 plugins auditados, com versões fixas e configurações seguras.<LineBreak/>
          • A sua biblioteca de skills (minhas-skills).<LineBreak/>
          • Node.js e GitHub CLI, na sua pasta de usuário.
        </TextBlock>
        <CheckBox x:Name="ChkMengTo" IsChecked="True" Margin="0,18,0,0">
          <TextBlock TextWrapping="Wrap">Baixar as 301 skills do MengTo (218 MB). Elas começam desligadas.</TextBlock>
        </CheckBox>
        <TextBlock TextWrapping="Wrap" Foreground="#555" FontSize="12.5" Margin="0,22,0,0" LineHeight="19">
          Não precisa de administrador. Cada download tem o SHA-256 conferido. Se algo não bater, a instalação para.
          Os apps de desktop ficam no painel, em Apps.
        </TextBlock>
      </StackPanel>
      <!-- Página 2: progresso -->
      <DockPanel x:Name="P2" Visibility="Collapsed">
        <StackPanel DockPanel.Dock="Top">
          <TextBlock x:Name="Now" FontSize="16" Margin="0,0,0,8"/>
          <ProgressBar x:Name="Bar" Height="6" Maximum="10" Foreground="#0078D4" Background="#E5E5E5" BorderThickness="0" Margin="0,0,0,14"/>
        </StackPanel>
        <Expander x:Name="Det" DockPanel.Dock="Bottom" Header="Mostrar detalhes" Margin="0,8,0,0">
          <TextBox x:Name="LogBox" Height="96" IsReadOnly="True" FontFamily="Consolas" FontSize="11.5" VerticalScrollBarVisibility="Auto" TextWrapping="Wrap" BorderThickness="1" BorderBrush="#DDD"/>
        </Expander>
        <ItemsControl x:Name="StepList"/>
      </DockPanel>
      <!-- Página 3: fim -->
      <StackPanel x:Name="P3" Visibility="Collapsed">
        <StackPanel Orientation="Horizontal" Margin="0,4,0,14">
          <TextBlock x:Name="EndIcon" FontFamily="Segoe MDL2 Assets" FontSize="34" VerticalAlignment="Center"/>
          <TextBlock x:Name="EndTitle" FontSize="22" FontFamily="Segoe UI Semilight" Margin="14,0,0,0" VerticalAlignment="Center"/>
        </StackPanel>
        <TextBlock x:Name="EndText" TextWrapping="Wrap" LineHeight="22"/>
        <TextBlock x:Name="EndWarn" TextWrapping="Wrap" Foreground="#9D5D00" Margin="0,12,0,0" LineHeight="20"/>
        <CheckBox x:Name="ChkOpen" Content="Abrir o painel agora" IsChecked="True" Margin="0,18,0,0"/>
      </StackPanel>
    </Grid>
  </DockPanel>
</Window>
'@

$w = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$ui = @{}
foreach ($n in 'Sub', 'Foot', 'BtnLog', 'BtnCancel', 'BtnMain', 'P1', 'P2', 'P3', 'ChkMengTo', 'Now', 'Bar', 'Det', 'LogBox', 'StepList', 'EndIcon', 'EndTitle', 'EndText', 'EndWarn', 'ChkOpen') { $ui[$n] = $w.FindName($n) }
$conv = New-Object System.Windows.Media.BrushConverter

# Linhas da lista de passos
$script:Rows = @()
foreach ($s in $Steps) {
    $sp = New-Object System.Windows.Controls.StackPanel; $sp.Orientation = 'Horizontal'; $sp.Margin = '0,0,0,5'
    $ic = New-Object System.Windows.Controls.TextBlock; $ic.FontFamily = 'Segoe MDL2 Assets'; $ic.Width = 28; $ic.Text = [string][char]0xE91F; $ic.Foreground = $conv.ConvertFromString('#C8C8C8'); $ic.VerticalAlignment = 'Center'
    $tx = New-Object System.Windows.Controls.TextBlock; $tx.Text = $s; $tx.Foreground = $conv.ConvertFromString('#888')
    [void]$sp.Children.Add($ic); [void]$sp.Children.Add($tx)
    [void]$ui.StepList.Items.Add($sp)
    $script:Rows += , @($ic, $tx)
}
function Set-Row($i, $state) {
    if ($i -lt 0 -or $i -ge $script:Rows.Count) { return }
    $ic, $tx = $script:Rows[$i]
    switch ($state) {
        'run'  { $ic.Text = [string][char]0xE768; $ic.Foreground = $conv.ConvertFromString('#0078D4'); $tx.Foreground = $conv.ConvertFromString('#000'); $tx.FontWeight = 'SemiBold' }
        'ok'   { $ic.Text = [string][char]0xE73E; $ic.Foreground = $conv.ConvertFromString('#107C10'); $tx.Foreground = $conv.ConvertFromString('#000'); $tx.FontWeight = 'Normal' }
        'warn' { $ic.Text = [string][char]0xE7BA; $ic.Foreground = $conv.ConvertFromString('#CA5010'); $tx.FontWeight = 'Normal' }
        'err'  { $ic.Text = [string][char]0xE711; $ic.Foreground = $conv.ConvertFromString('#C42B1C'); $tx.FontWeight = 'Normal' }
    }
}

$script:State = 'welcome'; $script:Proc = $null; $script:PF = $null; $script:Pos = 0
$script:Cur = -1; $script:CurWarn = $false; $script:Warns = @(); $script:LogPath = $null; $script:Err = $null

function Show-End($ok) {
    $script:State = 'end'
    $ui.P2.Visibility = 'Collapsed'; $ui.P3.Visibility = 'Visible'
    $ui.Foot.Text = ''; $ui.BtnCancel.Visibility = 'Collapsed'; $ui.BtnMain.Content = 'Concluir'; $ui.BtnMain.IsEnabled = $true
    $ui.BtnLog.Visibility = if ($script:LogPath) { 'Visible' } else { 'Collapsed' }
    if ($ok) {
        $ui.Sub.Text = 'Instalação concluída'
        $ui.EndIcon.Text = [string][char]0xE930; $ui.EndIcon.Foreground = $conv.ConvertFromString('#107C10')
        $ui.EndTitle.Text = 'Tudo pronto'
        $ui.EndText.Text = "Feche e abra o app do Claude para carregar os plugins.`nPara publicar a sua biblioteca no GitHub, use o painel: Minha biblioteca > Publicar."
        if ($script:Warns.Count) { $ui.EndWarn.Text = "Avisos:`n• " + ($script:Warns -join "`n• ") }
    } else {
        $ui.Sub.Text = 'A instalação parou'
        $ui.EndIcon.Text = [string][char]0xEA39; $ui.EndIcon.Foreground = $conv.ConvertFromString('#C42B1C')
        $ui.EndTitle.Text = 'Não foi possível terminar'
        $ui.EndText.Text = "$($script:Err)`n`nNada foi apagado. Corrija o problema e abra o instalador de novo. Ele continua de onde parou."
        $ui.ChkOpen.Visibility = 'Collapsed'
    }
}

function Read-Progress {
    if (-not (Test-Path $script:PF)) { return }
    $fs = [IO.File]::Open($script:PF, 'Open', 'Read', 'ReadWrite')
    try {
        if ($fs.Length -le $script:Pos) { return }
        $fs.Seek($script:Pos, 'Begin') | Out-Null
        $buf = New-Object byte[] ($fs.Length - $script:Pos)
        $n = $fs.Read($buf, 0, $buf.Length)
        $text = [Text.Encoding]::UTF8.GetString($buf, 0, $n)
        $last = $text.LastIndexOf("`n"); if ($last -lt 0) { return }
        $script:Pos += [Text.Encoding]::UTF8.GetByteCount($text.Substring(0, $last + 1))
        foreach ($line in $text.Substring(0, $last).Split("`n")) {
            $line = $line.TrimEnd("`r"); if (-not $line) { continue }
            $k, $rest = $line.Split('|', 2)
            switch ($k) {
                'STEP' {
                    $num, $title = $rest.Split('|', 2)
                    if ($script:Cur -ge 0) { Set-Row $script:Cur $(if ($script:CurWarn) { 'warn' } else { 'ok' }) }
                    $script:Cur = [int]$num - 1; $script:CurWarn = $false
                    Set-Row $script:Cur 'run'; $ui.Now.Text = $title; $ui.Bar.Value = [int]$num - 1
                    $ui.LogBox.AppendText("`n[$num/10] $title`n")
                }
                'OK'   { $ui.LogBox.AppendText("  ✓ $rest`n") }
                'INFO' { $ui.LogBox.AppendText("    $rest`n") }
                'WARN' { $ui.LogBox.AppendText("  ! $rest`n"); $script:CurWarn = $true; $script:Warns += $rest }
                'ERR'  { $ui.LogBox.AppendText("  ✗ $rest`n"); $script:Err = $rest; Set-Row $script:Cur 'err' }
                'DONE' {
                    $code, $script:LogPath = $rest.Split('|', 2)
                    if ($code -eq '0') { Set-Row $script:Cur $(if ($script:CurWarn) { 'warn' } else { 'ok' }); $ui.Bar.Value = 10 }
                    $script:Timer.Stop(); Show-End ($code -eq '0')
                }
            }
            $ui.LogBox.ScrollToEnd()
        }
    } finally { $fs.Close() }
}

$script:Timer = New-Object System.Windows.Threading.DispatcherTimer
$script:Timer.Interval = [TimeSpan]::FromMilliseconds(250)
$script:Timer.Add_Tick({
    Read-Progress
    if ($script:State -eq 'running' -and $script:Proc.HasExited) {
        Start-Sleep -Milliseconds 300; Read-Progress
        if ($script:State -eq 'running') { $script:Timer.Stop(); if (-not $script:Err) { $script:Err = 'O instalador fechou sem terminar.' }; Show-End $false }
    }
})

function Start-Install {
    $script:State = 'running'
    $ui.P1.Visibility = 'Collapsed'; $ui.P2.Visibility = 'Visible'
    $ui.Sub.Text = 'Instalando...'; $ui.BtnMain.IsEnabled = $false; $ui.BtnMain.Content = 'Instalando...'
    $ui.Foot.Text = 'Pode levar alguns minutos, por causa dos downloads.'
    $script:PF = Join-Path $env:TEMP ("painel-progresso-" + [guid]::NewGuid().ToString('N') + '.txt')
    [IO.File]::WriteAllText($script:PF, '')
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$Engine`"", '-Silencioso', '-ProgressFile', "`"$($script:PF)`"", '-Raiz', "`"$Raiz`"")
    if (-not $ui.ChkMengTo.IsChecked) { $a += '-SemMengTo' }
    if ($Teste) { $a += '-Teste' }
    $script:Proc = Start-Process $PS -ArgumentList $a -WindowStyle Hidden -PassThru
    $script:Timer.Start()
}

$ui.BtnMain.Add_Click({
    switch ($script:State) {
        'welcome' { Start-Install }
        'end' {
            if ($ui.ChkOpen.IsChecked -and $ui.ChkOpen.Visibility -eq 'Visible' -and -not $Teste) {
                $panel = Join-Path $Raiz 'tools\painel-skills\PainelSkills.ps1'
                Start-Process $PS -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$panel`"" -WindowStyle Hidden
            }
            $w.Close()
        }
    }
})
$ui.BtnCancel.Add_Click({ $w.Close() })
$ui.BtnLog.Add_Click({ if ($script:LogPath) { Start-Process notepad.exe -ArgumentList "`"$($script:LogPath)`"" } })
$w.Add_Closing({
    param($s, $e)
    if ($script:State -eq 'running') {
        $r = [System.Windows.MessageBox]::Show('A instalação ainda está rodando. Parar agora?', 'Instalar Painel de Skills', 'YesNo', 'Warning')
        if ($r -ne 'Yes') { $e.Cancel = $true; return }
        try { Stop-Process -Id $script:Proc.Id -Force } catch {}
    }
    if ($script:PF -and (Test-Path $script:PF)) { Remove-Item $script:PF -ErrorAction SilentlyContinue }
})

if ($AutoTest) { . $AutoTest } else { [void]$w.ShowDialog() }
