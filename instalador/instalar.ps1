# Instalador do Painel de Skills do Claude Code
# Instala: Node.js, GitHub CLI, o painel, os plugins auditados (versões fixas), a biblioteca MengTo
# e a sua biblioteca "minhas-skills". Pode rodar de novo sem problema: ele pula o que já existe.
# Não precisa de administrador. Não instala apps de desktop: isso fica no painel, um a um.

param(
    [switch]$SemMengTo,          # não baixa as 301 skills do MengTo (218 MB)
    [switch]$Silencioso,         # não faz perguntas
    [string]$Raiz = $env:USERPROFILE,  # só para teste: instala noutra pasta
    [switch]$Teste,              # só para teste: não mexe em PATH, variáveis, atalhos nem no Claude
    [string]$ProgressFile        # usado pela janela do instalador: recebe o progresso, linha a linha
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Here     = Split-Path -Parent $MyInvocation.MyCommand.Path
$Pkg      = Join-Path $Here 'pacote'
$Tools    = Join-Path $Raiz 'tools'
$Claude   = Join-Path $Raiz '.claude'
$PanelDir = Join-Path $Tools 'painel-skills'
$Market   = Join-Path $Claude 'local-plugins'
$Library  = Join-Path $Claude 'skill-library\mengto'
$Settings = Join-Path $Claude 'settings.json'
$LibRoot  = $null   # decidido no passo 4
$Utf8     = New-Object System.Text.UTF8Encoding($false)
$Log      = Join-Path $env:TEMP ("instalar-painel-{0:yyyyMMdd-HHmmss}.log" -f (Get-Date))
$script:Avisos = New-Object System.Collections.Generic.List[string]
$script:Passo = 0
$Total = 10

try { Start-Transcript -Path $Log -Force | Out-Null } catch {}

function Emit($k, $t) { if ($ProgressFile) { [IO.File]::AppendAllText($ProgressFile, "$k|$($t -replace '[\r\n]+', ' ')`r`n", $Utf8) } }
function Passo($t) { $script:Passo++; Emit 'STEP' "$($script:Passo)|$t"; Write-Host ''; Write-Host ("[{0}/{1}] {2}" -f $script:Passo, $Total, $t) -ForegroundColor Cyan }
function Ok($t)    { Emit 'OK' $t; Write-Host "  OK  $t" -ForegroundColor Green }
function Info($t)  { Emit 'INFO' $t; Write-Host "      $t" -ForegroundColor Gray }
function Aviso($t) { Emit 'WARN' $t; Write-Host "  !!  $t" -ForegroundColor Yellow; $script:Avisos.Add($t) }
function Falha($t) { throw $t }
function Pergunta($t) {
    if ($Silencioso) { return $false }
    $r = Read-Host "$t [S/n]"
    return ($r -eq '' -or $r -match '^[sSyY]')
}
function Read-Json($p) { if (Test-Path $p) { [IO.File]::ReadAllText($p).TrimStart([char]0xFEFF) | ConvertFrom-Json } }
function Write-Json($p, $o) { [IO.File]::WriteAllText($p, ($o | ConvertTo-Json -Depth 30), $Utf8) }
function Get-Sha($f) { (Get-FileHash $f -Algorithm SHA256).Hash.ToLower() }
function Baixar($url, $dest, $sha) {
    Info "Baixando $url"
    Invoke-WebRequest $url -OutFile $dest -Headers @{ 'User-Agent' = 'instalador-painel' } -UseBasicParsing
    $h = Get-Sha $dest
    if ($h -ne $sha) { Remove-Item $dest -Force; Falha "SHA-256 diferente para $url. Esperado $sha, recebido $h. Apaguei o arquivo." }
    Ok 'SHA-256 conferido.'
}
function Add-UserPath($dir) {
    if ($Teste) { Info "(teste) PATH não alterado: $dir"; return }
    $p = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (($p -split ';') -notcontains $dir) { [Environment]::SetEnvironmentVariable('Path', ($p.TrimEnd(';') + ";$dir"), 'User'); Ok "Adicionado ao PATH do usuário: $dir" }
    if (($env:Path -split ';') -notcontains $dir) { $env:Path += ";$dir" }
}
function Get-ClaudeCli {
    $c = Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Claude-Data') -Recurse -Filter claude.exe -ErrorAction SilentlyContinue -Depth 6 |
        Where-Object { $_.FullName -match '\\claude-code\\' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($c) { return $c.FullName }
    $g = Get-Command claude -ErrorAction SilentlyContinue
    if ($g) { return $g.Source }
    return $null
}

# Roda o claude.exe sem que o stderr pare o instalador (com ErrorActionPreference=Stop, o PowerShell 5.1 trata stderr como erro)
function Invoke-Claude($exe, [string[]]$cliArgs) {
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try {
        $env:CLAUDE_CODE_SYNC_PLUGIN_INSTALL = '1'
        $out = & $exe @cliArgs 2>&1 | ForEach-Object { "$_" }
        $code = $LASTEXITCODE
    } catch { $out = @($_.Exception.Message); $code = 1 }
    finally { $ErrorActionPreference = $old }
    $text = (($out -join "`n") -replace '[^\u0020-\u007E\u00A0-\u00FF\n]', '').Trim()
    return [pscustomobject]@{ Ok = ($code -eq 0); Text = $text }
}

$work = Join-Path $env:TEMP ("instalar-painel-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $work | Out-Null

try {
    Write-Host ''
    Write-Host '  Painel de Skills do Claude Code - instalador' -ForegroundColor White
    Write-Host "  Destino: $Raiz$(if ($Teste) { '   (MODO TESTE)' })" -ForegroundColor DarkGray

    # 1 ------------------------------------------------------------------
    Passo 'Conferir o computador e o pacote'
    if ($PSVersionTable.PSVersion.Major -lt 5) { Falha 'Precisa do PowerShell 5.1 ou mais novo.' }
    if (-not [Environment]::Is64BitOperatingSystem) { Falha 'Precisa do Windows 64 bits.' }
    $man = Read-Json (Join-Path $Pkg 'manifest.json')
    if (-not $man) { Falha "Não achei $Pkg\manifest.json. Rode gerar-pacote.ps1 no PC de origem." }
    foreach ($f in $man.arquivos.PSObject.Properties) {
        $full = Join-Path $Pkg $f.Name
        if (-not (Test-Path $full)) { Falha "Falta o arquivo $($f.Name) no pacote. Baixe o instalador de novo." }
        if ((Get-Sha $full) -ne $f.Value) { Falha "O arquivo $($f.Name) mudou depois de gerado. Não vou instalar." }
    }
    Ok "Pacote íntegro (versão $($man.versao), gerado em $($man.gerado))."
    try { $null = Invoke-WebRequest 'https://api.github.com' -Method Head -UseBasicParsing -TimeoutSec 15; Ok 'Internet funcionando.' }
    catch { Falha 'Sem acesso à internet (api.github.com).' }
    New-Item -ItemType Directory -Force $Tools, $Claude | Out-Null

    # 2 ------------------------------------------------------------------
    Passo "Node.js $($man.node.version) (os hooks e o chrome-devtools usam)"
    $nodeDir = Join-Path $Tools 'nodejs'
    $node = Get-Command node -ErrorAction SilentlyContinue
    $nodeOk = $false
    if ($node -and -not $Teste) { $v = (& $node.Source --version) -replace '^v'; if ([int]($v.Split('.')[0]) -ge 22) { $nodeOk = $true; Ok "Já instalado: v$v ($($node.Source))" } }
    if (-not $nodeOk -and (Test-Path (Join-Path $nodeDir 'node.exe'))) { $nodeOk = $true; Ok "Já instalado em $nodeDir"; Add-UserPath $nodeDir }
    if (-not $nodeOk) {
        $z = Join-Path $work 'node.zip'; Baixar $man.node.url $z $man.node.sha256
        New-Item -ItemType Directory -Force $nodeDir | Out-Null; tar -xf $z -C $nodeDir --strip-components 1
        Ok "Instalado em $nodeDir"; Add-UserPath $nodeDir
    }

    # 3 ------------------------------------------------------------------
    Passo "GitHub CLI $($man.gh.version) (para publicar a sua biblioteca)"
    $ghDir = Join-Path $Tools 'gh'
    if (Test-Path (Join-Path $ghDir 'bin\gh.exe')) { Ok "Já instalado em $ghDir"; Add-UserPath (Join-Path $ghDir 'bin') }
    else {
        $z = Join-Path $work 'gh.zip'; Baixar $man.gh.url $z $man.gh.sha256
        New-Item -ItemType Directory -Force $ghDir | Out-Null; tar -xf $z -C $ghDir
        $sig = Get-AuthenticodeSignature (Join-Path $ghDir 'bin\gh.exe')
        if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'GitHub, Inc') { Falha 'A assinatura do gh.exe não é da GitHub, Inc.' }
        Ok 'Instalado. Assinatura da GitHub, Inc. conferida.'; Add-UserPath (Join-Path $ghDir 'bin')
    }

    # 4 ------------------------------------------------------------------
    Passo 'Painel de Skills'
    New-Item -ItemType Directory -Force $PanelDir | Out-Null
    $x = Join-Path $work 'painel'; Expand-Archive (Join-Path $Pkg 'painel.zip') $x -Force
    Copy-Item (Join-Path $x 'PainelSkills.ps1'), (Join-Path $x 'biblioteca.ps1') $PanelDir -Force
    $regPath = Join-Path $PanelDir 'registro.json'
    if (Test-Path $regPath) { Ok 'Mantive o registro.json que já existia (seus apps e plugins).' }
    else {
        $t = [IO.File]::ReadAllText((Join-Path $x 'registro.json')).Replace('%USERPROFILE%', ($Raiz -replace '\\', '\\'))   # o painel expande as outras variáveis
        [IO.File]::WriteAllText($regPath, $t, $Utf8); Ok 'Registro criado.'
    }
    foreach ($f in 'PainelSkills.ps1', 'biblioteca.ps1') {   # PowerShell 5.1 precisa de BOM para ler acentos
        $fp = Join-Path $PanelDir $f; $t = [IO.File]::ReadAllText($fp).TrimStart([char]0xFEFF)
        [IO.File]::WriteAllText($fp, $t, (New-Object System.Text.UTF8Encoding($true)))
    }
    # Minha biblioteca: 1) a que o painel já usa, 2) a pasta minhas-skills ao lado do instalador, 3) uma nova em <usuário>\minhas-skills
    $cfgPath = Join-Path $PanelDir 'config.json'; $cfg = Read-Json $cfgPath
    $origem = if ($env:PAINEL_ORIGEM) { $env:PAINEL_ORIGEM.TrimEnd('\') } else { Split-Path -Parent $Here }
    $cands = @()
    if ($cfg -and $cfg.libRoot) { $cands += $cfg.libRoot }
    $cands += (Join-Path $origem 'minhas-skills'), (Join-Path (Split-Path -Parent $origem) 'minhas-skills')
    $LibRoot = $cands | Where-Object { Test-Path (Join-Path $_ '.claude-plugin\marketplace.json') } | Select-Object -First 1
    if ($LibRoot) { Ok "Minha biblioteca: $LibRoot" }
    else {
        $LibRoot = Join-Path $Raiz 'minhas-skills'
        New-Item -ItemType Directory -Force (Join-Path $LibRoot '.claude-plugin'), (Join-Path $LibRoot 'plugins') | Out-Null
        Write-Json (Join-Path $LibRoot '.claude-plugin\marketplace.json') ([ordered]@{ name = 'minhas-skills'; owner = [ordered]@{ name = 'eu' }; plugins = @() })
        [IO.File]::WriteAllText((Join-Path $LibRoot 'README.md'), "# Minhas skills`n`nSkills do Claude Code. Crie e publique pelo Painel de Skills, em Minha biblioteca.`n", $Utf8)
        Ok "Minha biblioteca criada em $LibRoot (vazia)."
    }
    if (-not $cfg) { $cfg = [pscustomobject]@{} }
    $cfg | Add-Member -NotePropertyName libRoot -NotePropertyValue $LibRoot -Force
    Write-Json $cfgPath $cfg
    Ok "Painel em $PanelDir"

    # 5 ------------------------------------------------------------------
    Passo 'Plugins auditados (marketplace local skills-locais)'
    if (Test-Path $Market) {
        $bak = "$Market.bak-{0:yyyyMMdd-HHmmss}" -f (Get-Date)
        Move-Item $Market $bak; Info "Cópia de segurança da versão anterior: $bak"
    }
    New-Item -ItemType Directory -Force $Market | Out-Null
    tar -xf (Join-Path $Pkg 'plugins.zip') -C $Market
    $mk = Read-Json (Join-Path $Market '.claude-plugin\marketplace.json')
    Ok "$(@($mk.plugins).Count) plugins prontos em $Market"

    # 6 ------------------------------------------------------------------
    Passo 'Biblioteca MengTo (301 skills, todas começam desligadas)'
    if (Test-Path (Join-Path $Library 'agent-skills')) { Ok 'Já existe.' }
    elseif ($SemMengTo) { Info 'Pulado (-SemMengTo).' }
    else {
        $z = Join-Path $work 'mengto.zip'
        Invoke-WebRequest $man.mengto.url -OutFile $z -Headers @{ 'User-Agent' = 'instalador-painel' } -UseBasicParsing
        $h = Get-Sha $z
        $seguir = $true
        if ($h -ne $man.mengto.sha256) {
            Aviso 'O zip do MengTo tem SHA-256 diferente do gravado. O GitHub às vezes recompacta o mesmo commit.'
            $seguir = Pergunta '  Instalar mesmo assim? O commit é o mesmo (d78598e).'
        } else { Ok 'SHA-256 conferido.' }
        if ($seguir) {
            New-Item -ItemType Directory -Force $Library | Out-Null
            tar -xf $z -C $Library --strip-components 1
            "MengTo/Skills @ $($man.mengto.commit). Ligue cada skill no painel." | Set-Content (Join-Path $Library 'PINNED.txt')
            Ok "Instalada em $Library"
        }
    }

    # 7 ------------------------------------------------------------------
    Passo 'Configurações do Claude Code (settings.json)'
    $s = Read-Json $Settings
    if ($s) { Copy-Item $Settings "$Settings.antes-do-instalador" -Force; Info "Cópia de segurança: $Settings.antes-do-instalador" }
    else { $s = [pscustomobject]@{} }
    foreach ($k in 'env', 'enabledPlugins', 'extraKnownMarketplaces') { if (-not $s.$k) { $s | Add-Member -NotePropertyName $k -NotePropertyValue ([pscustomobject]@{}) -Force } }
    foreach ($e in $man.env.PSObject.Properties) { $s.env | Add-Member -NotePropertyName $e.Name -NotePropertyValue $e.Value -Force }
    $s.extraKnownMarketplaces | Add-Member -NotePropertyName 'skills-locais' -NotePropertyValue ([pscustomobject]@{ source = [pscustomobject]@{ source = 'directory'; path = $Market } }) -Force
    if (Test-Path $LibRoot) { $s.extraKnownMarketplaces | Add-Member -NotePropertyName 'minhas-skills' -NotePropertyValue ([pscustomobject]@{ source = [pscustomobject]@{ source = 'directory'; path = $LibRoot } }) -Force }
    foreach ($e in $man.enabledPlugins.PSObject.Properties) {
        if (-not $s.enabledPlugins.PSObject.Properties[$e.Name]) { $s.enabledPlugins | Add-Member -NotePropertyName $e.Name -NotePropertyValue $e.Value }
    }
    $libMk = Read-Json (Join-Path $LibRoot '.claude-plugin\marketplace.json')
    foreach ($p in @($libMk.plugins)) {
        if (-not $p.name) { continue }
        $id = "$($p.name)@minhas-skills"
        if (-not $s.enabledPlugins.PSObject.Properties[$id]) { $s.enabledPlugins | Add-Member -NotePropertyName $id -NotePropertyValue $true }
    }
    Write-Json $Settings $s
    Ok 'Telemetria da Vercel desligada. Marketplaces e plugins registrados.'
    if (-not $Teste) { foreach ($e in $man.env.PSObject.Properties) { [Environment]::SetEnvironmentVariable($e.Name, $e.Value, 'User') } }

    # 8 ------------------------------------------------------------------
    Passo 'Instalar os plugins no Claude Code'
    # Teste com Claude isolado: PAINEL_TESTE_CLAUDE=1 usa a pasta .claude de teste (CLAUDE_CONFIG_DIR)
    $testeClaude = $Teste -and $env:PAINEL_TESTE_CLAUDE -eq '1'
    if ($testeClaude) { $env:CLAUDE_CONFIG_DIR = $Claude }
    $cli = if ($Teste -and -not $testeClaude) { $null } else { Get-ClaudeCli }
    if ($Teste -and -not $testeClaude) { Info '(teste) Claude não alterado.' }
    elseif (-not $cli) { Aviso 'Não achei o Claude Code. Abra o app do Claude, entre na aba Code uma vez e rode este instalador de novo.' }
    else {
        Info "Claude Code: $cli"
        # Num PC novo, a entrada em extraKnownMarketplaces não basta: o marketplace precisa ser adicionado no Claude.
        $mkts = [ordered]@{ 'skills-locais' = $Market }
        if ($LibRoot -and (Test-Path (Join-Path $LibRoot '.claude-plugin\marketplace.json'))) { $mkts['minhas-skills'] = $LibRoot }
        $known = (Invoke-Claude $cli @('plugin', 'marketplace', 'list')).Text
        foreach ($m in $mkts.Keys) {
            if ($known -match "(?m)\b$([regex]::Escape($m))\b") {
                $r = Invoke-Claude $cli @('plugin', 'marketplace', 'update', $m)
            } else {
                $r = Invoke-Claude $cli @('plugin', 'marketplace', 'add', $mkts[$m])
            }
            if ($r.Ok) { Ok "Marketplace $m pronto." } else { Aviso "Marketplace ${m}: $($r.Text)" }
        }
        $installed = (Invoke-Claude $cli @('plugin', 'list')).Text
        foreach ($e in $s.enabledPlugins.PSObject.Properties) {
            if ($e.Name -notmatch '@(skills-locais|minhas-skills)$') { continue }
            if ($installed -match [regex]::Escape("> $($e.Name)")) { Info "$($e.Name): já instalado"; continue }
            $r = Invoke-Claude $cli @('plugin', 'install', $e.Name, '--scope', 'user')
            if ($r.Ok -or $r.Text -match 'Successfully|already installed') { Ok $e.Name } else { Aviso "$($e.Name): $($r.Text)" }
        }
    }

    # 9 ------------------------------------------------------------------
    Passo 'Atalhos'
    $target = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $args0  = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$(Join-Path $PanelDir 'PainelSkills.ps1')`""
    $places = if ($Teste) { @(Join-Path $Raiz 'Desktop') } else { @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')) }
    $ws = New-Object -ComObject WScript.Shell
    foreach ($d in $places) {
        New-Item -ItemType Directory -Force $d | Out-Null
        $sc = $ws.CreateShortcut((Join-Path $d 'Painel de Skills Claude.lnk'))
        $sc.TargetPath = $target; $sc.Arguments = $args0; $sc.WorkingDirectory = $PanelDir
        $sc.IconLocation = "$env:SystemRoot\System32\imageres.dll,109"; $sc.Description = 'Liga e desliga plugins, skills e apps do Claude Code'
        $sc.Save(); Ok "Atalho em $d"
    }

    # 10 -----------------------------------------------------------------
    Passo 'Verificação final'
    $checks = [ordered]@{
        'Painel'              = (Test-Path (Join-Path $PanelDir 'PainelSkills.ps1'))
        'Node.js'             = ((Test-Path (Join-Path $Tools 'nodejs\node.exe')) -or [bool](Get-Command node -ErrorAction SilentlyContinue))
        'GitHub CLI'          = (Test-Path (Join-Path $Tools 'gh\bin\gh.exe'))
        'Plugins'             = (Test-Path (Join-Path $Market '.claude-plugin\marketplace.json'))
        'Biblioteca MengTo'   = (Test-Path (Join-Path $Library 'agent-skills'))
        'Minha biblioteca'    = (Test-Path $LibRoot)
        'settings.json'       = [bool](Read-Json $Settings)
    }
    foreach ($c in $checks.Keys) {
        if ($checks[$c]) { Ok $c }
        elseif ($c -eq 'Biblioteca MengTo' -and $SemMengTo) { Info 'Biblioteca MengTo: você escolheu não baixar.' }
        else { Aviso "${c}: não ficou instalado." }
    }
    $e = $null; [void][System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PanelDir 'PainelSkills.ps1'), [ref]$null, [ref]$e)
    if ($e.Count) { Aviso "O script do painel tem $($e.Count) erro(s) de sintaxe." } else { Ok 'Script do painel sem erros.' }

    Write-Host ''
    if ($script:Avisos.Count) {
        Write-Host 'Terminou com avisos:' -ForegroundColor Yellow
        $script:Avisos | ForEach-Object { Write-Host "  - $_" -ForegroundColor Yellow }
    } else { Write-Host 'Instalação concluída sem erros.' -ForegroundColor Green }
    Write-Host ''
    Write-Host 'Próximos passos:' -ForegroundColor White
    Write-Host '  1. Feche e abra o app do Claude para carregar os plugins.'
    Write-Host '  2. Para publicar a sua biblioteca, entre no GitHub uma vez: gh auth login'
    Write-Host '  3. Os apps de desktop ficam no painel, em Apps > Instalar.'
    Write-Host "  Log: $Log" -ForegroundColor DarkGray
    if (-not $Teste -and -not $Silencioso -and (Pergunta 'Abrir o painel agora?')) { Start-Process $target -ArgumentList $args0 }
    $code = 0
}
catch {
    Write-Host ''
    Emit 'ERR' $_.Exception.Message
    Write-Host "ERRO: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "Nada foi apagado. Corrija o problema e rode o instalador de novo. Log: $Log" -ForegroundColor Red
    $code = 1
}
finally {
    if (Test-Path $work) { Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue }
    try { Stop-Transcript | Out-Null } catch {}
    Emit 'DONE' "$code|$Log"
}
exit $code
