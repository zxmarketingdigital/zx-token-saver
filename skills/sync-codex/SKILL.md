---
name: sync-codex
description: "Sincroniza o Codex CLI com o Claude Code — contexto (AGENTS.md) + skills por symlink em ~/.codex/. Use SEMPRE que o Rafael disser: sincroniza o codex, sincronizar codex com claude, atualiza o codex, o codex tá desatualizado, passar as skills pro codex, codex não conhece a skill X, codex sem contexto, espelhar claude no codex, sync codex, o codex não sabe do ZX LAB, verificar se o codex tá sincronizado, quantas skills o codex tem. NÃO confundir com /sync-macs (Mac Mini ↔ MacBook) nem com /codex-handoff (passar UM projeto pro Codex)."
model: haiku
effort: medium
---

# /sync-codex — Espelha o Claude Code no Codex CLI

O Codex roda no ChatGPT do Rafael (zero cota Claude) e é onde o modo econômico manda implementar.
Para ele ser útil, precisa das mesmas skills e do mesmo contexto ZX LAB do Claude.

**Não confunda:** `/sync-macs` é Mac Mini ↔ MacBook. `/codex-handoff` passa UM projeto.
Esta skill é Claude → Codex, na mesma máquina.

## Como funciona (leia antes de "consertar" algo)

| Peça | O quê |
|---|---|
| `~/.codex/AGENTS.md` | Contexto global do Codex — regras críticas + tabela de equivalência de ferramentas + lista do que não roda lá. **Arquivo real, escrito à mão.** |
| `~/.codex/skills/<nome>` | **Symlink** → `~/.claude/skills/<nome>`. Nunca cópia. |
| `~/.codex/rules-claude` | Symlink → `~/.claude/rules` |
| `~/bin/sync-codex.sh` | Reclassifica e refaz os symlinks. Idempotente. |
| task `sync-codex-diario` | agende 1x/dia (cron, LaunchAgent ou `/schedule`) |
| `~/.claude/.token-saver/sync-codex-state.json` | Heartbeat (lido pelo `/status`) |

**Symlink, nunca cópia** — foi a cópia estática de abril/26 que deixou a `encerrar` do Codex 4 meses
defasada sem ninguém perceber. Como o symlink nunca defasa, o cron existe só pro **delta**:
skill nova, skill removida, ou skill que mudou de balde.

## Passos

```bash
~/bin/sync-codex.sh --dry-run    # ver o que mudaria
~/bin/sync-codex.sh              # aplicar
```

Saída esperada: 4 linhas (portáveis / parciais / incompatíveis / órfãos removidos) e exit 0.

Depois confirme o heartbeat:

```bash
cat ~/.claude/.token-saver/sync-codex-state.json
```

`status: "ok"` e `agents_md_bytes` acima de ~15000. **`status: "falha"` com `agents_md_bytes` baixo
significa que o AGENTS.md foi truncado ou apagado — o Codex está sem contexto ZX LAB.** Nesse caso
restaure o AGENTS.md (ver "Reconstruir o AGENTS.md" abaixo) antes de qualquer outra coisa.

## A classificação em 3 baldes

O script faz `grep -E` no `SKILL.md` de cada skill do Claude:

| Balde | Critério | Vai pro Codex? |
|---|---|---|
| **INCOMPATÍVEL** | casa `Workflow\|subagent\|Agent tool\|Agent(\|spawn_task\|TaskCreate\|agentType\|superpowers:\|team-plan\|team-review` | ❌ symlink é removido se existir |
| **PARCIAL** | casa `mcp__` | ✅ (o Codex chama as APIs por script/curl) |
| **PORTÁVEL** | resto | ✅ |

O critério é **conservador de propósito** — prefere deixar de fora a mandar uma skill que vai falhar
no meio. Se uma skill legítima cair em INCOMPATÍVEL só por mencionar "Workflow" numa nota de rodapé,
o certo é **reescrever a menção no SKILL.md original**, não afrouxar o regex.

**Skills nativas do Codex nunca são tocadas** (são diretórios REAIS, o script só mexe em `[ -L ]`):
`.system`, `cloudflare`, `wrangler`, `agents-sdk`, `durable-objects`, `sandbox-sdk`, `web-perf`,
`workers-best-practices`, `codex-primary-runtime`.

## Versões adaptadas para o Codex

Algumas skills incompatíveis ganharam uma versão própria em `~/.codex/skills/<nome>/SKILL.md`
(**diretório real, não symlink**) onde o fan-out de `Agent` virou `codex exec` paralelo e o
`Workflow` virou etapas sequenciais. O `sync-codex.sh` não mexe nelas justamente porque são reais.

Ao editar a versão do Claude de uma skill que tem par adaptado, **atualize as duas** — mesma armadilha
das áreas de membros por turma. Para listar quais têm par adaptado:

```bash
find ~/.codex/skills -maxdepth 1 -type d ! -name skills -exec basename {} \;
```

## Reconstruir o AGENTS.md

Não é gerado por script — é curado. Se precisar refazer, ele tem que conter, nesta ordem:

1. Idioma (português) e a instrução de **ler** `~/CLAUDE.md`, `~/CONTEXT.md`, `~/.claude/CLAUDE.md`
   e o `MEMORY.md` — nunca duplicar o conteúdo deles aqui (duplicata defasa).
2. As regras permanentes cujo descumprimento causa dano: domínio ocupado antes de `wrangler pages deploy`,
   commit+push+deploy como uma entrega, scan de segredo por CONTEÚDO, setup em todas as turmas,
   checklist de análise de produção, safe-zone de criativo, copy é decisão do Rafael,
   prova social só de fonte real versionada (nunca placeholder).
3. A **tabela de equivalência** Claude → Codex (MCP → script `.py` em `~/.claude/mcp-servers/`).
4. A lista das skills que não rodam lá, para o Codex avisar em vez de tentar e falhar.

## Limitação conhecida do Codex

Ele avisa: *"Skill descriptions were shortened to fit the 2% skills context budget"*. Com ~180 skills
ele **vê todas**, mas trunca as descrições — então descoberta por gatilho de linguagem natural é
**menos confiável** lá. No Codex, chame a skill pelo nome.

## Verificação de ponta a ponta (quando desconfiar)

```bash
cd ~ && codex exec --sandbox read-only --skip-git-repo-check \
  "Sem rodar comandos: qual comando eu uso antes de um wrangler pages deploy, e cite 3 skills que você tem?" < /dev/null
```

Se ele não souber responder `zx-dominio-livre`, o AGENTS.md não está sendo lido.
