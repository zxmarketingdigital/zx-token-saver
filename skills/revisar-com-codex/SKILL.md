---
name: revisar-com-codex
description: "Revisa código de um projeto usando o Codex CLI da OpenAI (modelo GPT-5.6) como segundo par de olhos, e consolida os achados — opcionalmente cruzando com a própria análise do Claude. Use SEMPRE que o Rafael disser: revisar com codex, revisão com codex, codex review, passar no codex, revisar projeto com codex, segundo olhar codex, auditar com codex, code review com codex, o que o codex acha do meu código, revisar com gpt-5.6, revisar com terra, revisar com sol."
model: sonnet
effort: medium
---

# /revisar-com-codex — Revisão de Código via Codex CLI (GPT-5.6)

Usa o **Codex CLI da OpenAI** como revisor externo (segundo modelo, perspectiva independente da do Claude) e consolida os achados num relatório limpo. O Claude **orquestra**: dispara o `codex`, traz a saída, e — se pedido — cruza com a própria revisão pra dar dois pares de olhos.

> **Modelo padrão:** `gpt-5.6-sol` (topo de linha da família "astros" da OpenAI: Sol / Luna / Terra). Requer **Codex Plus** — ativo na conta do Rafael desde 13/Jul/26.
> **Fallback:** se o Sol falhar por plano/quota (`not supported when using Codex with a ChatGPT account` ou `You've hit your usage limit`), cair pra `gpt-5.6-terra` e avisar o Rafael — nunca fingir que revisou.

## Pré-checagem obrigatória (fazer ANTES de anunciar sucesso)

1. **CLI atualizada:** `codex --version` deve ser ≥ `0.144.3`. Se desatualizada, o modelo novo não aparece — atualizar com `sudo npm install -g @openai/codex@latest` (pede senha do Rafael; a global fica em `/usr/local/lib`, dá `EACCES` sem sudo).
2. **Login:** `codex login status` deve dizer `Logged in using ChatGPT`.
3. **Quota:** mesmo no Plus há limite de uso. Se o Codex retornar `You've hit your usage limit ... try again at <data>`, a revisão com Sol **não roda** até resetar — cair pro `gpt-5.6-terra` e/ou reportar ao Rafael, nunca fingir que revisou.

## Config já pronta (não precisa mexer)

O `~/.codex/config.toml` do Rafael já tem: `approval_policy = "never"`, `sandbox_mode = "danger-full-access"`, e os projetos principais como `trust_level = "trusted"`. O `-c model="..."` **sobrescreve o default `gpt-5.5` só nesta chamada** — não altera a config permanente.

## Passos

```bash
CODEX_MODEL="gpt-5.6-sol"   # padrão (Codex Plus ativo); fallback "gpt-5.6-terra" se plano/quota falhar
```

1. **Detectar contexto do projeto:** `pwd`; `git rev-parse --is-inside-work-tree 2>/dev/null`; `git status --short`; `git log --oneline -5`.

2. **Escolher o escopo da revisão** (perguntar ao Rafael se ambíguo):
   - **Mudanças pendentes** (staged + unstaged + untracked): `--uncommitted`
   - **Branch vs base** (ex: feature vs main): `--base <branch>`
   - **Revisão livre / dirigida** (foco específico, ou projeto sem git): usar `codex exec`

3. **Rodar o Codex** — o `codex review` é nativo e não-interativo (precisa estar dentro de um repo git):

   ```bash
   # Mudanças pendentes:
   codex review --uncommitted -c model="$CODEX_MODEL"

   # Branch contra base:
   codex review --base main -c model="$CODEX_MODEL"

   # Com instruções de foco (ex: segurança, RLS, performance):
   codex review --uncommitted -c model="$CODEX_MODEL" "foque em bugs de correção e segurança (auth, RLS, injeção)"
   ```

   **Fora de repo git** (ou revisão de arquivo/pasta solta) usar `exec` com `--skip-git-repo-check`:
   ```bash
   codex exec --skip-git-repo-check -c model="$CODEX_MODEL" "revise <caminho/arquivo> buscando bugs de correção, simplificações e riscos de segurança. Liste achados por severidade."
   ```

4. **Consolidar** a saída do Codex num relatório em Markdown pro Rafael: achados ordenados por severidade (Crítico → Alto → Médio → Baixo), com `arquivo:linha` clicável quando houver.

5. **(Opcional, se o Rafael pedir "dois olhos" / "cruza com a sua análise")** rodar a própria revisão do Claude sobre o mesmo escopo e apresentar lado a lado: onde os dois concordam (alta confiança) e onde divergem (vale investigar). Duas perspectivas independentes > uma só.

## Gotchas conhecidos

| Sintoma | Causa / Fix |
|---------|-------------|
| `The 'gpt-5.6-sol' model is not supported ... ChatGPT account` | Sol exige Codex **Plus/pago** (ativo na conta do Rafael). Se aparecer, o login/plano caiu → cair pra `gpt-5.6-terra` e avisar. |
| `You've hit your usage limit ... try again at <data>` | Quota esgotada (mesmo no Plus). Esperar reset ou usar `gpt-5.6-terra`. |
| `Not inside a trusted directory and --skip-git-repo-check was not specified` | Rodar de dentro de um projeto trusted, ou adicionar `--skip-git-repo-check` no `codex exec`. |
| `Model metadata for 'gpt-5.6-X' not found. Defaulting to fallback` | Cache de modelos desatualizado — funciona mesmo assim; só some ao atualizar a CLI. |
| `command not found: timeout` | macOS não tem `timeout` nativo. Rodar sem, ou usar `gtimeout` (coreutils). |
| `codex update` dá `EACCES` | Global em `/usr/local/lib` é do root → `sudo npm install -g @openai/codex@latest`. |

## Relação com outras revisões

Isto é um revisor **externo** (OpenAI). Pra revisão nativa do Claude, ver `/code-review`, `/team-review`, `/sugerir-revisao`. Pra delegar continuação de trabalho ao Codex (não revisão), ver `codex-handoff`.
