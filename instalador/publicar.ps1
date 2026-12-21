# Publica o código no GitHub e cria uma release com o instalador.
# Sem git: usa a API do GitHub pelo gh. Precisa de "gh auth login" feito uma vez.
# Uso: publicar.ps1 -Versao 1.0.1 [-Repo usuario/painel-skills-claude]
param([Parameter(Mandatory)][string]$Versao, [string]$Repo)

$ErrorActionPreference = 'Stop'
$Here  = Split-Path -Parent $MyInvocation.MyCommand.Path
$Root  = Split-Path -Parent $Here
$GhExe = Join-Path $env:USERPROFILE 'tools\gh\bin\gh.exe'
$Exe   = Join-Path $Root 'Instalar Painel de Skills.exe'
$Utf8  = New-Object System.Text.UTF8Encoding($false)
# Nunca sobem: saídas do build, cópias, logs e a lista de termos privados
$Ignore = '^instalador\\pacote\\|\.exe$|\.bak$|\.log$|^instalador\\privado\.txt$|(^|\\)(desktop\.ini|Thumbs\.db)$'

function Gh([string[]]$a) {
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    $out = & $GhExe @a 2>&1 | ForEach-Object { "$_" }; $ok = ($LASTEXITCODE -eq 0)
    $ErrorActionPreference = $old
    return [pscustomobject]@{ Ok = $ok; Text = ($out -join "`n").Trim() }
}
function TempJson($o) { $f = [IO.Path]::GetTempFileName(); [IO.File]::WriteAllText($f, ($o | ConvertTo-Json -Depth 20 -Compress), $Utf8); return $f }

# 1. Gera o pacote e o .exe. O gerador para se achar dados pessoais ou segredos.
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Here 'gerar-pacote.ps1')
if ($LASTEXITCODE -ne 0) { throw 'O gerador parou. Nada foi publicado.' }

# 2. Repositório
$user = (Gh @('api', 'user', '--jq', '.login')).Text
if (-not $user) { throw 'Entre no GitHub primeiro: gh auth login' }
if (-not $Repo) { $Repo = "$user/painel-skills-claude" }
if (-not (Gh @('api', "repos/$Repo", '--jq', '.full_name')).Ok) {
    $c = Gh @('repo', 'create', $Repo, '--public', '--description', 'Painel para Windows que liga e desliga plugins e skills do Claude Code. Instalador sem terminal.')
    if (-not $c.Ok) { throw "Não consegui criar o repositório: $($c.Text)" }
}
$ref = Gh @('api', "repos/$Repo/git/ref/heads/main", '--jq', '.object.sha')
if (-not $ref.Ok) {
    $f = TempJson @{ message = 'Initial commit'; content = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $Root 'README.md'))); branch = 'main' }
    $r = Gh @('api', '-X', 'PUT', "repos/$Repo/contents/README.md", '--input', $f); Remove-Item $f
    if (-not $r.Ok) { throw "Falha no primeiro envio: $($r.Text)" }
    $ref = Gh @('api', "repos/$Repo/git/ref/heads/main", '--jq', '.object.sha')
}

# 3. Um commit com a pasta inteira (a pasta local é a fonte da verdade)
$tree = @()
foreach ($file in (Get-ChildItem $Root -Recurse -File -Force)) {
    $rel = $file.FullName.Substring($Root.Length + 1)
    if ($rel -match $Ignore) { continue }
    $f = TempJson @{ content = [Convert]::ToBase64String([IO.File]::ReadAllBytes($file.FullName)); encoding = 'base64' }
    $b = Gh @('api', '-X', 'POST', "repos/$Repo/git/blobs", '--input', $f, '--jq', '.sha'); Remove-Item $f
    if (-not $b.Ok) { throw "Falha ao enviar $rel : $($b.Text)" }
    $tree += @{ path = ($rel -replace '\\', '/'); mode = '100644'; type = 'blob'; sha = $b.Text }
    Write-Host "  enviado $rel"
}
$f = TempJson @{ tree = $tree }; $t = Gh @('api', '-X', 'POST', "repos/$Repo/git/trees", '--input', $f, '--jq', '.sha'); Remove-Item $f
if (-not $t.Ok) { throw "Falha na árvore: $($t.Text)" }
$f = TempJson @{ message = "Versão $Versao"; tree = $t.Text; parents = @($ref.Text) }; $c = Gh @('api', '-X', 'POST', "repos/$Repo/git/commits", '--input', $f, '--jq', '.sha'); Remove-Item $f
if (-not $c.Ok) { throw "Falha no commit: $($c.Text)" }
$f = TempJson @{ sha = $c.Text }; $u = Gh @('api', '-X', 'PATCH', "repos/$Repo/git/refs/heads/main", '--input', $f); Remove-Item $f
if (-not $u.Ok) { throw "Falha ao atualizar a main: $($u.Text)" }

# 4. Release com o .exe
$asset = Join-Path $env:TEMP 'Instalar-Painel-de-Skills.exe'
Copy-Item $Exe $asset -Force
$sha = (Get-FileHash $asset).Hash.ToLower()
$notes = @"
## Instalar

1. Baixe **Instalar-Painel-de-Skills.exe** (abaixo).
2. Dê dois cliques. Abre uma janela, sem terminal.
3. Clique em **Instalar**.

O .exe não tem assinatura digital. Se o Windows mostrar "O Windows protegeu o computador", clique em **Mais informações** e depois em **Executar assim mesmo**.

**SHA-256** de Instalar-Painel-de-Skills.exe:
``````
$sha
``````
Confira com: ``Get-FileHash .\Instalar-Painel-de-Skills.exe -Algorithm SHA256``
"@
$nf = Join-Path $env:TEMP 'notas-release.md'; [IO.File]::WriteAllText($nf, $notes, $Utf8)
$r = Gh @('release', 'create', "v$Versao", $asset, '--repo', $Repo, '--target', 'main', '--title', "Painel de Skills $Versao", '--notes-file', $nf)
Remove-Item $asset, $nf -ErrorAction SilentlyContinue
if (-not $r.Ok) { throw "Falha na release: $($r.Text)" }
Write-Host "Publicado: https://github.com/$Repo" -ForegroundColor Green
Write-Host "Release:   $($r.Text)" -ForegroundColor Green
Write-Host "SHA-256:   $sha"
