# Segurança

## O que o projeto faz para proteger você

**Downloads**
- Cada download tem um SHA-256 fixo no `manifest.json`. Se o valor não bater, o instalador apaga o arquivo e para.
- O instalador confere a assinatura digital do `gh.exe` (GitHub, Inc.).
- O pacote embutido (painel e plugins) também tem SHA-256 conferido antes de instalar.

**Plugins**
- Todos os plugins têm versão fixa (tag ou commit). Nada atualiza sozinho.
- Supabase usa o servidor MCP em modo somente leitura (`read_only=true`).
- A telemetria da Vercel fica desligada (`VERCEL_PLUGIN_TELEMETRY=off`).
- O chrome-devtools roda com perfil isolado e sem estatísticas de uso (`--isolated=true --no-usage-statistics`).
- O instalador não grava nenhuma senha, token ou chave nas configurações.

**Adicionar do GitHub**
- O painel baixa o repositório numa pasta separada e analisa o código antes de instalar.
- A análise procura: download e execução de scripts, `Invoke-Expression`, `eval`, leitura de chaves do ambiente,
  processos filhos, telemetria, hooks e servidores MCP.
- Risco médio ou alto: o painel pede que você aceite o risco antes de instalar.
- Apps: o painel confere o SHA-256 publicado pelo GitHub e mostra se o instalador tem assinatura digital.

**Minha biblioteca**
- Antes de publicar, o painel procura tokens (GitHub, Anthropic, OpenAI, AWS, Google, Slack), chaves privadas,
  JWT, senhas no texto, e-mails e caminhos com o nome do usuário. Se achar, ele não publica.
- O repositório da biblioteca é público. Não ponha dados pessoais nele.

**Privacidade do pacote**
- `gerar-pacote.ps1` tira o nome do usuário dos caminhos e confere todos os arquivos antes de compilar o .exe.
  Se achar o nome do usuário, o nome do PC, e-mails ou chaves, ele para.

## Limites conhecidos

- O .exe não tem assinatura digital. Confira o SHA-256 da release antes de abrir.
- O instalador roda o PowerShell com `-ExecutionPolicy Bypass` só para os scripts dele. A política do sistema não muda.
- A análise do GitHub é uma ajuda, não uma garantia. Leia o código de quem você não conhece.
- Os apps de desktop podem pedir administrador (por exemplo, o RustDesk). O painel avisa antes.

## Relatar um problema

Abra uma issue com o título "Segurança" e sem dados sensíveis. Para algo grave, use
[Report a vulnerability](../../security/advisories/new).