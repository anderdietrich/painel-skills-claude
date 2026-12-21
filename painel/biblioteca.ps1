# Funções da "Minha biblioteca": pasta local de skills + repositório público no GitHub.
# Publica com a API do GitHub (gh api), sem precisar do git.

$LibRoot   = Join-Path $env:USERPROFILE 'minhas-skills'   # outro lugar: ponha libRoot no config.json
$ReportUrl = 'https://github.com/anderdietrich/painel-skills-claude/blob/main/SECURITY.md'
$LibCfg    = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'config.json'
if (Test-Path $LibCfg) {
    $cfg = [IO.File]::ReadAllText($LibCfg).TrimStart([char]0xFEFF) | ConvertFrom-Json
    if ($cfg.libRoot) { $LibRoot = $cfg.libRoot }
    if ($cfg.reportUrl) { $ReportUrl = $cfg.reportUrl }
}
$LibMkt    = 'minhas-skills'
$GhExe     = Join-Path $env:USERPROFILE 'tools\gh\bin\gh.exe'
$LibIgnore = '\.bak$|(^|\\)(desktop\.ini|Thumbs\.db|\.DS_Store)$|(^|\\)\.git(\\|$)'
$Utf8NB    = New-Object System.Text.UTF8Encoding($false)

function Invoke-Gh([string[]]$ghArgs) {
    $out = & $GhExe @ghArgs 2>&1 | ForEach-Object { "$_" }
    return [pscustomobject]@{ Ok = ($LASTEXITCODE -eq 0); Text = ($out -join "`n") }
}
function Get-GhUser {
    $r = Invoke-Gh @('api', 'user', '--jq', '.login')
    if ($r.Ok) { return $r.Text.Trim() } else { return $null }
}
function Get-LibRepo {
    $u = Get-GhUser
    if (-not $u) { return $null }
    return "$u/claude-skills"
}

function Get-LibPlugins {
    $mf = Join-Path $LibRoot '.claude-plugin\marketplace.json'
    if (-not (Test-Path $mf)) { return @() }
    $m = [IO.File]::ReadAllText($mf).TrimStart([char]0xFEFF) | ConvertFrom-Json
    foreach ($p in $m.plugins) {
        $dir = Join-Path $LibRoot ($p.source.TrimStart('.', '/') -replace '/', '\')
        $skills = @(Get-ChildItem (Join-Path $dir 'skills') -Recurse -Filter SKILL.md -ErrorAction SilentlyContinue)
        [pscustomobject]@{ Name = $p.name; Description = $p.description; Dir = $dir; Skills = $skills.Count
            Hooks = (Test-Path (Join-Path $dir 'hooks\hooks.json')) }
    }
}

function New-LibSkill($name, $description) {
    $name = ($name.ToLower() -replace '[^a-z0-9-]', '-').Trim('-')
    if (-not $name) { throw 'Nome inválido.' }
    $dir = Join-Path $LibRoot "plugins\$name"
    if (Test-Path $dir) { throw "Já existe uma skill com o nome $name." }
    New-Item -ItemType Directory -Force (Join-Path $dir '.claude-plugin'), (Join-Path $dir "skills\$name") | Out-Null
    $pj = [ordered]@{ name = $name; version = '1.0.0'; description = $description; license = 'MIT' }
    [IO.File]::WriteAllText((Join-Path $dir '.claude-plugin\plugin.json'), ($pj | ConvertTo-Json), $Utf8NB)
    $skill = "---`nname: $name`ndescription: $description`n---`n`n# $name`n`nEscreva aqui as instruções da skill.`n"
    [IO.File]::WriteAllText((Join-Path $dir "skills\$name\SKILL.md"), $skill, $Utf8NB)
    $mf = Join-Path $LibRoot '.claude-plugin\marketplace.json'
    $m = [IO.File]::ReadAllText($mf).TrimStart([char]0xFEFF) | ConvertFrom-Json
    $m.plugins = @($m.plugins) + [pscustomobject]@{ name = $name; source = "./plugins/$name"; description = $description }
    [IO.File]::WriteAllText($mf, ($m | ConvertTo-Json -Depth 10), $Utf8NB)
    return $dir
}

function Write-TempJson($obj) {
    $f = [IO.Path]::GetTempFileName()
    [IO.File]::WriteAllText($f, ($obj | ConvertTo-Json -Depth 20 -Compress), $Utf8NB)
    return $f
}

# Procura senhas, chaves e dados pessoais antes de publicar. Se achar, não publica.
$SecretPatterns = [ordered]@{
    'Token do GitHub'          = 'gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,}'
    'Chave da Anthropic'       = 'sk-ant-[A-Za-z0-9_-]{20,}'
    'Chave da OpenAI'          = 'sk-(proj-)?[A-Za-z0-9]{32,}'
    'Chave da AWS'             = 'AKIA[0-9A-Z]{16}'
    'Chave do Google'          = 'AIza[0-9A-Za-z_-]{35}'
    'Token do Slack'           = 'xox[abprs]-[A-Za-z0-9-]{10,}'
    'Chave privada'            = '-----BEGIN [A-Z ]*PRIVATE KEY-----'
    'JWT'                      = 'eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.'
    'Senha no texto'           = '(?i)(password|senha|passwd|pwd)\s*[:=]\s*\S{4,}'
    'Caminho com seu usuário'  = '(?i)[A-Z]:\\Users\\[^\\\s"]+'
    'E-mail'                   = '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
}
function Find-Secrets($root) {
    $hits = @()
    foreach ($file in (Get-ChildItem $root -Recurse -File -Force)) {
        $rel = $file.FullName.Substring($root.Length + 1)
        if ($rel -match $LibIgnore -or $file.Length -gt 2MB) { continue }
        if ($file.Name -match '^(\.env.*|.*\.(pem|key|pfx|p12)|id_rsa.*|credentials.*)$') { $hits += "$rel : arquivo de credenciais"; continue }
        $text = [IO.File]::ReadAllText($file.FullName)
        foreach ($k in $SecretPatterns.Keys) {
            foreach ($m in [regex]::Matches($text, $SecretPatterns[$k])) {
                if ($k -eq 'E-mail' -and $m.Value -match '@(example\.(com|org)|users\.noreply\.github\.com|anthropic\.com)$') { continue }
                $hits += "$rel : $k"; break
            }
        }
    }
    return $hits
}
# Envia a pasta inteira como um commit. A pasta local é a fonte da verdade:
# arquivos apagados aqui também somem do GitHub.
function Publish-Library($message) {
    $found = @(Find-Secrets $LibRoot)
    if ($found.Count) { throw ("Não publiquei. Achei dados que parecem sensíveis:`n- " + (($found | Select-Object -First 15) -join "`n- ") + "`n`nApague esses dados e tente de novo.") }
    $repo = Get-LibRepo
    if (-not $repo) { throw 'Você não entrou no GitHub. Rode: gh auth login' }
    $exists = Invoke-Gh @('api', "repos/$repo", '--jq', '.full_name')
    if (-not $exists.Ok) {
        $c = Invoke-Gh @('repo', 'create', $repo, '--public', '--description', 'My Claude Code skills (ASD-STE100 and more).')
        if (-not $c.Ok) { throw "Não consegui criar o repositório: $($c.Text)" }
    }
    $ref = Invoke-Gh @('api', "repos/$repo/git/ref/heads/main", '--jq', '.object.sha')
    if (-not $ref.Ok) {
        # Repositório vazio: o primeiro arquivo cria a branch main
        $readme = Join-Path $LibRoot 'README.md'
        $b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($readme))
        $f = Write-TempJson @{ message = 'Initial commit'; content = $b64; branch = 'main' }
        $r = Invoke-Gh @('api', '-X', 'PUT', "repos/$repo/contents/README.md", '--input', $f); Remove-Item $f
        if (-not $r.Ok) { throw "Falha no primeiro envio: $($r.Text)" }
        $ref = Invoke-Gh @('api', "repos/$repo/git/ref/heads/main", '--jq', '.object.sha')
    }
    $parent = $ref.Text.Trim()
    $tree = @()
    foreach ($file in (Get-ChildItem $LibRoot -Recurse -File -Force)) {
        $rel = $file.FullName.Substring($LibRoot.Length + 1)
        if ($rel -match $LibIgnore) { continue }
        $f = Write-TempJson @{ content = [Convert]::ToBase64String([IO.File]::ReadAllBytes($file.FullName)); encoding = 'base64' }
        $b = Invoke-Gh @('api', '-X', 'POST', "repos/$repo/git/blobs", '--input', $f, '--jq', '.sha'); Remove-Item $f
        if (-not $b.Ok) { throw "Falha ao enviar $rel : $($b.Text)" }
        $tree += @{ path = ($rel -replace '\\', '/'); mode = '100644'; type = 'blob'; sha = $b.Text.Trim() }
    }
    $f = Write-TempJson @{ tree = $tree }
    $t = Invoke-Gh @('api', '-X', 'POST', "repos/$repo/git/trees", '--input', $f, '--jq', '.sha'); Remove-Item $f
    if (-not $t.Ok) { throw "Falha ao montar a árvore: $($t.Text)" }
    $f = Write-TempJson @{ message = $message; tree = $t.Text.Trim(); parents = @($parent) }
    $c = Invoke-Gh @('api', '-X', 'POST', "repos/$repo/git/commits", '--input', $f, '--jq', '.sha'); Remove-Item $f
    if (-not $c.Ok) { throw "Falha no commit: $($c.Text)" }
    $f = Write-TempJson @{ sha = $c.Text.Trim() }
    $u = Invoke-Gh @('api', '-X', 'PATCH', "repos/$repo/git/refs/heads/main", '--input', $f); Remove-Item $f
    if (-not $u.Ok) { throw "Falha ao atualizar a branch: $($u.Text)" }
    return "https://github.com/$repo"
}
