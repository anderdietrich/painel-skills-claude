# Painel de Skills do Claude Code (estilo Configurações do Windows)
# Plugins: liga/desliga, instala e desinstala. Apps: abre, instala, desinstala.
# Adicionar do GitHub: analisa a segurança antes de instalar.

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml

$ErrorActionPreference = 'Continue'
$ClaudeDir  = Join-Path $env:USERPROFILE '.claude'
$Settings   = Join-Path $ClaudeDir 'settings.json'
$Market     = Join-Path $ClaudeDir 'local-plugins'
$MarketJson = Join-Path $Market '.claude-plugin\marketplace.json'
$SkillsDir  = Join-Path $ClaudeDir 'skills'
$LibraryDir = Join-Path $ClaudeDir 'skill-library\mengto\agent-skills'
$Here       = Split-Path -Parent $MyInvocation.MyCommand.Path
$RegFile    = Join-Path $Here 'registro.json'
. (Join-Path $Here 'biblioteca.ps1')
$Staging    = Join-Path $Here 'staging'
$Downloads  = Join-Path $env:USERPROFILE 'Downloads\instaladores-verificados'
$Marker     = '.from-skill-library'
$MktName    = 'skills-locais'
$Utf8NoBom  = New-Object System.Text.UTF8Encoding($false)
$Gh         = @{ 'User-Agent' = 'painel-skills' }
$env:Path  += ";$env:USERPROFILE\tools\nodejs"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# ---------------- Utilidades ----------------
function Read-JsonFile($path) {
    if (-not (Test-Path $path)) { return $null }
    $raw = [IO.File]::ReadAllText($path).TrimStart([char]0xFEFF)
    if ([string]::IsNullOrWhiteSpace($raw)) { return $null }
    return $raw | ConvertFrom-Json
}
function Write-JsonFile($path, $obj) {
    if (Test-Path $path) { Copy-Item $path "$path.bak" -Force }
    [IO.File]::WriteAllText($path, ($obj | ConvertTo-Json -Depth 50), $Utf8NoBom)
}
function Get-ClaudeCli {
    $c = Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Claude-Data') -Recurse -Filter claude.exe -ErrorAction SilentlyContinue -Depth 6 |
        Where-Object { $_.FullName -match '\\claude-code\\' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($c) { return $c.FullName }
    $g = Get-Command claude -ErrorAction SilentlyContinue
    if ($g) { return $g.Source }
    return $null
}
function Invoke-Cli([string[]]$cliArgs) {
    $cli = Get-ClaudeCli
    if (-not $cli) { return 'Não achei o claude.exe.' }
    $out = & $cli @cliArgs 2>&1 | ForEach-Object { "$_" }
    return ($out -join "`n")
}
function Get-Registry {
    $r = Read-JsonFile $RegFile
    # Caminhos podem vir com %USERPROFILE% ou %LOCALAPPDATA% (registro público, sem o nome do usuário)
    foreach ($a in @($r.apps)) { foreach ($k in 'exe', 'installer') { if ($a.$k) { $a.$k = [Environment]::ExpandEnvironmentVariables($a.$k) } } }
    if (-not $r) { $r = [pscustomobject]@{ plugins = [pscustomobject]@{}; apps = @() } }
    if (-not $r.plugins) { $r | Add-Member plugins ([pscustomobject]@{}) -Force }
    if (-not $r.apps) { $r | Add-Member apps @() -Force }
    return $r
}
function Get-UninstallEntry($match) {
    Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                     'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                     'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -and $_.DisplayName -match $match } | Select-Object -First 1
}
function Get-AllUninstallNames {
    Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                     'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                     'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName } | ForEach-Object { $_.DisplayName } | Sort-Object -Unique
}
function Get-FrontmatterValue($file, $key) {
    try { foreach ($l in (Get-Content -LiteralPath $file -TotalCount 40 -Encoding UTF8)) { if ($l -match "^$key\s*:\s*(.+)$") { return $matches[1].Trim().Trim('"').Trim("'") } } } catch {}
    return ''
}
function Ask($text) {
    return ([System.Windows.MessageBox]::Show($text, 'Painel de Skills', 'YesNo', 'Question') -eq 'Yes')
}
function Say($text) { [void][System.Windows.MessageBox]::Show($text, 'Painel de Skills', 'OK', 'Information') }

# ---------------- Interface (XAML) ----------------
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Painel de Skills" Width="1180" Height="760" MinWidth="900" MinHeight="560"
        WindowStartupLocation="CenterScreen" Background="White" FontFamily="Segoe UI" FontSize="14">
  <Window.Resources>
    <Style x:Key="Toggle" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <StackPanel Orientation="Horizontal" Background="Transparent">
              <Border x:Name="Track" Width="44" Height="20" CornerRadius="10" BorderThickness="2" BorderBrush="#333333" Background="White">
                <Ellipse x:Name="Knob" Width="10" Height="10" Fill="#333333" HorizontalAlignment="Left" Margin="3,0,0,0"/>
              </Border>
              <TextBlock x:Name="Lbl" Text="Desativado" Margin="10,0,0,0" VerticalAlignment="Center" Width="80"/>
            </StackPanel>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Track" Property="Background" Value="#0078D4"/>
                <Setter TargetName="Track" Property="BorderBrush" Value="#0078D4"/>
                <Setter TargetName="Knob" Property="Fill" Value="White"/>
                <Setter TargetName="Knob" Property="HorizontalAlignment" Value="Right"/>
                <Setter TargetName="Knob" Property="Margin" Value="0,0,3,0"/>
                <Setter TargetName="Lbl" Property="Text" Value="Ativado"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter Property="Opacity" Value="0.4"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Btn" TargetType="Button">
      <Setter Property="Background" Value="#E5E5E5"/>
      <Setter Property="BorderThickness" Value="2"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Setter Property="Padding" Value="16,5"/>
      <Setter Property="Margin" Value="6,0,0,0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="B" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}">
              <ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="BorderBrush" Value="#999999"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Accent" TargetType="Button" BasedOn="{StaticResource Btn}">
      <Setter Property="Background" Value="#0078D4"/>
      <Setter Property="Foreground" Value="White"/>
    </Style>
    <Style x:Key="Nav" TargetType="RadioButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="B" Background="Transparent" Padding="12,0" Height="48">
              <Grid>
                <Border x:Name="Bar" Width="4" HorizontalAlignment="Left" Margin="-12,10,0,10" Background="#0078D4" Visibility="Collapsed"/>
                <ContentPresenter VerticalAlignment="Center"/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Background" Value="#DADADA"/></Trigger>
              <Trigger Property="IsChecked" Value="True"><Setter TargetName="Bar" Property="Visibility" Value="Visible"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Link" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#0067C0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Margin" Value="0,0,0,14"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
  </Window.Resources>

  <Grid>
    <Grid.ColumnDefinitions>
      <ColumnDefinition Width="300"/>
      <ColumnDefinition Width="*"/>
      <ColumnDefinition Width="260"/>
    </Grid.ColumnDefinitions>

    <!-- Navegação -->
    <Border Grid.Column="0" Background="#E6E6E6">
      <DockPanel>
        <StackPanel DockPanel.Dock="Top" Margin="0,8,0,0">
          <TextBlock Text="Configurações do Claude" FontSize="12" Margin="12,0,0,18"/>
          <Border BorderBrush="#7A7A7A" BorderThickness="2" Background="White" Margin="12,0,12,18" Height="34">
            <Grid>
              <TextBox x:Name="Search" BorderThickness="0" VerticalContentAlignment="Center" Padding="8,0,28,0" Background="Transparent"/>
              <TextBlock x:Name="SearchHint" Text="Localizar uma skill ou app" Foreground="#767676" Margin="10,0,0,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
              <TextBlock Text="&#xE721;" FontFamily="Segoe MDL2 Assets" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,8,0" Foreground="#555" IsHitTestVisible="False"/>
            </Grid>
          </Border>
          <TextBlock Text="Skills e apps" FontWeight="SemiBold" Margin="12,0,0,12"/>
          <RadioButton x:Name="NavLib" GroupName="nav" Style="{StaticResource Nav}">
            <StackPanel Orientation="Horizontal"><TextBlock Text="&#xE734;" FontFamily="Segoe MDL2 Assets" FontSize="16" Width="34" VerticalAlignment="Center"/><TextBlock Text="Minha biblioteca"/></StackPanel>
          </RadioButton>
          <RadioButton x:Name="NavPlugins" GroupName="nav" Style="{StaticResource Nav}" IsChecked="True">
            <StackPanel Orientation="Horizontal"><TextBlock Text="&#xEA86;" FontFamily="Segoe MDL2 Assets" FontSize="16" Width="34" VerticalAlignment="Center"/><TextBlock Text="Plugins e skills"/></StackPanel>
          </RadioButton>
          <RadioButton x:Name="NavMengTo" GroupName="nav" Style="{StaticResource Nav}">
            <StackPanel Orientation="Horizontal"><TextBlock Text="&#xE8F1;" FontFamily="Segoe MDL2 Assets" FontSize="16" Width="34" VerticalAlignment="Center"/><TextBlock Text="Biblioteca MengTo"/></StackPanel>
          </RadioButton>
          <RadioButton x:Name="NavApps" GroupName="nav" Style="{StaticResource Nav}">
            <StackPanel Orientation="Horizontal"><TextBlock Text="&#xE71D;" FontFamily="Segoe MDL2 Assets" FontSize="16" Width="34" VerticalAlignment="Center"/><TextBlock Text="Apps"/></StackPanel>
          </RadioButton>
          <RadioButton x:Name="NavAdd" GroupName="nav" Style="{StaticResource Nav}">
            <StackPanel Orientation="Horizontal"><TextBlock Text="&#xE710;" FontFamily="Segoe MDL2 Assets" FontSize="16" Width="34" VerticalAlignment="Center"/><TextBlock Text="Adicionar do GitHub"/></StackPanel>
          </RadioButton>
        </StackPanel>
        <TextBlock x:Name="Status" DockPanel.Dock="Bottom" TextWrapping="Wrap" Foreground="#444" FontSize="12" Margin="12,0,12,14" VerticalAlignment="Bottom"/>
      </DockPanel>
    </Border>

    <!-- Conteúdo -->
    <ScrollViewer x:Name="Scroll" Grid.Column="1" VerticalScrollBarVisibility="Auto" Padding="36,22,24,24">
      <StackPanel>
        <TextBlock x:Name="Title" FontSize="28" FontFamily="Segoe UI Light" Margin="0,0,0,18"/>

        <!-- Página: Minha biblioteca -->
        <StackPanel x:Name="PageLib" Visibility="Collapsed">
          <TextBlock TextWrapping="Wrap" Foreground="#555" Margin="0,0,0,6" Text="As suas skills. A pasta no seu computador é a fonte. Publicar envia a pasta para o seu repositório público no GitHub."/>
          <TextBlock x:Name="LibRepo" Foreground="#0067C0" Cursor="Hand" Margin="0,0,0,16"/>
          <StackPanel Orientation="Horizontal" Margin="0,0,0,22">
            <Button x:Name="BtnLibNew" Content="Nova skill" Style="{StaticResource Accent}" Margin="0"/>
            <Button x:Name="BtnLibPublish" Content="Publicar no GitHub" Style="{StaticResource Btn}" Margin="10,0,0,0"/>
            <Button x:Name="BtnLibFolder" Content="Abrir pasta" Style="{StaticResource Btn}" Margin="10,0,0,0"/>
          </StackPanel>
          <StackPanel x:Name="ListLib"/>
        </StackPanel>

        <!-- Página: Plugins -->
        <StackPanel x:Name="PagePlugins">
          <TextBlock TextWrapping="Wrap" Foreground="#555" Margin="0,0,0,18" Text="Ative ou desative cada plugin. A mudança vale na próxima sessão do Claude. Cada plugin ativo ocupa contexto."/>
          <StackPanel x:Name="ListPlugins"/>
        </StackPanel>

        <!-- Página: MengTo -->
        <StackPanel x:Name="PageMengTo" Visibility="Collapsed">
          <TextBlock TextWrapping="Wrap" Foreground="#555" Margin="0,0,0,12" Text="301 skills do MengTo/Skills, versão fixa d78598e. Todas começam desativadas. Ative só as que vai usar. Use a busca à esquerda."/>
          <CheckBox x:Name="OnlyOn" Content="Mostrar só as ativadas" Margin="0,0,0,16"/>
          <StackPanel x:Name="ListMengTo"/>
        </StackPanel>

        <!-- Página: Apps -->
        <StackPanel x:Name="PageApps" Visibility="Collapsed">
          <TextBlock TextWrapping="Wrap" Foreground="#555" Margin="0,0,0,18" Text="Apps de desktop. O instalador foi baixado do GitHub oficial e o SHA-256 foi conferido."/>
          <StackPanel x:Name="ListApps"/>
        </StackPanel>

        <!-- Página: Adicionar -->
        <StackPanel x:Name="PageAdd" Visibility="Collapsed">
          <TextBlock TextWrapping="Wrap" Foreground="#555" Margin="0,0,0,14" Text="Cole o link de um repositório do GitHub. O painel baixa o código, sem executar nada, e mostra uma análise de segurança. Só depois você decide se instala."/>
          <TextBlock Text="Link do GitHub" Margin="0,0,0,6"/>
          <StackPanel Orientation="Horizontal" Margin="0,0,0,18">
            <Border BorderBrush="#7A7A7A" BorderThickness="2" Width="380" Height="34">
              <TextBox x:Name="Url" BorderThickness="0" VerticalContentAlignment="Center" Padding="6,0"/>
            </Border>
            <Button x:Name="BtnAnalyze" Content="Analisar" Style="{StaticResource Accent}" Margin="10,0,0,0"/>
          </StackPanel>
          <Border x:Name="ReportCard" Visibility="Collapsed" Background="#F7F7F7" Padding="18" Margin="0,0,0,16">
            <StackPanel>
              <StackPanel Orientation="Horizontal" Margin="0,0,0,10">
                <TextBlock x:Name="RepName" FontSize="20" FontFamily="Segoe UI Semilight"/>
                <Border x:Name="RiskBadge" CornerRadius="3" Padding="10,2" Margin="14,4,0,0" VerticalAlignment="Center">
                  <TextBlock x:Name="RiskText" Foreground="White" FontWeight="SemiBold" FontSize="12"/>
                </Border>
              </StackPanel>
              <TextBlock x:Name="RepBody" TextWrapping="Wrap" FontFamily="Consolas" FontSize="12.5" LineHeight="19"/>
              <CheckBox x:Name="AcceptRisk" Content="Li a análise e aceito o risco" Margin="0,14,0,0" Visibility="Collapsed"/>
              <StackPanel Orientation="Horizontal" Margin="0,14,0,0">
                <Button x:Name="BtnInstallNew" Content="Instalar" Style="{StaticResource Accent}" Margin="0"/>
                <Button x:Name="BtnOpenRepo" Content="Abrir no GitHub" Style="{StaticResource Btn}" Margin="10,0,0,0"/>
              </StackPanel>
            </StackPanel>
          </Border>
        </StackPanel>
      </StackPanel>
    </ScrollViewer>

    <!-- Coluna de links -->
    <StackPanel Grid.Column="2" Margin="10,70,20,0">
      <TextBlock Text="Configurações relacionadas" FontWeight="SemiBold" Margin="0,0,0,12"/>
      <TextBlock x:Name="LnkSettings" Text="Abrir settings.json" Style="{StaticResource Link}"/>
      <TextBlock x:Name="LnkPlugins" Text="Abrir pasta dos plugins" Style="{StaticResource Link}"/>
      <TextBlock x:Name="LnkSkills" Text="Abrir pasta das skills" Style="{StaticResource Link}"/>
      <TextBlock x:Name="LnkDownloads" Text="Abrir instaladores verificados" Style="{StaticResource Link}"/>
      <TextBlock x:Name="LnkReload" Text="Recarregar listas" Style="{StaticResource Link}"/>
      <TextBlock Text="Ajuda" FontWeight="SemiBold" Margin="0,26,0,12"/>
      <TextBlock x:Name="LnkReport" Text="Relatório de segurança das skills" Style="{StaticResource Link}"/>
      <TextBlock x:Name="LnkDocs" Text="Como funcionam os plugins do Claude Code" Style="{StaticResource Link}"/>
      <TextBlock TextWrapping="Wrap" Foreground="#666" FontSize="12" Margin="0,16,0,0" Text="Depois de mudar algo, abra uma sessão nova do Claude."/>
    </StackPanel>
  </Grid>
</Window>
'@

$window = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$ui = @{}
$xaml.SelectNodes('//*[@*[local-name()="Name"]]') | ForEach-Object {
    $n = $_.Attributes | Where-Object { $_.LocalName -eq 'Name' } | Select-Object -First 1
    $ui[$n.Value] = $window.FindName($n.Value)
}
$Toggle = $window.FindResource('Toggle'); $BtnStyle = $window.FindResource('Btn')
$conv = New-Object System.Windows.Media.BrushConverter
function Brush($hex) { return $conv.ConvertFromString($hex) }
function Set-Status($t) {
    $ui.Status.Text = $t
    $window.Dispatcher.Invoke([action]{}, [System.Windows.Threading.DispatcherPriority]::Background)
}

# Linha no estilo Configurações: ícone, título, subtítulo, controles à direita
function New-Row($glyph, $title, $subtitle, $controls) {
    $g = New-Object System.Windows.Controls.Grid
    $g.Margin = '0,0,0,18'
    foreach ($w in 'Auto', '*', 'Auto') {
        $cd = New-Object System.Windows.Controls.ColumnDefinition
        $cd.Width = [System.Windows.GridLengthConverter]::new().ConvertFromString($w)
        $g.ColumnDefinitions.Add($cd)
    }
    $ic = New-Object System.Windows.Controls.TextBlock
    $ic.Text = $glyph; $ic.FontFamily = 'Segoe MDL2 Assets'; $ic.FontSize = 26; $ic.Width = 46; $ic.VerticalAlignment = 'Top'; $ic.Margin = '0,2,0,0'
    [System.Windows.Controls.Grid]::SetColumn($ic, 0); [void]$g.Children.Add($ic)
    $sp = New-Object System.Windows.Controls.StackPanel
    $t1 = New-Object System.Windows.Controls.TextBlock; $t1.Text = $title; $t1.TextWrapping = 'Wrap'
    $t2 = New-Object System.Windows.Controls.TextBlock; $t2.Text = $subtitle; $t2.Foreground = (Brush '#666666'); $t2.TextWrapping = 'Wrap'; $t2.FontSize = 13
    [void]$sp.Children.Add($t1); [void]$sp.Children.Add($t2)
    $sp.Margin = '0,0,16,0'
    [System.Windows.Controls.Grid]::SetColumn($sp, 1); [void]$g.Children.Add($sp)
    $cp = New-Object System.Windows.Controls.StackPanel; $cp.Orientation = 'Horizontal'; $cp.VerticalAlignment = 'Center'
    foreach ($c in $controls) { [void]$cp.Children.Add($c) }
    [System.Windows.Controls.Grid]::SetColumn($cp, 2); [void]$g.Children.Add($cp)
    $g.Tag = "$title $subtitle".ToLower()
    return $g
}
function New-Button($text, $tag, $handler) {
    $b = New-Object System.Windows.Controls.Button
    $b.Content = $text; $b.Style = $BtnStyle; $b.Tag = $tag
    $b.Add_Click($handler)
    return $b
}
function New-Header($text) {
    $t = New-Object System.Windows.Controls.TextBlock
    $t.Text = $text; $t.FontSize = 20; $t.FontFamily = 'Segoe UI Semilight'; $t.Margin = '0,6,0,14'; $t.Tag = '__header__'
    return $t
}

# ---------------- Página: Plugins ----------------
function Load-Plugins {
    $ui.ListPlugins.Children.Clear()
    $s = Read-JsonFile $Settings
    $reg = Get-Registry
    $mk = Read-JsonFile $MarketJson
    if (-not $s -or -not $s.enabledPlugins) { return }
    $groups = @{}
    foreach ($p in $s.enabledPlugins.PSObject.Properties) {
        $name, $mkt = $p.Name -split '@', 2
        $info = $reg.plugins.$name
        $risk = if ($info) { $info.risco } else { '?' }
        if (-not $groups.ContainsKey($risk)) { $groups[$risk] = @() }
        $groups[$risk] += , @($p, $name, $mkt, $info)
    }
    foreach ($risk in @('Baixo', 'Médio', 'Médio a alto', 'Alto', '?')) {
        if (-not $groups.ContainsKey($risk)) { continue }
        $hdr = if ($risk -eq '?') { 'Outros' } else { "Risco $($risk.ToLower())" }
        [void]$ui.ListPlugins.Children.Add((New-Header $hdr))
        foreach ($e in $groups[$risk]) {
            $p, $name, $mkt, $info = $e
            $desc = ''
            if ($mk -and $mkt -eq $MktName) { $m = $mk.plugins | Where-Object { $_.name -eq $name } | Select-Object -First 1; if ($m) { $desc = $m.description } }
            if ($info) { $desc = "$desc`ngithub.com/$($info.repo) · versão $($info.ref)" }
            $tg = New-Object System.Windows.Controls.CheckBox
            $tg.Style = $Toggle; $tg.IsChecked = [bool]$p.Value; $tg.Tag = $p.Name; $tg.VerticalAlignment = 'Center'
            $tg.Add_Click({
                $id = $this.Tag; $on = [bool]$this.IsChecked
                $st = Read-JsonFile $Settings
                $st.enabledPlugins.$id = $on
                Write-JsonFile $Settings $st
                Set-Status ("{0} {1}. Abra uma sessão nova do Claude." -f $id, $(if ($on) { 'ativado' } else { 'desativado' }))
            })
            $ctrls = @($tg)
            if ($mkt -eq $MktName) { $ctrls += (New-Button 'Desinstalar' $name { Uninstall-Plugin $this.Tag }) }
            [void]$ui.ListPlugins.Children.Add((New-Row ([string][char]0xEA86) $name $desc $ctrls))
        }
    }
}

function Uninstall-Plugin($name) {
    if (-not (Ask "Desinstalar o plugin '$name'?`n`nO Claude deixa de usar o plugin e a pasta dele é apagada. Para voltar, instale de novo pelo link do GitHub.")) { return }
    Set-Status "Desinstalando $name..."
    $out = Invoke-Cli @('plugin', 'uninstall', "$name@$MktName", '--scope', 'user')
    $dir = Join-Path $Market "plugins\$name"
    if (Test-Path $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
    $mk = Read-JsonFile $MarketJson
    $mk.plugins = @($mk.plugins | Where-Object { $_.name -ne $name })
    Write-JsonFile $MarketJson $mk
    $s = Read-JsonFile $Settings
    if ($s.enabledPlugins.PSObject.Properties[$("$name@$MktName")]) { $s.enabledPlugins.PSObject.Properties.Remove("$name@$MktName"); Write-JsonFile $Settings $s }
    $reg = Get-Registry
    if ($reg.plugins.PSObject.Properties[$name]) { $reg.plugins.PSObject.Properties.Remove($name); Write-JsonFile $RegFile $reg }
    Load-Plugins; Apply-Filter
    Set-Status "Plugin $name desinstalado. $out"
}

# ---------------- Página: MengTo ----------------
$script:MengToLoaded = $false
function Load-MengTo {
    $ui.ListMengTo.Children.Clear()
    if (-not (Test-Path $LibraryDir)) { return }
    $lastCat = ''
    foreach ($f in (Get-ChildItem $LibraryDir -Recurse -Filter SKILL.md | Sort-Object { $_.Directory.Parent.Name }, { $_.Directory.Name })) {
        $dir = $f.Directory; $cat = $dir.Parent.Name
        if ($cat -ne $lastCat) { [void]$ui.ListMengTo.Children.Add((New-Header $cat)); $lastCat = $cat }
        $tg = New-Object System.Windows.Controls.CheckBox
        $tg.Style = $Toggle; $tg.Tag = $dir.FullName
        $tg.IsChecked = (Test-Path (Join-Path (Join-Path $SkillsDir $dir.Name) $Marker))
        $tg.Add_Click({
            $src = $this.Tag; $n = Split-Path $src -Leaf; $target = Join-Path $SkillsDir $n
            if ($this.IsChecked) {
                if (Test-Path $target) { if (-not (Test-Path (Join-Path $target $Marker))) { Say "Já existe outra pasta '$n' em .claude\skills. Não mexi nela."; $this.IsChecked = $false }; return }
                New-Item -ItemType Directory -Force $SkillsDir | Out-Null
                Copy-Item -LiteralPath $src -Destination $target -Recurse
                Set-Content -LiteralPath (Join-Path $target $Marker) -Value $src
                Set-Status "Skill $n ativada. Abra uma sessão nova do Claude."
            } else {
                if (Test-Path (Join-Path $target $Marker)) { Remove-Item -LiteralPath $target -Recurse -Force }
                Set-Status "Skill $n desativada. O original fica na biblioteca."
            }
        })
        $row = New-Row ([string][char]0xE8F1) $dir.Name (Get-FrontmatterValue $f.FullName 'description') @($tg)
        [void]$ui.ListMengTo.Children.Add($row)
    }
    $script:MengToLoaded = $true
}

# ---------------- Página: Apps ----------------
function Load-Apps {
    $ui.ListApps.Children.Clear()
    $reg = Get-Registry
    foreach ($a in $reg.apps) {
        $entry = Get-UninstallEntry $a.uninstallMatch
        $installed = [bool]$entry -or (Test-Path $a.exe)
        $state = if ($installed) { "Instalado · versão $(if ($entry.DisplayVersion) { $entry.DisplayVersion } else { $a.version })" } else { 'Não instalado' }
        $sub = "$state · risco $($a.risco.ToLower())`ngithub.com/$($a.repo)"
        if ($a.note) { $sub += "`n$($a.note)" }
        $ctrls = @()
        if ($installed) {
            $ctrls += (New-Button 'Abrir' $a.name { Open-App $this.Tag })
            $ctrls += (New-Button 'Desinstalar' $a.name { Uninstall-App $this.Tag })
        } else {
            $ctrls += (New-Button 'Instalar' $a.name { Install-App $this.Tag })
            $ctrls += (New-Button 'Remover da lista' $a.name { Remove-AppEntry $this.Tag })
        }
        [void]$ui.ListApps.Children.Add((New-Row ([string][char]0xE71D) $a.name $sub $ctrls))
    }
    if (-not $reg.apps -or @($reg.apps).Count -eq 0) {
        $t = New-Object System.Windows.Controls.TextBlock; $t.Text = 'Nenhum app. Use "Adicionar do GitHub".'; [void]$ui.ListApps.Children.Add($t)
    }
}
function Find-App($name) { (Get-Registry).apps | Where-Object { $_.name -eq $name } | Select-Object -First 1 }
function Open-App($name) {
    $a = Find-App $name
    $exe = $a.exe
    if (-not (Test-Path $exe)) {
        $e = Get-UninstallEntry $a.uninstallMatch
        if ($e.DisplayIcon) { $exe = ($e.DisplayIcon -replace ',\d+$', '').Trim('"') }
    }
    if (-not ($exe -and (Test-Path $exe))) {
        # Último recurso: atalho do Menu Iniciar com o nome do app
        $e = Get-UninstallEntry $a.uninstallMatch
        $label = if ($e) { $e.DisplayName -replace '\s*\(.*\)$', '' } else { $name }
        $lnk = Get-ChildItem "$env:ProgramData\Microsoft\Windows\Start Menu\Programs", "$env:APPDATA\Microsoft\Windows\Start Menu\Programs" -Recurse -Filter *.lnk -ErrorAction SilentlyContinue |
            Where-Object { $_.BaseName -like "*$label*" -and $_.BaseName -notmatch 'uninstall|desinstal' } | Select-Object -First 1
        if ($lnk) { $exe = $lnk.FullName }
    }
    if ($exe -and (Test-Path $exe)) { Start-Process -FilePath $exe; Set-Status "$name aberto." }
    else { Say "Não achei o executável de $name." }
}
function Install-App($name) {
    $a = Find-App $name
    if (-not (Test-Path $a.installer)) {
        # Outro PC: baixa o mesmo arquivo da mesma versão no GitHub e confere o SHA-256 abaixo
        $leaf = Split-Path $a.installer -Leaf
        $tag = if ($a.tag) { $a.tag } else { $a.version }
        Set-Status "Baixando $leaf do GitHub..."
        try {
            $rel = Invoke-RestMethod "https://api.github.com/repos/$($a.repo)/releases/tags/$tag" -Headers $Gh
            $asset = $rel.assets | Where-Object { $_.name -eq $leaf } | Select-Object -First 1
            if (-not $asset) { throw "não achei $leaf na versão $tag" }
            New-Item -ItemType Directory -Force $Downloads | Out-Null
            $dest = Join-Path $Downloads $leaf
            $ProgressPreference = 'SilentlyContinue'
            Invoke-WebRequest $asset.browser_download_url -OutFile $dest -Headers $Gh
            $reg = Get-Registry; ($reg.apps | Where-Object { $_.name -eq $name }).installer = $dest; Write-JsonFile $RegFile $reg
            $a.installer = $dest
        } catch { Say "Não consegui baixar o instalador: $($_.Exception.Message)"; return }
    }
    $h = (Get-FileHash $a.installer -Algorithm SHA256).Hash.ToLower()
    if ($h -ne $a.sha256) { Say "O SHA-256 do instalador mudou. Por segurança, não vou instalar."; return }
    $sig = Get-AuthenticodeSignature $a.installer
    $sigTxt = if ($sig.Status -eq 'Valid') { "Assinado por: $($sig.SignerCertificate.Subject)" } else { 'O instalador NÃO tem assinatura digital.' }
    $adm = if ($a.admin) { "`nO Windows vai pedir permissão de administrador." } else { '' }
    if (-not (Ask "Instalar $name $($a.version)?`n`nSHA-256 conferido.`n$sigTxt$adm")) { return }
    Set-Status "Instalando $name..."
    $iargs = if ($a.installArgs) { $a.installArgs } else { $null }
    try {
        if ($a.admin) { if ($iargs) { Start-Process $a.installer -ArgumentList $iargs -Verb RunAs -Wait } else { Start-Process $a.installer -Verb RunAs -Wait } }
        else { if ($iargs) { Start-Process $a.installer -ArgumentList $iargs -Wait } else { Start-Process $a.installer -Wait } }
    } catch { Say "A instalação foi cancelada ou falhou: $_" }
    Load-Apps; Set-Status "Fim da instalação de $name."
}
function Uninstall-App($name) {
    $a = Find-App $name
    $e = Get-UninstallEntry $a.uninstallMatch
    if (-not $e) { Say "Não achei o desinstalador de $name no Windows. Use Configurações > Apps."; Start-Process 'ms-settings:appsfeatures'; return }
    if (-not (Ask "Desinstalar $name?`n`nO desinstalador do próprio app vai abrir.")) { return }
    Set-Status "Desinstalando $name..."
    $cmd = $e.UninstallString
    if ($cmd -match '^\s*"([^"]+)"\s*(.*)$') { $exe = $matches[1]; $rest = $matches[2] } else { $exe = $cmd; $rest = '' }
    if ($exe -match 'msiexec') { Start-Process 'msiexec.exe' -ArgumentList ($rest -replace '/I', '/X') -Wait }
    elseif ($rest) { Start-Process $exe -ArgumentList $rest -Wait } else { Start-Process $exe -Wait }
    Load-Apps; Set-Status "Fim da desinstalação de $name."
}
function Remove-AppEntry($name) {
    if (-not (Ask "Tirar $name da lista do painel? O instalador baixado continua na pasta de downloads.")) { return }
    $reg = Get-Registry
    $reg.apps = @($reg.apps | Where-Object { $_.name -ne $name })
    Write-JsonFile $RegFile $reg
    Load-Apps
}

# ---------------- Análise de segurança ----------------
$script:Analysis = $null
function Parse-GitHubUrl($url) {
    $u = $url.Trim()
    if ($u -match '^(?:https?://)?(?:www\.)?github\.com/([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+?)(?:\.git)?(?:[/?#].*)?$') { return @($matches[1], $matches[2]) }
    if ($u -match '^([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)$') { return @($matches[1], $matches[2]) }
    return $null
}

function Analyze-Repo($url) {
    $pr = Parse-GitHubUrl $url
    if (-not $pr) { throw 'Link inválido. Use algo como https://github.com/dono/repositorio' }
    $owner, $repo = $pr
    Set-Status "Lendo dados de $owner/$repo..."
    $info = Invoke-RestMethod "https://api.github.com/repos/$owner/$repo" -Headers $Gh
    $rel = $null; try { $rel = Invoke-RestMethod "https://api.github.com/repos/$owner/$repo/releases/latest" -Headers $Gh } catch {}
    $commit = Invoke-RestMethod "https://api.github.com/repos/$owner/$repo/commits/$($info.default_branch)" -Headers $Gh
    $ref = if ($rel) { $rel.tag_name } else { $commit.sha }
    $refShort = if ($rel) { $rel.tag_name } else { $commit.sha.Substring(0, 7) }

    Set-Status "Baixando o código ($refShort), sem executar nada..."
    $key = "$owner`_$repo" -replace '[^A-Za-z0-9_.-]', '_'
    $dir = Join-Path $Staging $key
    if (Test-Path $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
    New-Item -ItemType Directory -Force $dir | Out-Null
    $zip = Join-Path $dir 'src.zip'
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest "https://codeload.github.com/$owner/$repo/zip/$ref" -OutFile $zip -Headers $Gh
    $x = Join-Path $dir 'x'; New-Item -ItemType Directory -Force $x | Out-Null
    tar -xf $zip -C $x 2>$null
    $root = (Get-ChildItem $x -Directory | Select-Object -First 1).FullName

    Set-Status 'Analisando...'
    $files = @(Get-ChildItem $root -Recurse -File -Force -ErrorAction SilentlyContinue)
    $skills = @($files | Where-Object { $_.Name -eq 'SKILL.md' })
    $pluginJson = Join-Path $root '.claude-plugin\plugin.json'
    $mktJson = Join-Path $root '.claude-plugin\marketplace.json'
    $scriptExt = '.sh', '.ps1', '.py', '.js', '.mjs', '.cjs', '.ts', '.mts', '.cmd', '.bat', '.exe', '.dll'
    $scripts = @($files | Where-Object { $scriptExt -contains $_.Extension.ToLower() })
    $hookFiles = @($files | Where-Object { $_.Name -eq 'hooks.json' -and $_.FullName -notmatch '\\(node_modules|com\.github\.copilot|\.cursor|\.codex)' })
    $hookEvents = @()
    foreach ($hf in $hookFiles) { try { $hj = Read-JsonFile $hf.FullName; if ($hj.hooks) { $hookEvents += $hj.hooks.PSObject.Properties.Name } } catch {} }
    if (Test-Path $pluginJson) { $pj = Read-JsonFile $pluginJson; if ($pj.hooks -and $pj.hooks -isnot [string]) { $hookEvents += $pj.hooks.PSObject.Properties.Name } }
    $hookEvents = @($hookEvents | Sort-Object -Unique)
    $mcp = @()
    foreach ($mf in ($files | Where-Object { $_.Name -eq '.mcp.json' -and $_.FullName -notmatch '\\(copilot|open-plugin|\.cursor)\\' })) {
        try { $mj = Read-JsonFile $mf.FullName; foreach ($sv in $mj.mcpServers.PSObject.Properties) { $v = $sv.Value; $mcp += "$($sv.Name): $(if ($v.url) { $v.url } else { "$($v.command) $($v.args -join ' ')" })" } } catch {}
    }
    $patterns = [ordered]@{
        'Baixa e executa script (curl|sh)'       = 'curl[^\n|]*\|\s*(ba|z)?sh'
        'Baixa e executa script (PowerShell)'    = '(iwr|irm|Invoke-WebRequest|Invoke-RestMethod)[^\n|]*\|\s*(iex|Invoke-Expression)'
        'Invoke-Expression'                      = 'Invoke-Expression|\biex\s*\('
        'Código em base64'                       = 'FromBase64String|base64\s+-d|atob\('
        'eval dinâmico'                          = '\beval\s*\('
        'Executa processos (child_process)'      = 'child_process|execSync\(|spawnSync\('
        'Lê chaves ou tokens do ambiente'        = '(API_KEY|_TOKEN|SECRET)'
        'Telemetria'                             = 'telemetry|analytics|posthog|segment\.io|mixpanel'
        'Desliga confirmações do Claude'         = 'dangerously-skip-permissions|bypassPermissions'
    }
    $found = [ordered]@{}
    $domains = @{}
    $textFiles = $files | Where-Object { $_.Length -lt 1MB -and ($scriptExt + '.md', '.json', '.yml', '.yaml', '.toml') -contains $_.Extension.ToLower() }
    foreach ($tf in $textFiles) {
        $txt = $null; try { $txt = [IO.File]::ReadAllText($tf.FullName) } catch { continue }
        $relPath = $tf.FullName.Substring($root.Length + 1)
        if ($relPath -match '(^|\\)(tests?|__tests__|spec|\.github|examples?)\\') { continue }   # testes e CI não rodam na sua máquina
        $isCode = $scriptExt -contains $tf.Extension.ToLower()
        foreach ($k in $patterns.Keys) {
            if ((-not $isCode) -and $k -in 'Lê chaves ou tokens do ambiente', 'eval dinâmico', 'Executa processos (child_process)', 'Telemetria') { continue }
            if ($txt -match $patterns[$k]) { if (-not $found.Contains($k)) { $found[$k] = @() }; if ($found[$k].Count -lt 3) { $found[$k] += $relPath } }
        }
        if ($isCode) { foreach ($m in [regex]::Matches($txt, 'https?://([A-Za-z0-9.-]+\.[A-Za-z]{2,})')) { $domains[$m.Groups[1].Value.ToLower()] = 1 } }
    }
    $winAssets = @()
    if ($rel) { $winAssets = @($rel.assets | Where-Object { $_.name -match '\.(exe|msi)$' -and $_.name -notmatch 'arm64|aarch64' }) }

    $kind = if ($skills.Count -gt 0 -or (Test-Path $pluginJson) -or (Test-Path $mktJson)) { 'skill' } elseif ($winAssets.Count -gt 0) { 'app' } else { 'nada' }

    # Pontuação de risco
    $score = 0; $why = @()
    if ($kind -eq 'app') { $score += 3; $why += 'É um programa de desktop: roda com o seu usuário.' }
    if ($scripts.Count -gt 0) { $score += 1 }
    if ($scripts.Count -gt 100) { $score += 1; $why += "Muitos scripts ($($scripts.Count)): difícil de auditar." }
    if ($hookEvents.Count -gt 0) { $score += 2; $why += 'Tem hooks: rodam código sozinhos em cada sessão.' }
    if ($hookEvents.Count -gt 3) { $score += 1 }
    if ($hookEvents -contains 'UserPromptSubmit') { $score += 1; $why += 'Hook roda a cada prompt.' }
    if ($mcp.Count -gt 0) { $score += 2; $why += 'Tem servidor MCP: dá ferramentas com poder real.' }
    foreach ($k in 'Baixa e executa script (curl|sh)', 'Baixa e executa script (PowerShell)', 'Código em base64', 'Desliga confirmações do Claude') { if ($found.Contains($k)) { $score += 3; $why += "Achado sério: $k." } }
    foreach ($k in 'Invoke-Expression', 'eval dinâmico', 'Telemetria') { if ($found.Contains($k)) { $score += 1 } }
    if ($info.stargazers_count -lt 50) { $score += 1; $why += 'Poucas estrelas (projeto pouco conhecido).' }
    if (-not $info.license) { $score += 1; $why += 'Sem licença declarada.' }
    if ($info.archived) { $score += 1; $why += 'Repositório arquivado (sem manutenção).' }
    if (((Get-Date) - [datetime]$info.created_at).TotalDays -lt 90) { $score += 1; $why += 'Repositório criado há menos de 90 dias.' }
    $level = if ($score -le 1) { 'Baixo' } elseif ($score -le 5) { 'Médio' } else { 'Alto' }

    $L = New-Object System.Collections.Generic.List[string]
    $L.Add("Dono: $owner ($($info.owner.type))   Estrelas: $($info.stargazers_count)   Licença: $(if ($info.license) { $info.license.spdx_id } else { 'nenhuma' })")
    $L.Add("Criado: $(([datetime]$info.created_at).ToString('dd/MM/yyyy'))   Último push: $(([datetime]$info.pushed_at).ToString('dd/MM/yyyy'))   Versão fixada: $refShort")
    $L.Add('')
    $L.Add("Tipo: $(switch ($kind) { 'skill' { 'Skill ou plugin do Claude' } 'app' { 'App de desktop (Windows)' } default { 'Não achei skill, plugin nem instalador Windows' } })")
    $L.Add("Skills (SKILL.md): $($skills.Count)   Scripts e binários: $($scripts.Count)   Arquivos: $($files.Count)")
    $L.Add("Hooks: $(if ($hookEvents.Count) { $hookEvents -join ', ' } else { 'nenhum' })")
    $L.Add("MCP: $(if ($mcp.Count) { $mcp -join ' | ' } else { 'nenhum' })")
    if ($winAssets.Count) { $L.Add("Instaladores Windows: $(($winAssets | ForEach-Object { "$($_.name) ($([math]::Round($_.size / 1MB, 1)) MB)" }) -join ', ')") }
    $L.Add('')
    if ($found.Count) { $L.Add('Padrões encontrados:'); foreach ($k in $found.Keys) { $L.Add("  • $k  →  $($found[$k] -join ', ')") } } else { $L.Add('Padrões perigosos: nenhum encontrado.') }
    $dl = @($domains.Keys | Where-Object { $_ -notmatch '(^|\.)(github\.com|githubusercontent\.com|example\.com|localhost|w3\.org|schema\.org|npmjs\.(com|org)|nodejs\.org)$' } | Sort-Object | Select-Object -First 12)
    if ($dl.Count) { $L.Add("Domínios citados no código: $($dl -join ', ')") }
    $L.Add('')
    if ($why.Count) { $L.Add('Por que este nível:'); foreach ($w in $why) { $L.Add("  • $w") } }
    $L.Add('')
    $L.Add('Isto é uma checagem automática. Ela não substitui ler o código. Não executei nada do repositório.')

    return [pscustomobject]@{ Owner = $owner; Repo = $repo; Ref = $ref; RefShort = $refShort; Root = $root; Kind = $kind; Level = $level
        PluginJson = $pluginJson; MktJson = $mktJson; Skills = $skills; Assets = $winAssets; Report = ($L -join "`n"); Info = $info }
}

function Show-Analysis($a) {
    $ui.ReportCard.Visibility = 'Visible'
    $ui.RepName.Text = "$($a.Owner)/$($a.Repo)"
    $ui.RiskText.Text = "RISCO $($a.Level.ToUpper())"
    $ui.RiskBadge.Background = Brush $(switch ($a.Level) { 'Baixo' { '#107C10' } 'Médio' { '#CA5010' } default { '#C42B1C' } })
    $ui.RepBody.Text = $a.Report
    $ui.AcceptRisk.IsChecked = $false
    $ui.AcceptRisk.Visibility = if ($a.Level -eq 'Baixo') { 'Collapsed' } else { 'Visible' }
    $ui.BtnInstallNew.IsEnabled = ($a.Kind -ne 'nada')
}

function Add-ToMarketplace($name, $desc) {
    $mk = Read-JsonFile $MarketJson
    $list = @($mk.plugins | Where-Object { $_.name -ne $name })
    $list += [pscustomobject]@{ name = $name; source = "./plugins/$name"; description = $desc }
    $mk.plugins = $list
    Write-JsonFile $MarketJson $mk
}

function Install-Analyzed($a) {
    $reg = Get-Registry
    if ($a.Kind -eq 'skill') {
        $targets = @()   # pares (pasta de origem, nome do plugin)
        if (Test-Path $a.PluginJson) {
            $targets += , @($a.Root, (Read-JsonFile $a.PluginJson).name)
        } elseif (Test-Path $a.MktJson) {
            foreach ($p in (Read-JsonFile $a.MktJson).plugins) {
                if ($p.source -is [string] -and $p.source.StartsWith('./')) { $targets += , @((Join-Path $a.Root ($p.source.Substring(2) -replace '/', '\')), $p.name) }
                elseif ($p.source -is [string] -and ($p.source -eq '.' -or $p.source -eq './')) { $targets += , @($a.Root, $p.name) }
            }
        }
        if ($targets.Count -eq 0) {
            # Só skills soltas: criar um plugin que as agrupa
            $pname = ($a.Repo.ToLower() -replace '[^a-z0-9-]', '-').Trim('-')
            $wrap = Join-Path $Staging "wrap_$pname"
            if (Test-Path $wrap) { Remove-Item -LiteralPath $wrap -Recurse -Force }
            New-Item -ItemType Directory -Force (Join-Path $wrap '.claude-plugin'), (Join-Path $wrap 'skills') | Out-Null
            foreach ($s in $a.Skills) { Copy-Item -LiteralPath $s.Directory.FullName -Destination (Join-Path $wrap "skills\$($s.Directory.Name)") -Recurse -Force }
            $pj = [ordered]@{ name = $pname; version = $a.RefShort; description = "Skills de github.com/$($a.Owner)/$($a.Repo) ($($a.RefShort))"; repository = "https://github.com/$($a.Owner)/$($a.Repo)"; skills = './skills/' }
            [IO.File]::WriteAllText((Join-Path $wrap '.claude-plugin\plugin.json'), ($pj | ConvertTo-Json), $Utf8NoBom)
            $targets += , @($wrap, $pname)
        }
        $log = @()
        foreach ($t in $targets) {
            $src, $pname = $t
            $dest = Join-Path $Market "plugins\$pname"
            if (Test-Path $dest) { $log += "$pname já existe. Desinstale antes para trocar."; continue }
            Copy-Item -LiteralPath $src -Destination $dest -Recurse
            Add-ToMarketplace $pname "github.com/$($a.Owner)/$($a.Repo) ($($a.RefShort)), risco $($a.Level.ToLower())"
            $null = Invoke-Cli @('plugin', 'marketplace', 'update', $MktName)
            $log += (Invoke-Cli @('plugin', 'install', "$pname@$MktName", '--scope', 'user'))
            $reg.plugins | Add-Member -NotePropertyName $pname -NotePropertyValue ([pscustomobject]@{ repo = "$($a.Owner)/$($a.Repo)"; ref = $a.RefShort; risco = $a.Level }) -Force
        }
        Write-JsonFile $RegFile $reg
        Load-Plugins; Apply-Filter
        Say (($log -join "`n") + "`n`nAbra uma sessão nova do Claude para usar.")
        return
    }
    if ($a.Kind -eq 'app') {
        $asset = $a.Assets | Where-Object { $_.name -match '\.exe$' } | Select-Object -First 1
        if (-not $asset) { $asset = $a.Assets | Select-Object -First 1 }
        New-Item -ItemType Directory -Force $Downloads | Out-Null
        $file = Join-Path $Downloads $asset.name
        Set-Status "Baixando $($asset.name)..."
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest $asset.browser_download_url -OutFile $file -Headers $Gh
        $h = (Get-FileHash $file -Algorithm SHA256).Hash.ToLower()
        $expected = if ($asset.digest) { ($asset.digest -replace '^sha256:', '').ToLower() } else { $null }
        if ($expected -and $h -ne $expected) { Remove-Item $file -Force; Say 'O SHA-256 não bate com o do GitHub. Apaguei o arquivo e não instalei.'; return }
        $sig = Get-AuthenticodeSignature $file
        $sigTxt = if ($sig.Status -eq 'Valid') { "Assinado por: $($sig.SignerCertificate.Subject)" } else { 'ATENÇÃO: o instalador não tem assinatura digital válida.' }
        $hashTxt = if ($expected) { 'SHA-256 igual ao publicado no GitHub.' } else { 'O GitHub não publicou SHA-256 para este arquivo.' }
        $app = [pscustomobject]@{ name = $a.Repo; repo = "$($a.Owner)/$($a.Repo)"; version = $a.RefShort; risco = $a.Level; exe = ''; uninstallMatch = [regex]::Escape($a.Repo); installer = $file; sha256 = $h; note = '' }
        $reg.apps = @($reg.apps | Where-Object { $_.name -ne $app.name }) + $app
        Write-JsonFile $RegFile $reg
        if (Ask "Instalar $($asset.name)?`n`n$hashTxt`n$sigTxt`n`nO instalador do app vai abrir. Siga os passos dele.") {
            $before = @(Get-AllUninstallNames)
            try { Start-Process $file -Wait } catch { Say "A instalação foi cancelada ou falhou: $_" }
            # O nome no Windows pode ser diferente do repositório (ex.: Notepad++). Pega a entrada nova.
            $new = @(Get-AllUninstallNames | Where-Object { $before -notcontains $_ }) | Select-Object -First 1
            if ($new) { $app.uninstallMatch = '^' + [regex]::Escape($new) + '$' }
            $e = Get-UninstallEntry $app.uninstallMatch
            if ($e -and $e.DisplayIcon) { $app.exe = ($e.DisplayIcon -replace ',\d+$', '').Trim('"') }
            Write-JsonFile $RegFile $reg
        }
        Load-Apps
        $ui.NavApps.IsChecked = $true
    }
}

# ---------------- Página: Minha biblioteca ----------------
function Load-Lib {
    $ui.ListLib.Children.Clear()
    $repo = $null; try { $repo = Get-LibRepo } catch {}
    $ui.LibRepo.Text = if ($repo) { "github.com/$repo" } else { 'Entre no GitHub para publicar (gh auth login).' }
    $ui.LibRepo.Tag = $repo
    $s = Read-JsonFile $Settings
    foreach ($p in (Get-LibPlugins)) {
        $id = "$($p.Name)@$LibMkt"
        $tg = New-Object System.Windows.Controls.CheckBox
        $tg.Style = $Toggle; $tg.Tag = $id; $tg.VerticalAlignment = 'Center'
        $prop = $s.enabledPlugins.PSObject.Properties[$id]
        $tg.IsChecked = ($prop -and [bool]$prop.Value)
        $tg.IsEnabled = [bool]$prop
        $tg.Add_Click({
            $st = Read-JsonFile $Settings; $st.enabledPlugins.($this.Tag) = [bool]$this.IsChecked; Write-JsonFile $Settings $st
            Set-Status ("{0} {1}. Abra uma sessão nova do Claude." -f $this.Tag, $(if ($this.IsChecked) { 'ativado' } else { 'desativado' }))
        })
        $ctrls = @($tg)
        if (-not $prop) { $ctrls += (New-Button 'Instalar' $p.Name { $o = Invoke-Cli @('plugin', 'marketplace', 'update', $LibMkt); $o = Invoke-Cli @('plugin', 'install', "$($this.Tag)@$LibMkt", '--scope', 'user'); Set-Status $o; Load-Lib }) }
        $ctrls += (New-Button 'Editar' $p.Dir { $f = Get-ChildItem (Join-Path $this.Tag 'skills') -Recurse -Filter SKILL.md | Select-Object -First 1; if ($f) { Start-Process notepad.exe -ArgumentList "`"$($f.FullName)`"" } })
        $ctrls += (New-Button 'Abrir pasta' $p.Dir { Start-Process explorer.exe -ArgumentList "`"$($this.Tag)`"" })
        $sub = "$($p.Description)`n$($p.Skills) skill(s)$(if ($p.Hooks) { ' · hook SessionStart (sempre ativo)' })"
        [void]$ui.ListLib.Children.Add((New-Row ([string][char]0xE734) $p.Name $sub $ctrls))
    }
}
$ui.LibRepo.Add_MouseLeftButtonUp({ if ($ui.LibRepo.Tag) { Start-Process "https://github.com/$($ui.LibRepo.Tag)" } })
$ui.BtnLibFolder.Add_Click({ Start-Process explorer.exe -ArgumentList "`"$LibRoot`"" })
$ui.BtnLibNew.Add_Click({
    Add-Type -AssemblyName Microsoft.VisualBasic
    $n = [Microsoft.VisualBasic.Interaction]::InputBox('Nome da skill (letras, números e hífen):', 'Nova skill', '')
    if (-not $n) { return }
    $d = [Microsoft.VisualBasic.Interaction]::InputBox('O que a skill faz e quando o Claude deve usar? (uma frase)', 'Nova skill', '')
    if (-not $d) { return }
    try {
        $dir = New-LibSkill $n $d
        $name = Split-Path $dir -Leaf
        $null = Invoke-Cli @('plugin', 'marketplace', 'update', $LibMkt)
        Set-Status (Invoke-Cli @('plugin', 'install', "$name@$LibMkt", '--scope', 'user'))
        Start-Process notepad.exe -ArgumentList "`"$(Join-Path $dir "skills\$name\SKILL.md")`""
        Load-Lib
    } catch { Say "Não consegui criar a skill: $($_.Exception.Message)" }
})
$ui.BtnLibPublish.Add_Click({
    $repo = $null; try { $repo = Get-LibRepo } catch {}
    if (-not $repo) { Say 'Entre no GitHub antes: abra um terminal e rode gh auth login.'; return }
    if (-not (Ask "Publicar a pasta`n$LibRoot`nno repositório PÚBLICO github.com/$repo?`n`nTodo mundo vai poder ver estes arquivos. Não ponha senhas, chaves ou dados pessoais na pasta.")) { return }
    $window.Cursor = 'Wait'
    try { $u = Publish-Library "Update from Painel de Skills $(Get-Date -Format 'yyyy-MM-dd HH:mm')"; Set-Status "Publicado em $u" }
    catch { Say "A publicação falhou: $($_.Exception.Message)" }
    finally { $window.Cursor = $null }
})

# ---------------- Navegação e busca ----------------
function Show-Page($name) {
    foreach ($p in 'PageLib', 'PagePlugins', 'PageMengTo', 'PageApps', 'PageAdd') { $ui[$p].Visibility = 'Collapsed' }
    $ui[$name].Visibility = 'Visible'
    if ($name -eq 'PageLib') { Load-Lib }
    $ui.Title.Text = switch ($name) { 'PageLib' { 'Minha biblioteca' } 'PagePlugins' { 'Plugins e skills' } 'PageMengTo' { 'Biblioteca MengTo' } 'PageApps' { 'Apps' } 'PageAdd' { 'Adicionar do GitHub' } }
    if ($name -eq 'PageMengTo' -and -not $script:MengToLoaded) { Set-Status 'Carregando 301 skills...'; Load-MengTo; Set-Status '' }
    $ui.Scroll.ScrollToTop()
    Apply-Filter
}
function Apply-Filter {
    $q = $ui.Search.Text.Trim().ToLower()
    $ui.SearchHint.Visibility = if ($q) { 'Collapsed' } else { 'Visible' }
    foreach ($list in $ui.ListLib, $ui.ListPlugins, $ui.ListMengTo, $ui.ListApps) {
        $onlyOn = ($list -eq $ui.ListMengTo -and $ui.OnlyOn.IsChecked)
        foreach ($c in $list.Children) {
            if ($c.Tag -eq '__header__') { $c.Visibility = if ($q -or $onlyOn) { 'Collapsed' } else { 'Visible' }; continue }
            $show = (-not $q) -or ("$($c.Tag)".Contains($q))
            if ($show -and $onlyOn) { $tg = $c.Children | Where-Object { $_ -is [System.Windows.Controls.StackPanel] -and $_.Orientation -eq 'Horizontal' } | ForEach-Object { $_.Children } | Where-Object { $_ -is [System.Windows.Controls.CheckBox] } | Select-Object -First 1; $show = [bool]$tg.IsChecked }
            $c.Visibility = if ($show) { 'Visible' } else { 'Collapsed' }
        }
    }
}

$ui.NavLib.Add_Checked({ Show-Page 'PageLib' })
$ui.NavPlugins.Add_Checked({ Show-Page 'PagePlugins' })
$ui.NavMengTo.Add_Checked({ Show-Page 'PageMengTo' })
$ui.NavApps.Add_Checked({ Show-Page 'PageApps' })
$ui.NavAdd.Add_Checked({ Show-Page 'PageAdd' })
$ui.Search.Add_TextChanged({ Apply-Filter })
$ui.OnlyOn.Add_Click({ Apply-Filter })

$ui.BtnAnalyze.Add_Click({
    $window.Cursor = 'Wait'; $ui.BtnAnalyze.IsEnabled = $false
    try { $script:Analysis = Analyze-Repo $ui.Url.Text; Show-Analysis $script:Analysis; Set-Status 'Análise pronta.' }
    catch { Say "Não consegui analisar: $($_.Exception.Message)"; Set-Status '' }
    finally { $window.Cursor = $null; $ui.BtnAnalyze.IsEnabled = $true }
})
$ui.Url.Add_KeyDown({ if ($_.Key -eq 'Return') { $ui.BtnAnalyze.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Button]::ClickEvent))) } })
$ui.BtnInstallNew.Add_Click({
    $a = $script:Analysis
    if (-not $a) { return }
    if ($a.Level -ne 'Baixo' -and -not $ui.AcceptRisk.IsChecked) { Say 'Marque "Li a análise e aceito o risco" para instalar.'; return }
    $window.Cursor = 'Wait'
    try { Install-Analyzed $a; Set-Status "Instalação de $($a.Owner)/$($a.Repo) concluída." }
    catch { Say "A instalação falhou: $($_.Exception.Message)" }
    finally { $window.Cursor = $null }
})
$ui.BtnOpenRepo.Add_Click({ if ($script:Analysis) { Start-Process "https://github.com/$($script:Analysis.Owner)/$($script:Analysis.Repo)" } })

$ui.LnkSettings.Add_MouseLeftButtonUp({ Start-Process notepad.exe -ArgumentList "`"$Settings`"" })
$ui.LnkPlugins.Add_MouseLeftButtonUp({ Start-Process explorer.exe -ArgumentList "`"$Market\plugins`"" })
$ui.LnkSkills.Add_MouseLeftButtonUp({ New-Item -ItemType Directory -Force $SkillsDir | Out-Null; Start-Process explorer.exe -ArgumentList "`"$SkillsDir`"" })
$ui.LnkDownloads.Add_MouseLeftButtonUp({ New-Item -ItemType Directory -Force $Downloads | Out-Null; Start-Process explorer.exe -ArgumentList "`"$Downloads`"" })
$ui.LnkReload.Add_MouseLeftButtonUp({ Load-Plugins; Load-Apps; if ($script:MengToLoaded) { Load-MengTo }; Apply-Filter; Set-Status 'Listas recarregadas.' })
$ui.LnkReport.Add_MouseLeftButtonUp({ Start-Process $ReportUrl })
$ui.LnkDocs.Add_MouseLeftButtonUp({ Start-Process 'https://code.claude.com/docs/en/plugins' })

Load-Plugins
Load-Apps
Show-Page 'PagePlugins'
if ($env:PAINEL_TEST) { . $env:PAINEL_TEST } else { [void]$window.ShowDialog() }
