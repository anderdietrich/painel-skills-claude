# Painel de Skills do Claude

Um painel para Windows que liga e desliga os plugins e as skills do **Claude Code**.
O painel também instala apps do GitHub. Antes de instalar, ele faz uma análise de segurança.

| Início | Progresso | Fim |
|---|---|---|
| ![Início](docs/instalador-1.png) | ![Progresso](docs/instalador-2.png) | ![Fim](docs/instalador-3.png) |

## Instalar

1. Baixe **Instalar-Painel-de-Skills.exe** na página [Releases](../../releases/latest).
2. Dê dois cliques no arquivo. Abre uma janela. Nenhum terminal aparece.
3. Clique em **Instalar**. A janela mostra cada passo.
4. No fim, clique em **Concluir**. Feche e abra o app do Claude.

O .exe não tem assinatura digital. Por isso, o Windows pode mostrar "O Windows protegeu o computador".
Nesse caso, clique em **Mais informações** e depois em **Executar assim mesmo**.
Para conferir o arquivo, compare o SHA-256 com o valor da página da release:

```powershell
Get-FileHash .\Instalar-Painel-de-Skills.exe -Algorithm SHA256
```

Requisitos: Windows 10 ou 11 de 64 bits, o app do Claude com a aba Code aberta uma vez, e internet.
Não precisa de administrador.

## O que o instalador faz

- Instala o Node.js v26.15.1 e o GitHub CLI 2.108.0 na pasta `%USERPROFILE%\tools`.
  Ele confere o SHA-256 de cada download e a assinatura digital do `gh.exe`.
- Instala o painel em `%USERPROFILE%\tools\painel-skills`, com atalho no desktop e no Menu Iniciar.
- Instala 11 plugins auditados, com versões fixas, num marketplace local (`skills-locais`).
- Baixa as 301 skills do [MengTo/Skills](https://github.com/MengTo/Skills) (opcional, 218 MB). Todas começam desligadas.
- Cria a sua biblioteca `%USERPROFILE%\minhas-skills`. O painel publica essa pasta no seu GitHub.
- Faz cópia de segurança do `settings.json` e do marketplace antes de mudar.

Pode rodar de novo. Ele pula o que já existe.

## O painel

| Página | O que faz |
|---|---|
| Minha biblioteca | Cria skills suas e publica no seu repositório `claude-skills` no GitHub |
| Plugins e skills | Liga, desliga e desinstala plugins |
| Biblioteca MengTo | Liga e desliga cada uma das 301 skills |
| Apps | Abre, instala e desinstala apps de desktop |
| Adicionar do GitHub | Cole um link. O painel analisa o código e mostra o risco antes de instalar |

## Plugins incluídos

| Plugin | Origem | Versão | Risco |
|---|---|---|---|
| emil | emilkowalski/skills | 82d613b | Baixo |
| interfaces | jakubkrehel/skills | f8457b0 | Baixo |
| obsidian | kepano/obsidian-skills | 1.2.4 | Baixo |
| superpowers | obra/superpowers | v7.1.0 | Baixo |
| i-have-adhd | ayghri/i-have-adhd | v0.5.0 | Baixo |
| andrej-karpathy-skills | forrestchang/andrej-karpathy-skills | 2c60614 | Baixo |
| elaya-design | elayadesign/ai-design-skills | 456d9e0 | Baixo |
| supabase | supabase-community/supabase-plugin | v0.1.17 (somente leitura) | Médio |
| vercel | vercel/vercel-plugin | v0.58.3 (telemetria desligada) | Médio |
| obsidian-wiki | Ar9av/obsidian-wiki | v2026.12.5 (só skills) | Médio |
| chrome-devtools | ChromeDevTools/chrome-devtools-mcp | 1.17.0 (perfil isolado) | Médio |

As licenças estão em [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md). A segurança está em [SECURITY.md](SECURITY.md).

## Para quem quer mexer no código

```
painel/       o painel (PowerShell + WPF)
instalador/   o motor (instalar.ps1), a janela (instalador-gui.ps1) e o .exe (Launcher.cs)
docs/         imagens
```

Para gerar o instalador a partir de um PC com o painel instalado (o .exe sai na raiz):

```powershell
powershell -ExecutionPolicy Bypass -File instalador\gerar-pacote.ps1
```

O script para se achar o seu nome de usuário, o nome do PC, e-mails ou chaves nos arquivos.
Ponha outros termos proibidos em `instalador\privado.txt` (um por linha). Esse arquivo não vai para o GitHub.

Para publicar uma versão nova: `instalador\publicar.ps1 -Versao 1.0.1`.

Opções do motor (uso avançado): `instalar.ps1 -SemMengTo -Silencioso`.

## Licença

MIT. Veja [LICENSE](LICENSE).