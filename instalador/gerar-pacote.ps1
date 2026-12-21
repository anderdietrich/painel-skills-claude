# Gera o pacote e o instalador (um .exe só) a partir do painel instalado NESTE computador.
# Rode de novo sempre que mudar o painel ou os plugins.
# 1. Copia o painel para ..\painel, sem o nome do usuário nos caminhos.
# 2. Monta .\pacote (painel.zip, plugins.zip, manifest.json com SHA-256).
# 3. Confere que nada pessoal ou secreto vai junto. Se achar, para.
# 4. Compila "..\Instalar Painel de Skills.exe" com tudo embutido.

$ErrorActionPreference = 'Stop'
$Here   = Split-Path -Parent $MyInvocation.MyCommand.Path
$Root   = Split-Path -Parent $Here
$Pkg    = Join-Path $Here 'pacote'
$Panel  = Join-Path $env:USERPROFILE 'tools\painel-skills'
$Market = Join-Path $env:USERPROFILE '.claude\local-plugins'
$Repo   = Join-Path $Root 'painel'
$Exe    = Join-Path $Root 'Instalar Painel de Skills.exe'
$Utf8   = New-Object System.Text.UTF8Encoding($false)
$Utf8B  = New-Object System.Text.UTF8Encoding($true)
$Tmp    = Join-Path $env:TEMP ("pacote-painel-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $Pkg, $Tmp, $Repo | Out-Null

# 1. Painel sem dados deste PC ------------------------------------------------
foreach ($f in 'PainelSkills.ps1', 'biblioteca.ps1') {
    $t = [IO.File]::ReadAllText((Join-Path $Panel $f)).TrimStart([char]0xFEFF)
    [IO.File]::WriteAllText((Join-Path $Repo $f), $t, $Utf8B)   # PowerShell 5.1 precisa de BOM
}
$reg = [IO.File]::ReadAllText((Join-Path $Panel 'registro.json')).TrimStart([char]0xFEFF)
foreach ($v in 'LOCALAPPDATA', 'APPDATA', 'USERPROFILE') {   # do mais longo para o mais curto
    $val = [Environment]::GetEnvironmentVariable($v)
    $reg = $reg.Replace(($val -replace '\\', '\\'), "%$v%").Replace($val, "%$v%")
}
[IO.File]::WriteAllText((Join-Path $Repo 'registro.json'), $reg, $Utf8)

# 2. Pacote ----------------------------------------------------------------------
$panelZip = Join-Path $Pkg 'painel.zip'
if (Test-Path $panelZip) { Remove-Item $panelZip }
Compress-Archive -Path (Join-Path $Repo '*') -DestinationPath $panelZip

$pluginsZip = Join-Path $Pkg 'plugins.zip'
if (Test-Path $pluginsZip) { Remove-Item $pluginsZip }
Push-Location $Market
tar -a -c -f $pluginsZip --exclude '*.bak' --exclude 'desktop.ini' --exclude '.git' .claude-plugin plugins
Pop-Location

# Abridor do painel (.exe sem terminal)
$csc = Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$panelExe = Join-Path $Pkg 'PainelSkills.exe'
& $csc /nologo /target:winexe /optimize+ /codepage:65001 "/win32icon:$(Join-Path $Here 'icone.ico')" /r:System.Windows.Forms.dll "/out:$panelExe" (Join-Path $Here 'PainelLauncher.cs')
if ($LASTEXITCODE -ne 0) { throw 'A compilação do PainelSkills.exe falhou.' }

# Plugins do marketplace local que ficam ligados (a biblioteca pessoal não entra)
$settings = [IO.File]::ReadAllText((Join-Path $env:USERPROFILE '.claude\settings.json')).TrimStart([char]0xFEFF) | ConvertFrom-Json
$enabled = [ordered]@{}
foreach ($e in $settings.enabledPlugins.PSObject.Properties) { if ($e.Name -match '@skills-locais$') { $enabled[$e.Name] = [bool]$e.Value } }

$manifest = [ordered]@{
    versao   = '1.0.2'
    gerado   = (Get-Date).ToString('yyyy-MM-dd HH:mm')
    arquivos = [ordered]@{
        'painel.zip'  = (Get-FileHash $panelZip).Hash.ToLower()
        'plugins.zip' = (Get-FileHash $pluginsZip).Hash.ToLower()
        'PainelSkills.exe' = (Get-FileHash $panelExe).Hash.ToLower()
    }
    node   = [ordered]@{ version = 'v26.15.1'; url = 'https://nodejs.org/dist/v26.15.1/node-v26.15.1-win-x64.zip'; sha256 = 'd2547f11d5f9b9d227c73ae32ce7c47ea9acfdf1fe77421268909c5e0c37de1e' }
    gh     = [ordered]@{ version = '2.108.0'; url = 'https://github.com/cli/cli/releases/download/v2.108.0/gh_2.108.0_windows_amd64.zip'; sha256 = 'fbf16c540c4c167fd0b55da15e52cd62ee47a36bdb54e3092583699eff301ef7' }
    mengto = [ordered]@{ commit = 'd78598e2100ea55bae02f509e84ed9a31c154fd4'; url = 'https://codeload.github.com/MengTo/Skills/zip/d78598e2100ea55bae02f509e84ed9a31c154fd4'; sha256 = 'a421aaa59815e28a0221358e63f7bf6254b29ff84993fbfee7b812b9e2df161b' }
    enabledPlugins = $enabled
    env    = [ordered]@{ VERCEL_PLUGIN_TELEMETRY = 'off' }
}
[IO.File]::WriteAllText((Join-Path $Pkg 'manifest.json'), ($manifest | ConvertTo-Json -Depth 6), $Utf8)

# 3. Nada pessoal nem secreto ---------------------------------------------------------
. (Join-Path $Repo 'biblioteca.ps1')   # traz Find-Secrets
$ident = @($env:USERNAME, $env:COMPUTERNAME) + @($env:OneDriveCommercial, $env:OneDrive | Where-Object { $_ } | ForEach-Object { (Split-Path $_ -Leaf) -replace '^OneDrive( - )?', '' } | Where-Object { $_ })
$ErrorActionPreference = 'Continue'
$ident += @(& (Join-Path $env:USERPROFILE 'tools\gh\bin\gh.exe') api user --jq '.email // empty' 2>$null)
$ErrorActionPreference = 'Stop'
# Termos extras para bloquear (um por linha): e-mail, empresa... Este arquivo nunca vai para o GitHub.
$priv = Join-Path $Here 'privado.txt'
if (Test-Path $priv) { $ident += @(Get-Content $priv -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') }) }
$ident = $ident | Where-Object { $_ -and $_.Length -ge 4 } | Select-Object -Unique
$problems = @()
$x = Join-Path $Tmp 'plugins'; New-Item -ItemType Directory -Force $x | Out-Null; tar -xf $pluginsZip -C $x
foreach ($dir in @($Root, $x)) {
    foreach ($file in (Get-ChildItem $dir -Recurse -File -Force | Where-Object { $_.Name -ne 'privado.txt' -and $_.Extension -notmatch '\.(zip|exe|png|jpg|ico|gif|woff2?|ttf)$' -and $_.Length -lt 2MB })) {
        $text = [IO.File]::ReadAllText($file.FullName)
        foreach ($i in $ident) { if ($text.IndexOf($i, [StringComparison]::OrdinalIgnoreCase) -ge 0) { $problems += "$($file.FullName.Substring($dir.Length + 1)) : contém um dado pessoal deste PC" ; break } }
    }
}
$problems += @(Find-Secrets $Repo) | ForEach-Object { "painel\$_" }
if ($problems.Count) {
    Remove-Item $Tmp -Recurse -Force
    Write-Host 'PAREI. Achei dados que não podem ir para o pacote público:' -ForegroundColor Red
    $problems | Select-Object -Unique | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}
Write-Host 'Conferido: sem dados pessoais nem segredos.' -ForegroundColor Green

# 4. Um .exe só, com tudo embutido -----------------------------------------------------
$csc = Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$res = @(
    @((Join-Path $Here 'instalar.ps1'), 'instalar.ps1'),
    @((Join-Path $Here 'instalador-gui.ps1'), 'instalador-gui.ps1'),
    @((Join-Path $Pkg 'manifest.json'), 'pacote/manifest.json'),
    @($panelZip, 'pacote/painel.zip'),
    @($pluginsZip, 'pacote/plugins.zip'),
    @($panelExe, 'pacote/PainelSkills.exe')
) | ForEach-Object { "/resource:`"$($_[0])`",$($_[1])" }
& $csc /nologo /target:winexe /optimize+ /codepage:65001 "/win32icon:$(Join-Path $Here 'icone.ico')" /r:System.Windows.Forms.dll "/out:$Exe" @res (Join-Path $Here 'Launcher.cs')
if ($LASTEXITCODE -ne 0) { throw 'A compilação do .exe falhou.' }

Remove-Item $Tmp -Recurse -Force
$sha = (Get-FileHash $Exe).Hash.ToLower()
Write-Host "Instalador: $Exe" -ForegroundColor Green
Write-Host "SHA-256:    $sha"
Write-Host ("Tamanho:    {0:N1} MB" -f ((Get-Item $Exe).Length / 1MB))
