#!/bin/bash
# modo-economico-nudge.sh — UserPromptSubmit (v3, 2026-07-17)
#
# Lê os DOIS eixos do modo econômico (flags independentes) e, em prompts com cara de
# CÓDIGO ou de FAN-OUT/estratégia, injeta:
#
#   1. Um HEADER de 1 linha com o estado AO VIVO dos 2 eixos (on E off) — fonte = flags no
#      disco — pedindo pra IGNORAR qualquer lembrete anterior de modo econômico na sessão.
#   2. O nudge DETALHADO de cada eixo que estiver LIGADO e cujo gatilho casou.
#
# PORQUÊ do header (v3, bug 17/Jul): o sinal antigo era UNIDIRECIONAL — só falava quando
# LIGADO. Ao desligar ficava em silêncio, e o texto "LIGADO" já injetado PERSISTIA no
# transcript da sessão → outra sessão continuava "entendendo como ligado" mesmo depois do
# off. O header mata isso: OFF vira um sinal EXPLÍCITO ("estado ao vivo é off, ignore o
# anterior"), não silêncio. Decisão do Rafael (17/Jul, AskUserQuestion): "sempre mostrar
# estado (1 linha)" — 1 linha a mais nos prompts de código/estratégia é aceitável em troca
# de zero ambiguidade e leitura sempre correta.
#
# Em saudação / pergunta pontual (nenhum gatilho casa) → SILÊNCIO: ali não há decisão de
# código nem de fan-out, então uma crença stale não muda comportamento. Bounded a prompts
# substantivos.
#
# Toggle manual pelo Rafael (skill /modo-economico). Só LEMBRA, não bloqueia. O CODE_TRIGGER
# espelha require-dev-autonomo.sh; o FANOUT_TRIGGER espelha suggest-parallel.sh.
#
# SEGURANÇA (decisão do Rafael, 15/Jul/26): o Codex roda com `--sandbox workspace-write` —
# edita SÓ os arquivos do projeto/worktree atual, sem rede nem acesso a fora.

CODEX_FLAG="$HOME/.claude/.modo-economico"
SOLO_FLAG="$HOME/.claude/.modo-economico-solo"

command -v jq &>/dev/null || exit 0

INPUT=$(cat)
PROMPT=$(jq -r '.prompt // .user_prompt // empty' <<<"$INPUT" 2>/dev/null)
[[ -z "$PROMPT" ]] && exit 0

CHARS=$(printf '%s' "$PROMPT" | wc -m | tr -d ' ')
[[ "$CHARS" -lt 15 ]] && exit 0
case "$PROMPT" in
  /*) exit 0 ;;
esac

# Espelha require-dev-autonomo.sh — prompt com cara de escrita de código.
CODE_TRIGGER='implement|codar|codific|escrever código|escrever codigo|no código|no codigo|refator|refactor|\bbug\b|bugfix|corrig.*(bug|erro|falha)|resolver.*(bug|erro)|debug|função|funcao|componente|endpoint|\brota\b|script|classe|método|metodo|edge function|\bworker\b|migration|migração|migracao|\bschema\b|\bquery\b|\bapi\b|react|\btsx\b|\bjsx\b|mexer no código|mexer no codigo|alterar.*(lógica|logica|código|codigo)|ajustar.*(código|codigo)|editar.*arquivo|\.(js|ts|tsx|jsx|py|go|rs|sql|vue|svelte|php|rb|css|html)\b|adicionar.*(campo|coluna|tabela|botão|botao|tela|feature|funcionalidade)|criar.*(script|função|funcao|componente|endpoint|api|worker|edge function|classe|módulo|modulo|serviço|servico|feature|funcionalidade|tela|tabela)|nova feature|feature nova|reescrever.*(código|codigo|função|funcao)'

# Espelha suggest-parallel.sh (TRIGGER | WORKFLOW_TRIGGER | STRATEGY_TRIGGER) — prompt com
# cara de fan-out / multi-fase / estratégia / plano / brainstorm.
FANOUT_TRIGGER='cri[ae]r|criar|faz|faça|gere|gerar|constru|monte|montar|implement|deploy|publica|publicar|atualiz|audit|revis|analis|diagnóst|diagnost|relatóri|relatori|compar|migr|refator|investig|verific|checar|pesquis|todos|todas|várias|varias|vários|varios|cada |em massa|múltipl|multipl|as 3 contas|os repos|as lps| e também|, e |setup|onboard|campanha|dashboard|360|consolid|varredura|levantamento|pipeline|planej|arquitet|como (devo|eu|a gente|abordar|estrutur|resolv|começ|comec)|melhor (abordagem|forma|jeito|caminho|maneira|estratégi|estrategi|arquitet)|qual (a melhor|abordagem|estratégi|estrategi|caminho|approach)|trade-?off|prós e contras|pros e contras|vale a pena|faz sentido|devo (fazer|usar|ir|seguir|migrar|mudar|refazer)|decid[ir]|decisão|decisao|estratégi|estrategi|brainstorm|debater|ideias? (pra|para|de)|repensar|do zero|reestrutur|nova feature|feature nova|from scratch|projeto novo|novo (sistema|produto|fluxo|módulo|modulo|projeto)'

# here-string (não `echo "$PROMPT" |`) — evita o echo builtin comer prompt que começa
# com -e/-n/-E e interpretar barras. grep sem match só seta MATCH=0 (nunca derruba o hook).
CODE_MATCH=0;   grep -qiE "$CODE_TRIGGER"   <<<"$PROMPT" && CODE_MATCH=1
FANOUT_MATCH=0; grep -qiE "$FANOUT_TRIGGER" <<<"$PROMPT" && FANOUT_MATCH=1

# Nenhum gatilho substantivo → silêncio (não há decisão que o modo afete).
[[ "$CODE_MATCH" -eq 0 && "$FANOUT_MATCH" -eq 0 ]] && exit 0

# Estado AO VIVO (fonte = flags no disco), sempre reportado no header.
[[ -f "$CODEX_FLAG" ]] && CODEX_ST="🟢on" || CODEX_ST="⚪off"
[[ -f "$SOLO_FLAG"  ]] && SOLO_ST="🟢on"  || SOLO_ST="⚪off"

HEADER="📟 MODO ECONÔMICO — estado AO VIVO (fonte = flags no disco): CODEX ${CODEX_ST} · SOLO ${SOLO_ST}. Este é o estado ATUAL — IGNORE qualquer lembrete anterior de modo econômico nesta sessão que diga o contrário."

NUDGE="$HEADER"

# --- Eixo CODEX (só detalha se LIGADO e o prompt é de código) ---
if [[ -f "$CODEX_FLAG" && "$CODE_MATCH" -eq 1 ]]; then
  # NÍVEL do CODEX (decisão do Rafael, 29/Jul/26) — gravado dentro do próprio flag
  # (campo `nivel=`), lido pelo mesmo helper que o modo-economico.sh usa:
  #   normal (default, flag sem o campo = compat) → Codex SOL implementa.
  #   super                                        → Codex TERRA implementa (economia máxima).
  CODEX_NIVEL=$(grep -m1 '^nivel=' "$CODEX_FLAG" 2>/dev/null | cut -d= -f2)
  CODEX_NIVEL="${CODEX_NIVEL:-normal}"
  if [[ "$CODEX_NIVEL" == "super" ]]; then
    CODEX_MODEL="gpt-5.6-terra"; CODEX_LABEL="Codex Terra"; CODEX_NIVEL_LABEL="SUPER"
    KIMI_FALLBACK_ARG=""              # default kimi-k2.7-code = papel do Terra
    KIMI_FALLBACK_LABEL="kimi-k2.7-code (default, espelha Terra)"
  else
    CODEX_MODEL="gpt-5.6-sol"; CODEX_LABEL="Codex Sol"; CODEX_NIVEL_LABEL="normal"
    KIMI_FALLBACK_ARG=" --model kimi-k3"  # espelha Sol
    KIMI_FALLBACK_LABEL="kimi-k3 (--model kimi-k3, espelha Sol)"
  fi

  # Detecta se o Codex está SEM COTA (crédito esgotado + sem janela ativa, OU
  # bloqueio de rate-limit explícito). Lê só o snapshot local do codex-cota —
  # sem rede, sem gastar cota. Se esgotado, a instrução vira "delegue ao Kimi"
  # (fallback do Codex, também grátis de cota Claude); senão, mantém o Codex e
  # só acrescenta a rota de fallback pro caso de esgotar no meio da sessão.
  CODEX_ESGOTADO=0
  CJSON=$(~/bin/codex-cota --json 2>/dev/null)
  if [[ -n "$CJSON" ]]; then
    echo "$CJSON" | jq -e '
      (.rate_limits.rate_limit_reached_type != null)
      or (.rate_limits.credits.has_credits == false
          and ((.rate_limits.credits.balance|tostring) == "0")
          and (.rate_limits.primary == null))
    ' >/dev/null 2>&1 && CODEX_ESGOTADO=1
  fi

  if [[ "$CODEX_ESGOTADO" -eq 1 ]]; then
    ESG_BLOCK="$(cat <<'EOF'
💸 CODEX LIGADO (nível __NIVEL_LABEL__) — mas SEM COTA agora (codex-cota: crédito/janela esgotados).
NÃO escreva o código na mão e NÃO insista no `codex exec` (vai falhar). Delegue ao
KIMI, o fallback do Codex (roda na API Moonshot do Rafael = grátis de cota Claude):
 1. Monte o prompt de implementação claro (o que fazer + arquivos + padrões ZX LAB).
 2. Rode CONTIDO ao projeto (o script valida que os paths não escapam do cwd):
      kimi-exec "<prompt de implementação>" --file <arq1> --file <arq2>__KIMI_ARG__  < /dev/null
    Mapeia o MESMO nível ativo (__CODEX_LABEL__ estava implementando): __KIMI_LABEL__.
    Sempre com `< /dev/null` (não travar).
 3. LEIA o diff (git diff) e REVISE você mesmo aplicando o DoD/lentes do Rafael.
    Corrija o que faltar; só então commite/deploy.
 4. REPORTE ao Rafael a linha "REPORT: custo ≈US$X · saldo Kimi US$Y" que o kimi-exec
    imprime — ele pediu tracking de crédito/gasto por tarefa. Saldo: kimi-cota --oneline.
 • Se for via /dev-autonomo: a fase Implement usa o kimi-exec; Review continua Claude.
 • EXCEÇÕES (faça direto, sem Kimi): fix trivial de 1 linha/typo; config/memória/docs.
EOF
)"
    ESG_BLOCK="${ESG_BLOCK//__NIVEL_LABEL__/$CODEX_NIVEL_LABEL}"
    ESG_BLOCK="${ESG_BLOCK//__CODEX_LABEL__/$CODEX_LABEL}"
    ESG_BLOCK="${ESG_BLOCK//__KIMI_ARG__/$KIMI_FALLBACK_ARG}"
    ESG_BLOCK="${ESG_BLOCK//__KIMI_LABEL__/$KIMI_FALLBACK_LABEL}"
    NUDGE="${NUDGE}

${ESG_BLOCK}"
  else
    CODEX_BLOCK="$(cat <<'EOF'
💸 CODEX LIGADO (nível __NIVEL_LABEL__) — DELEGUE A ESCRITA DE CÓDIGO AO __CODEX_LABEL__ (poupa cota Claude):
Este pedido tem cara de implementação de código. NÃO escreva o código na mão.
Delegue a ESCRITA ao __CODEX_LABEL__ e reserve o Claude pra orquestrar + revisar:
 1. Monte um prompt de implementação claro (o que fazer + arquivos + padrões/constraints ZX LAB).
 2. Rode via Bash, dentro do projeto/worktree, com o Codex CONTIDO ao workspace (sandbox seguro):
      codex exec --sandbox workspace-write -c model="__CODEX_MODEL__" "<prompt de implementação>"
    (edita só os arquivos do projeto, sem rede/fora — decisão de segurança do Rafael 15/Jul/26).
    Se o passo exigir rede/instalar deps, o CLAUDE roda essa parte — não eleve o sandbox do Codex.
 3. LEIA o diff que o Codex gerou (git diff) e REVISE você mesmo (2 modelos independentes) —
    aplicando o DoD/lentes do Rafael. Corrija o que faltar; só então commite/deploy.
 • Se for via /dev-autonomo: a fase Implement usa o Codex (workspace-write); Review continua Claude.
 • FALLBACK se o Codex esgotar no meio (codex exec falhar por cota/crédito): NÃO desista nem
   escreva na mão — delegue ao `kimi-exec "<prompt>" --file <arqs>__KIMI_ARG__ < /dev/null`
   (__KIMI_LABEL__) e reporte a linha REPORT (custo+saldo). Saldo: kimi-cota --oneline.
 • EXCEÇÕES (faça direto, sem Codex): fix trivial de 1 linha/typo; config/memória/docs.
EOF
)"
    CODEX_BLOCK="${CODEX_BLOCK//__NIVEL_LABEL__/$CODEX_NIVEL_LABEL}"
    CODEX_BLOCK="${CODEX_BLOCK//__CODEX_LABEL__/$CODEX_LABEL}"
    CODEX_BLOCK="${CODEX_BLOCK//__CODEX_MODEL__/$CODEX_MODEL}"
    CODEX_BLOCK="${CODEX_BLOCK//__KIMI_ARG__/$KIMI_FALLBACK_ARG}"
    CODEX_BLOCK="${CODEX_BLOCK//__KIMI_LABEL__/$KIMI_FALLBACK_LABEL}"
    NUDGE="${NUDGE}

${CODEX_BLOCK}"
  fi
fi

# --- Eixo SOLO (detalha se LIGADO em qualquer prompt substantivo — fan-out OU código:
#     bugfix puro casa CODE mas não FANOUT, e SOLO deve suprimir dev-autonomo/subagentes ali também) ---
if [[ -f "$SOLO_FLAG" && ( "$FANOUT_MATCH" -eq 1 || "$CODE_MATCH" -eq 1 ) ]]; then
  NUDGE="${NUDGE}

$(cat <<'EOF'
🧍 SOLO LIGADO — RESOLVA SOLO, SEM NENHUM FAN-OUT:
Painel multi-agente (team-plan/team-review/N abordagens julgadas/verificação adversarial) JÁ exige
OK explícito do Rafael SEMPRE, com ou sem SOLO — regra permanente desde 29/Jul/26, não é o SOLO.
O que o SOLO ACRESCENTA é suspender a regra "margem BAIXA de paralelização" (`~/CLAUDE.md`):
 • NÃO abra Workflow, agentes paralelos, brainstorming nem grill-me por conta própria — mesmo que o
   pedido tenha cara de multi-fonte/estratégia e mesmo que o lembrete de paralelização
   (suggest-parallel) apareça neste mesmo prompt. O SOLO MANDA.
 • Resolva com UMA cabeça (você), da forma mais direta e correta que conseguir. Você tem contexto
   forte do sistema — uma resposta sua bem pensada costuma bater 3 agentes que partem do zero.
 • ÚNICA exceção: se o Rafael PEDIR EXPLICITAMENTE nesta mensagem ("abre um painel", "usa workflow",
   "roda o agent team", "paraleliza isso") → aí sim use. Pedido explícito destrava; complexidade não.
 • dev-autonomo NÃO é suspenso pelo SOLO (é harness OBRIGATÓRIO pra código, não fan-out discricionário):
   a disciplina plano→review→implementa continua. MAS rode-o ENXUTO — plano e review de UMA cabeça
   (você), sem painel multi-agente nem review paralelo; é esse fan-out INTERNO que o SOLO corta pra
   poupar cota. Com CODEX on, a fase Implement continua indo pro Codex (grátis). O SOLO corta o que EU
   abriria por julgamento próprio (Workflow/Team/painel/brainstorm), não o harness mandatório.
 • Buscas pontuais (Grep/Glob/Read) e um sub-agente único e barato quando IMPRESCINDÍVEL seguem ok.
EOF
)"
fi

jq -n --arg ctx "$NUDGE" '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":$ctx}}'
exit 0
