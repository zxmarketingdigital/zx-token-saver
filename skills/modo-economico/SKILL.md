---
name: modo-economico
description: "Liga/desliga/status do MODO ECONÔMICO de cota Claude — DOIS eixos independentes e combináveis. CODEX: a escrita de código é delegada ao Codex (codex exec, sandbox workspace-write, roda no ChatGPT do Rafael = ZERO cota Claude), Claude só orquestra + revisa. Tem 2 NÍVEIS: normal (default) = Codex Sol implementa; super = Codex Terra implementa (economia máxima). SOLO: corta o fan-out caro — Claude resolve sozinho, sem Workflow/Agent Team/paralelo/team-plan/brainstorming salvo pedido explícito. Toggle MANUAL: Rafael liga quando o /usage passa de ~70% da cota semanal e desliga no reset. Use SEMPRE que o Rafael disser: modo econômico, modo economico, liga/ativa/desliga o modo econômico, ligar modo economia, economizar cota, poupar cota do claude, cota tá acabando usa o codex, ativar codex pra implementar, delegar implementação pro codex, modo codex, modo super econômico, liga o super, super economico, usa o codex terra/sol pra implementar, liga/desliga o solo, modo solo, sem agent team, sem workflow, corta o paralelo, resolve sozinho pra economizar, modo economico on/off, tá ligado o modo econômico, status do modo econômico."
model: haiku
effort: low
---

# /modo-economico — Toggle do modo de economia de cota Claude

Liga ou desliga o **modo econômico**. Fluxo fixo, sem análise: interpretar qual(is) eixo(s) o Rafael quer, rodar o script e confirmar o estado.

## Dois eixos independentes e combináveis (decisão do Rafael, 16/Jul/26)

| Eixo | Flag | O que faz quando LIGADO |
|------|------|--------------------------|
| **CODEX** | `~/.claude/.modo-economico` | A **escrita de código** (dev-autonomo OU edição direta) vai pro **Codex** (`codex exec --sandbox workspace-write`, roda no ChatGPT do Rafael = **zero cota Claude**). Claude só **orquestra** (monta prompt, lê diff) + **revisa** (2 modelos independentes). Tem **2 NÍVEIS** (decisão do Rafael, 29/Jul/26), gravados no próprio flag (campo `nivel=`) — ver tabela abaixo. **Se o Codex esgotar a cota, o fallback é o Kimi** (`kimi-exec`, API Moonshot = também zero cota Claude), espelhando o mesmo nível — ver nota "Fallback Kimi" abaixo. |
| **SOLO** | `~/.claude/.modo-economico-solo` | Corta o **fan-out caro em token**: Claude **resolve solo** — NÃO abre Workflow / agentes paralelos / brainstorming / grill-me salvo **pedido EXPLÍCITO do Rafael naquela mensagem**. **Suspende temporariamente** a regra "margem BAIXA de paralelização" (`~/CLAUDE.md`) — override manual e reversível. ⚠️ **Painel multi-agente** (`team-plan`, `team-review`, N abordagens julgadas, verificação adversarial) **já exige OK dele SEMPRE**, com SOLO ligado ou não — regra permanente de 29/Jul/26, independente deste eixo. |

### Níveis do eixo CODEX (decisão do Rafael, 29/Jul/26)

| Nível | Quem implementa | Quando usar |
|-------|------------------|-------------|
| **normal** (default) | **Codex SOL** (`model="gpt-5.6-sol"`) — mais capaz, é o topo de linha da família "astros"; mesma cota-zero do plano ChatGPT (Codex Plus) | "liga o modo econômico" genérico — economiza cota Claude sem abrir mão de qualidade de implementação |
| **super** | **Codex TERRA** (`model="gpt-5.6-terra"`) — mais rápido/leve, o mesmo modelo que hoje serve de fallback quando o Sol esgota quota | "modo super econômico" / cota do Codex Plus (Sol) também apertada, ou tarefa simples o bastante pra não precisar do Sol |

Ambos rodam no `codex exec --sandbox workspace-write` de sempre (zero cota Claude); o que muda é só o parâmetro `-c model=`. O nível fica gravado dentro do flag `~/.claude/.modo-economico` (campo `nivel=normal|super`) — arquivo ausente = CODEX desligado; presente sem o campo = compat com flags antigos, trata como `normal`.

Combinam livremente: `solo` sozinho (Claude escreve, mas sem fan-out), `codex` sozinho em qualquer nível (Codex escreve, fan-out liberado), ou os dois juntos = economia máxima. Bare `on` liga **só o CODEX nível normal** (SOLO precisa ser explícito, pra não suspender o agent team sem querer); bare `super` liga **só o CODEX nível super**; bare `off` desliga **os dois eixos de uma vez** (qualquer nível do CODEX incluso).

## Mecânica

- **Flags:** presença dos arquivos acima (conteúdo = timestamp+motivo).
- **Sandbox do Codex (decisão do Rafael, 15/Jul/26):** `workspace-write` — o Codex edita **só os arquivos do projeto/worktree atual**, sem rede nem acesso a fora. NÃO usar `danger-full-access`. Se um passo exigir rede/instalar deps, o **Claude** roda essa parte — não elevar o sandbox do Codex.
- **Toggle manual:** não há fonte local confiável da cota **semanal** do plano (a statusline expõe só o contexto da janela). Então o Rafael liga quando vê no `/usage` que passou de ~70%, e desliga no reset.
- **Leitores dos flags:** o hook `~/.claude/hooks/modo-economico-nudge.sh` (v3 — lê **os dois** a cada prompt e, em prompt de código/estratégia, injeta **sempre** um header de 1 linha com o estado AO VIVO dos 2 eixos, on **e** off, + "ignore lembretes anteriores"; anexa o nudge detalhado do eixo ligado. O header nos dois sentidos existe pra matar o bug do estado "grudado": v2 só falava quando ligado, então uma sessão que viu "ligado" continuava achando ligado mesmo depois do off. Contrapõe o `suggest-parallel.sh`) e a skill `dev-autonomo` (fase Implement checa o flag CODEX). **O hook também detecta se o Codex está SEM COTA** (lê o snapshot local de `codex-cota --json`: crédito esgotado + sem janela ativa, ou bloqueio explícito) e, nesse caso, **troca a instrução** de "delegue ao `codex exec`" para "delegue ao `kimi-exec`" — o fallback é automático, sem o Rafael precisar pedir.
- **Script em `~/bin/`** (não `~/.claude/scripts/`) de propósito — `~/bin/` é sincronizado entre Mac Mini e MacBook via `sync-macs-git.sh`; `~/.claude/scripts/` não é.

## Passos

Interpretar a intenção do Rafael e rodar **um** comando:

```bash
# LIGAR só o CODEX nível normal ("liga o modo econômico" — SOLO fica de fora de propósito):
~/bin/modo-economico.sh on            # = codex on (nível normal, Sol implementa)

# LIGAR só o CODEX nível super ("modo super econômico" — Terra implementa):
~/bin/modo-economico.sh super         # = codex super

# DESLIGAR OS DOIS (cota resetou / "desliga o modo econômico"):
~/bin/modo-economico.sh off

# Só um eixo, escolhendo nível (ex: "liga o solo", "desliga o codex", "usa o codex sol/terra pra implementar"):
~/bin/modo-economico.sh solo on           # ou: solo off
~/bin/modo-economico.sh codex on          # nível normal (Sol)  — ou: codex normal
~/bin/modo-economico.sh codex super       # nível super (Terra)
~/bin/modo-economico.sh codex off

# STATUS (ele perguntou se está ligado — mostra o nível também):
~/bin/modo-economico.sh status
```

Mapeamento de intenção → comando:
- "economizar cota / liga o modo econômico / cota acabando" (genérico) → `on` (só CODEX nível **normal**/Sol; SOLO fica de fora de propósito — só liga com pedido explícito).
- "modo super econômico / liga o super / economia máxima no codex / usa o terra pra implementar" → `super` (só CODEX nível **super**/Terra).
- "usa o codex pra implementar / delega pro codex / modo codex" (sem especificar nível) → `codex on` (nível normal/Sol, default).
- "usa o sol / usa o terra" explicitamente → `codex on` (Sol) / `codex super` (Terra).
- "sem workflow / corta o paralelo / resolve sozinho / modo solo / sem agent team" → `solo on`. (Se ele disser só "sem agent team" achando que painel roda sozinho, esclarecer em 1 linha: painel já exige OK dele desde 29/Jul — o SOLO serve pra cortar Workflow/paralelo/brainstorming.)
- "liga tudo / economia máxima / os dois" → `super` **e** `solo on` (dois comandos) — economia máxima usa o nível SUPER, não o normal.
- "desliga o modo econômico" → `off` (os dois, qualquer nível); "desliga só o solo/codex" → `solo off` / `codex off`.

Depois, **confirmar em 1 linha** o novo estado (o script já imprime o status). Não fazer mais nada.

## Notas

- Ligar/desligar é **reversível e sem efeito em produção** — não precisa de gate.
- **Máquina nova / `settings.json` não sincronizado:** o registro do hook `modo-economico-nudge.sh` em `UserPromptSubmit` vive no `settings.json`, que é **deliberadamente não-sincronizado** entre máquinas (tem token/env específico). Numa máquina onde o modo econômico nunca foi configurado antes, conferir se o hook está registrado (`grep modo-economico-nudge ~/.claude/settings.json`); se não estiver, adicionar o bloco manualmente (mesmo padrão do `require-dev-autonomo.sh`, já presente).
- O eixo **CODEX não desativa** a revisão nem os hard-gates do dev-autonomo — só muda **quem escreve** o código. E o revisor externo do dev-autonomo **acompanha quem escreveu** (decisão do Rafael 29/Jul/26 — quem revisa nunca é o mesmo modelo que implementou): flag ausente (Claude implementa) → Codex Sol revisa; nível **normal** (Codex Sol implementa) → **o próprio Claude** revisa (1 agente dedicado, papel de revisor adversarial); nível **super** (Codex Terra implementa) → Codex Sol revisa, como sempre foi. Mecânica completa em `dev-autonomo/SKILL.md`.
- **SOLO × gate permanente de painel (29/Jul/26):** painel multi-agente (`team-plan`/`team-review`/N abordagens julgadas/verificação adversarial) **nunca** roda sem OK explícito do Rafael, independente do SOLO — o Claude resolve solo e oferece com estimativa 💸. O SOLO é o eixo que corta o que AINDA era automático: Workflow, agentes paralelos, brainstorming, grill-me. Ver "🧠 PAINEL MULTI-AGENTE = SUGERIR e esperar OK" em `~/.claude/CLAUDE.md`.
- O eixo **SOLO não baixa a qualidade da resposta** — só remove o fan-out multi-agente. O Claude ainda pensa fundo com uma cabeça; buscas pontuais (Grep/Glob/Read) e um sub-agente único e barato quando imprescindível seguem liberados. O que fica proibido é abrir Workflow/Agent Team/paralelo/team-plan/brainstorming **por conta própria**.
- **SOLO destrava só com pedido EXPLÍCITO do Rafael naquela mensagem** ("abre um painel", "usa workflow", "roda o agent team", "paraleliza"). Complexidade sozinha não destrava — é justamente o gatilho que o SOLO neutraliza.
- **SOLO × dev-autonomo:** o SOLO **não suspende** o dev-autonomo (harness obrigatório pra código, não fan-out discricionário) — mas sob SOLO o dev-autonomo roda **enxuto**: plano+review de uma cabeça, sem painel multi-agente/review paralelo (é esse fan-out interno que o SOLO corta). Com CODEX on, a fase Implement continua no Codex. O SOLO corta só o fan-out que o Claude abriria por conta própria.
- **As flags também são per-máquina:** além do `settings.json`, os arquivos `~/.claude/.modo-economico*` **não sincronizam** entre Mac Mini e MacBook. Ligar num Mac **não liga no outro** — é intencional (a cota é da conta, mas o toggle é local; cada máquina que estiver operando precisa ser ligada). Só o **script** (`~/bin/`) sincroniza.
- **Resolvido (29/Jul/26):** no nível **normal**, quem revisa **não é mais Codex Sol** (reviseria a si mesmo, já que também implementou) — é o **próprio Claude**, como um revisor externo dedicado (1 agente, `effort:'high'`, aplicando o DoD/lentes do Rafael). Isso preserva "quem escreve ≠ quem revisa" nos 3 cenários (flag ausente / normal / super) — ver linha acima e `dev-autonomo/SKILL.md`.
- **Fallback Kimi (quando o Codex esgota a cota) — 23/Jul/26:** o Codex (Sol ou Terra, o nível que estiver ativo) roda na assinatura ChatGPT do Rafael e **pode esgotar** (crédito/janela). Quando isso acontece, a escrita de código NÃO volta pro Claude (gastaria cota) nem é feita na mão — vai pro **Kimi (Moonshot)**, também zero cota Claude, **espelhando o mesmo nível** (nível normal/Sol esgotado → `kimi-k3`; nível super/Terra esgotado → `kimi-k2.7-code` default). Dois scripts em `~/bin/` (sincronizados entre Macs):
  - **`kimi-exec "<prompt>" --file <arqs> < /dev/null`** — delega a escrita, CONTIDO ao cwd (valida que os paths não escapam), e ao fim imprime `REPORT: custo ≈US$X · saldo Kimi US$Y` (o Rafael pediu tracking de crédito/gasto **por tarefa** — reportar essa linha a ele). Loga em `~/.claude/.token-saver/logs/kimi-usage.jsonl`.
  - **`kimi-cota --oneline`** — saldo a qualquer hora (não gasta token).
  - **Mapeamento de modelo = espelho do Codex:** default **`kimi-k2.7-code`** (US$0,95/US$4, especialista em código) = papel do **Terra**; **`--model kimi-k3`** (US$3/US$15, flagship 1M ctx) = papel do **Sol**, só pra tarefa pesada/arquitetural/contexto gigante.
  - **Chave:** `MOONSHOT_API_KEY` em `~/.claude/.token-saver/.env` (comprada por crédito pré-pago em platform.moonshot.ai). A mesma chave alimenta o fallback do Gemini na cascata `_shared/llm.ts` do CRM (tier `kimi-k2.6`).
  - **Automático:** o hook `modo-economico-nudge.sh` detecta o esgotamento (via `codex-cota --json`) e já injeta a instrução do Kimi — nenhuma sessão precisa saber disso de cabeça.
