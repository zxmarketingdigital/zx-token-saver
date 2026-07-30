---
name: codex-handoff
description: "Gera contexto completo para o Codex continuar um projeto de onde o Claude parou. Use quando o usuario disser: handoff para codex, passar para codex, codex continuar, gerar contexto codex, delegar para codex, codex rescue, continuar no codex, deixar codex terminar."
model: sonnet
effort: medium
---

# /codex-handoff — Gerar Contexto para o Codex Continuar

Analisa o estado atual do projeto e gera um prompt autocontido pronto para `/codex:rescue "..."`. O Codex não tem acesso ao histórico — tudo que ele precisa deve estar no prompt.

## Passos

1. Detectar projeto: `pwd`, `git log --oneline -10`, `git diff HEAD | head -200`, `git status --short`
2. Ler `CLAUDE.md` do projeto + `~/.claude/.token-saver/projects/{slug}.json`
3. Listar arquivos modificados recentemente + estrutura de arquivos relevantes (`.ts`, `.py`, `.js`)
4. Ler arquivos-chave mencionados no contexto como "próximo passo"
5. Sintetizar SESSION CONTEXT: decisões desta conversa que não estão no código, abordagens descartadas, lógica de negócio explicada
6. Gerar prompt estruturado com: PROJECT, STACK, SESSION CONTEXT, DONE, CURRENT STATE, NEXT STEP, KEY FILES, PATTERN TO FOLLOW, CONSTRAINTS
7. Exibir prompt + perguntar se roda agora (`/codex:rescue` ou `! codex --approval-mode auto-edit`)

## Regras

- NEXT STEP deve ser executável (não "continuar", mas "implementar POST /X em src/routes/Y.ts")
- Sempre mencionar caminhos relativos e padrão a seguir
- Incluir o que NÃO pode quebrar em CONSTRAINTS

## Variante: CHIP (nova sessão Claude) — DEFAULT em 2 gatilhos

Em vez de um prompt pro `/codex:rescue`, a saída é um **chip** criado via `mcp__ccd_session__spawn_task`, que abre uma sessão Claude limpa com o `prompt` autocontido já carregado. Dois gatilhos usam essa variante (regra completa em `~/.claude/CLAUDE.md` → "Criar CHIP de handoff/contexto — 2 gatilhos"):

**Gatilho A — contexto ficou grande (continuar a MESMA tarefa).** Disparado pelo hook `context-handoff-chip.js` aos ~65% de uso. O `prompt` é o handoff do trabalho em andamento (passos 1-6 acima: PROJETO, DONE, ESTADO, NEXT STEP, KEY FILES, DECISÕES, CONSTRAINTS). Aviso: `Chip de handoff criado — clique pra continuar em nova sessão; ou rode /compact se preferir seguir aqui.` Não bloquear — seguir trabalhando.

**Gatilho B — troca de contexto (iniciar tarefa DIFERENTE limpa).** Julgamento meu: uma tarefa FINALIZOU e o Rafael começa algo diferente e substancial. Aqui o `prompt` é o **BRIEF da tarefa NOVA** (o que ele acabou de pedir + contexto mínimo pra executar), NÃO o handoff da que acabou. **Barrar antes de mergulhar em B**, criar o chip, avisar `<B> é contexto novo — criei um chip pra rodar limpo (não mistura com <A>); clique pra abrir, ou me diz "aqui mesmo" que eu toco nesta sessão.` e **aguardar** a escolha.

Parâmetros do `spawn_task` (ambos):
- `title`: imperativo curto (A: `"Continuar <tarefa> em <projeto>"`; B: `"Fazer <B> em <projeto>"`).
- `prompt`: **autocontido** — a nova sessão NÃO vê esta conversa. Colar o bloco estruturado inteiro.
- `tldr`: 1-2 frases do que a sessão vai fazer (sem paths/código).
- `cwd`: só se o trabalho for em outro repo que não o cwd atual.

Regras da variante chip (valem pros 2 gatilhos):
- **Chip é o default**; `/compact` fica como alternativa oferecida na mesma linha (gatilho A); handoff pro Codex só se o Rafael pedir.
- **Critério anti-ruído:** só criar chip pra coisa **substancial**. NÃO criar pra pergunta pontual, tarefa mecânica (<5 min), continuação/ajuste do mesmo tema, ou se o Rafael já disse que vai encerrar.
- Chip é UI in-session — **nunca** disparar email/WhatsApp junto (respeita [[feedback_nao_criar_alertas_email_automaticos]]).
- Um chip por gatilho; se a condição persiste, atualizar o Rafael sem criar outro (a menos que o escopo mude).
