#!/bin/bash
# modo-economico.sh — liga/desliga o "MODO ECONÔMICO" de cota Claude.
#
# DOIS eixos independentes e combináveis (decisão do Rafael, 16/Jul/26 via AskUserQuestion):
#
#   • CODEX  (flag ~/.claude/.modo-economico) — delega a ESCRITA de código ao Codex
#     (codex exec --sandbox workspace-write, roda no ChatGPT do Rafael = ZERO cota Claude).
#     O Claude só orquestra (monta o prompt, lê o diff) e REVISA (2 modelos independentes).
#     Tem NÍVEL, gravado dentro do próprio flag (campo `nivel=`), decisão do Rafael 29/Jul/26:
#       - normal (default) → escreve o Codex SOL (mais capaz, mesma cota-zero do plano ChatGPT).
#       - super            → escreve o Codex TERRA (mais rápido/econômico — economia máxima).
#
#   • SOLO   (flag ~/.claude/.modo-economico-solo) — corta o FAN-OUT caro em token: com ele
#     ligado o Claude resolve SOLO, NÃO abre Workflow / Agent Team / agentes paralelos /
#     team-plan / brainstorming salvo pedido EXPLÍCITO do Rafael naquela mensagem. Suspende
#     temporariamente as regras "AGENT TEAM é default em alta complexidade" (~/.claude/CLAUDE.md)
#     e "margem BAIXA de paralelização" (~/CLAUDE.md) — override manual e reversível.
#
# Combinam livremente: `solo` sozinho (Claude escreve, mas sem fan-out), `codex` sozinho
# (Codex escreve, fan-out liberado), ou os dois juntos = economia máxima. Bare `on` liga
# SÓ o CODEX (SOLO precisa ser explícito, pra não suspender o agent team sem querer);
# bare `off` desliga os dois.
#
# Toggle MANUAL: não há fonte local confiável da cota SEMANAL do plano (a statusline expõe
# só o contexto da janela). O Rafael liga quando o /usage passa de ~70% e desliga no reset.
#
# Leitores dos flags: hook ~/.claude/hooks/modo-economico-nudge.sh (lê AMBOS) e a skill
# dev-autonomo (fase Implement checa o flag CODEX). Flag = presença do arquivo.
#
# Script vive em ~/bin/ de propósito — sincronizado entre Mac Mini e MacBook via
# sync-macs-git.sh (~/.claude/scripts/ não é).

set -euo pipefail
CODEX_FLAG="$HOME/.claude/.modo-economico"
SOLO_FLAG="$HOME/.claude/.modo-economico-solo"

_on() {  # $1=flag path  $2=motivo  $3=nivel (opcional, só o CODEX usa)
  {
    printf 'ligado_em=%s\n' "$(date '+%Y-%m-%d %H:%M:%S')"
    printf 'motivo=%s\n' "$2"
    [[ -n "${3:-}" ]] && printf 'nivel=%s\n' "$3"
  } > "$1"
}
_off() { [[ -f "$1" ]] && rm -f "$1" || true; }
_is_on() { [[ -f "$1" ]] && echo "🟢 LIGADO" || echo "⚪ DESLIGADO"; }

# Nível do CODEX (normal=Sol implementa · super=Terra implementa). Default normal
# quando o flag existe sem o campo (compat com flags criados antes desta versão).
_codex_nivel() {
  [[ -f "$CODEX_FLAG" ]] || { echo "-"; return; }
  local n
  n=$(grep -m1 '^nivel=' "$CODEX_FLAG" 2>/dev/null | cut -d= -f2)
  echo "${n:-normal}"
}

print_status() {
  echo "MODO ECONÔMICO — estado dos 2 eixos:"
  if [[ -f "$CODEX_FLAG" ]]; then
    local niv; niv=$(_codex_nivel)
    if [[ "$niv" == "super" ]]; then
      echo "   • CODEX (Codex escreve o código):        🟢 LIGADO — nível SUPER (Codex Terra implementa)"
    else
      echo "   • CODEX (Codex escreve o código):        🟢 LIGADO — nível normal (Codex Sol implementa)"
    fi
  else
    echo "   • CODEX (Codex escreve o código):        ⚪ DESLIGADO"
  fi
  echo "   • SOLO  (sem Workflow/Team/paralelo):    $(_is_on "$SOLO_FLAG")"
}

AXIS="${1:-status}"
ACTION="${2:-}"

case "$AXIS" in
  # ---- eixo CODEX (2 níveis: normal=Sol implementa · super=Terra implementa) ----
  codex)
    case "${ACTION:-status}" in
      on|ligar|liga|normal)
                       _on "$CODEX_FLAG" "${3:-cota semanal Claude alta}" "normal"
                       echo "🟢 CODEX LIGADO — nível normal: escrita de código vai pro Codex SOL; Claude orquestra + revisa." ;;
      super|super-on|superligar)
                       _on "$CODEX_FLAG" "${3:-cota semanal Claude alta, economia máxima}" "super"
                       echo "🟢 CODEX LIGADO — nível SUPER: escrita de código vai pro Codex TERRA (mais econômico); Claude orquestra + revisa." ;;
      off|desligar|desliga) _off "$CODEX_FLAG"; echo "⚪ CODEX DESLIGADO — Claude volta a escrever o código." ;;
      *)               if [[ -f "$CODEX_FLAG" ]]; then
                          echo "CODEX: 🟢 LIGADO (nível $(_codex_nivel))"
                        else
                          echo "CODEX: ⚪ DESLIGADO"
                        fi ;;
    esac ;;

  # ---- eixo SOLO ----
  solo)
    case "${ACTION:-status}" in
      on|ligar|liga)   _on "$SOLO_FLAG" "${3:-cota semanal Claude alta}"
                       echo "🟢 SOLO LIGADO — Claude resolve solo; sem Workflow/Agent Team/paralelo salvo pedido explícito." ;;
      off|desligar|desliga) _off "$SOLO_FLAG"; echo "⚪ SOLO DESLIGADO — fan-out (Workflow/Team/paralelo) liberado de novo." ;;
      *)               echo "SOLO: $(_is_on "$SOLO_FLAG")" ;;
    esac ;;

  # ---- bare on = só CODEX nível normal (Sol) — SOLO só explícito, pra não suspender o agent team sem querer ----
  on|ligar|liga|ligado)
    _on "$CODEX_FLAG" "${2:-cota semanal Claude alta}" "normal"
    echo "🟢 MODO ECONÔMICO LIGADO (só CODEX, nível normal — escrita de código vai pro Codex SOL; Claude orquestra + revisa)."
    echo "   → Nível SUPER (Codex TERRA, mais econômico ainda) → 'modo-economico.sh codex super' ou 'modo-economico.sh super'."
    echo "   → SOLO (cortar Workflow/Agent Team/paralelo) NÃO foi ligado. Pra ligar: 'modo-economico.sh solo on'."
    echo "   → desligar: 'modo-economico.sh off' (desliga os 2 eixos)."
    ;;
  # ---- bare super = só CODEX nível super (Terra) — economia máxima do eixo CODEX ----
  super|super-on|superligar)
    _on "$CODEX_FLAG" "${2:-cota semanal Claude alta, economia máxima}" "super"
    echo "🟢 MODO ECONÔMICO SUPER LIGADO (CODEX nível SUPER — escrita de código vai pro Codex TERRA; Claude orquestra + revisa)."
    echo "   → Voltar pro normal (Sol): 'modo-economico.sh codex on'. SOLO NÃO foi ligado: 'modo-economico.sh solo on'."
    echo "   → desligar: 'modo-economico.sh off' (desliga os 2 eixos)."
    ;;
  off|desligar|desliga|desligado)
    _off "$CODEX_FLAG"; _off "$SOLO_FLAG"
    echo "⚪ MODO ECONÔMICO DESLIGADO (os 2 eixos) — Claude escreve o código e fan-out liberado."
    ;;

  status|*)
    print_status ;;
esac
