#!/bin/bash

set -euo pipefail

# Sincroniza as skills compartilháveis do Claude Code com o Codex usando
# exclusivamente links simbólicos.

DRY_RUN=0
QUIET=0

for arg in "$@"; do
  case "$arg" in
    --dry-run)
      DRY_RUN=1
      ;;
    --quiet)
      QUIET=1
      ;;
    *)
      printf 'Uso: %s [--dry-run] [--quiet]\n' "$0" >&2
      exit 2
      ;;
  esac
done

CLAUDE_SKILLS="$HOME/.claude/skills"
CODEX_SKILLS="$HOME/.codex/skills"
CLAUDE_RULES="$HOME/.claude/rules"
CODEX_RULES="$HOME/.codex/rules-claude"
AGENTS_FILE="$HOME/.codex/AGENTS.md"
ALLOWLIST_FILE="$HOME/.codex/sync-codex-allowlist.txt"
DENYLIST_FILE="$HOME/.codex/sync-codex-denylist.txt"
STATE_DIR="$HOME/.claude/.token-saver"
STATE_FILE="$STATE_DIR/sync-codex-state.json"
LOG_DIR="$STATE_DIR/logs"
LOG_FILE="$LOG_DIR/sync-codex.log"

INCOMPATIVEL_RE='Workflow|subagent|Agent tool|Agent\(|spawn_task|TaskCreate|agentType|superpowers:|team-plan|team-review'
PARCIAL_RE='mcp__'

ALLOWLIST=()
DENYLIST=()
portavel=0
parcial=0
incompativel=0
adaptadas=0
allowlist_forcadas=0
orfaos_removidos=0
status="ok"

timestamp() {
  date -u '+%Y-%m-%dT%H:%M:%SZ'
}

reportar() {
  if [ "$QUIET" -eq 0 ]; then
    printf '%s\n' "$1"
  fi
}

logar() {
  if [ "$DRY_RUN" -eq 0 ]; then
    printf '%s %s\n' "$(timestamp)" "$1" >> "$LOG_FILE"
  fi
}

# Lê uma lista de nomes, ignorando comentários, linhas vazias e espaços externos.
ler_lista() {
  arquivo="$1"
  lista="$2"

  [ -f "$arquivo" ] || return 0

  while IFS= read -r linha || [ -n "$linha" ]; do
    linha="${linha#"${linha%%[![:space:]]*}"}"
    linha="${linha%"${linha##*[![:space:]]}"}"
    [ -n "$linha" ] || continue
    case "$linha" in
      \#*)
        continue
        ;;
    esac
    case "$lista" in
      ALLOWLIST)
        ALLOWLIST+=("$linha")
        ;;
      DENYLIST)
        DENYLIST+=("$linha")
        ;;
    esac
  done < "$arquivo"
}

nome_na_lista() {
  procurado="$1"
  shift

  for listado in "$@"; do
    if [ "$listado" = "$procurado" ]; then
      return 0
    fi
  done
  return 1
}

avisar_itens_inexistentes() {
  tipo="$1"
  shift

  for nome_lista in "$@"; do
    if [ ! -f "$CLAUDE_SKILLS/$nome_lista/SKILL.md" ]; then
      printf 'AVISO: %s na %s não existe\n' "$nome_lista" "$tipo" >&2
    fi
  done
}

# Percorre também links ocultos, sem jamais operar em diretórios reais.
listar_links_ativos() {
  ativos=0
  for item in \
    "$CODEX_SKILLS"/* \
    "$CODEX_SKILLS"/.[!.]* \
    "$CODEX_SKILLS"/..?*
  do
    if [ -L "$item" ] && [ -e "$item" ]; then
      ativos=$((ativos + 1))
    fi
  done
  printf '%s\n' "$ativos"
}

gravar_heartbeat() {
  heartbeat_tmp="${STATE_FILE}.tmp.$$"

  if ! {
    printf '{\n'
    printf '  "last_run": "%s",\n' "$last_run"
    printf '  "status": "%s",\n' "$status"
    printf '  "portavel": %d,\n' "$portavel"
    printf '  "parcial": %d,\n' "$parcial"
    printf '  "incompativel": %d,\n' "$incompativel"
    printf '  "adaptadas": %d,\n' "$adaptadas"
    printf '  "allowlist_forcadas": %d,\n' "$allowlist_forcadas"
    printf '  "symlinks_ativos": %d,\n' "$symlinks_ativos"
    printf '  "orfaos_removidos": %d,\n' "$orfaos_removidos"
    printf '  "agents_md_bytes": %d\n' "$agents_md_bytes"
    printf '}\n'
  } > "$heartbeat_tmp"; then
    rm -f -- "$heartbeat_tmp"
    return 1
  fi

  if ! mv -f -- "$heartbeat_tmp" "$STATE_FILE"; then
    rm -f -- "$heartbeat_tmp"
    return 1
  fi
}

# Garante heartbeat e resumo mesmo quando uma operação intermediária falha.
ao_sair() {
  codigo_saida=$?
  trap - EXIT
  set +e

  if [ "$codigo_saida" -ne 0 ]; then
    status="falha"
  fi

  if [ -f "$AGENTS_FILE" ]; then
    agents_md_bytes=$(wc -c < "$AGENTS_FILE")
    agents_md_bytes=$((agents_md_bytes + 0))
  else
    agents_md_bytes=0
  fi

  if [ "$agents_md_bytes" -lt 500 ]; then
    status="falha"
    printf 'ALERTA: %s tem menos de 500 bytes; o Codex está sem contexto ZX LAB.\n' "$AGENTS_FILE" >&2
  fi

  symlinks_ativos=$(listar_links_ativos)
  last_run=$(timestamp)

  if [ "$DRY_RUN" -eq 0 ]; then
    if mkdir -p "$STATE_DIR" "$LOG_DIR"; then
      if ! gravar_heartbeat; then
        printf 'ERRO: não foi possível gravar %s.\n' "$STATE_FILE" >&2
        status="falha"
        codigo_saida=1
      fi

      if ! printf '%s fim status=%s portavel=%d parcial=%d incompativel=%d symlinks_ativos=%d orfaos_removidos=%d agents_md_bytes=%d\n' \
        "$last_run" "$status" "$portavel" "$parcial" "$incompativel" \
        "$symlinks_ativos" "$orfaos_removidos" "$agents_md_bytes" >> "$LOG_FILE"; then
        printf 'ERRO: não foi possível gravar %s.\n' "$LOG_FILE" >&2
        status="falha"
        codigo_saida=1
      fi
    else
      printf 'ERRO: não foi possível criar os diretórios de estado e log.\n' >&2
      status="falha"
      codigo_saida=1
    fi
  fi

  printf 'Portáveis: %d\n' "$portavel"
  printf 'Parciais: %d\n' "$parcial"
  printf 'Incompatíveis: %d\n' "$incompativel"
  printf 'Órfãos removidos: %d\n' "$orfaos_removidos"
  printf 'Adaptadas (dir real): %d\n' "$adaptadas"
  printf 'Forçadas pela allowlist: %d\n' "$allowlist_forcadas"

  if [ "$status" = "falha" ] && [ "$codigo_saida" -eq 0 ]; then
    codigo_saida=1
  fi

  exit "$codigo_saida"
}

trap ao_sair EXIT

ler_lista "$ALLOWLIST_FILE" ALLOWLIST
ler_lista "$DENYLIST_FILE" DENYLIST
avisar_itens_inexistentes "allowlist" ${ALLOWLIST[@]+"${ALLOWLIST[@]}"}
avisar_itens_inexistentes "denylist" ${DENYLIST[@]+"${DENYLIST[@]}"}

if [ "$DRY_RUN" -eq 0 ]; then
  mkdir -p "$CODEX_SKILLS" "$STATE_DIR" "$LOG_DIR"
  logar "início"
fi

# Apenas o glob não oculto é usado: diretórios iniciados por ponto são ignorados.
for skill_md in "$CLAUDE_SKILLS"/*/SKILL.md; do
  [ -f "$skill_md" ] || continue

  skill_dir=${skill_md%/SKILL.md}
  nome=${skill_dir##*/}
  destino="$CODEX_SKILLS/$nome"
  balde=""

  if nome_na_lista "$nome" ${DENYLIST[@]+"${DENYLIST[@]}"}; then
    balde="INCOMPATIVEL"
    incompativel=$((incompativel + 1))
  elif grep -Eq "$INCOMPATIVEL_RE" "$skill_md"; then
    if nome_na_lista "$nome" ${ALLOWLIST[@]+"${ALLOWLIST[@]}"}; then
      balde="PORTAVEL"
      portavel=$((portavel + 1))
      allowlist_forcadas=$((allowlist_forcadas + 1))
    else
      balde="INCOMPATIVEL"
      incompativel=$((incompativel + 1))
    fi
  elif grep -Eq "$PARCIAL_RE" "$skill_md"; then
    balde="PARCIAL"
    parcial=$((parcial + 1))
  else
    balde="PORTAVEL"
    portavel=$((portavel + 1))
  fi

  if [ -d "$destino" ] && [ ! -L "$destino" ]; then
    adaptadas=$((adaptadas + 1))
    reportar "[ADAPTADA] preservado: $destino"
    logar "preservado caminho real balde=$balde nome=$nome destino=$destino"
    continue
  fi

  if [ "$balde" = "INCOMPATIVEL" ]; then
    if [ -L "$destino" ]; then
      reportar "[$balde] remover symlink: $destino"
      if [ "$DRY_RUN" -eq 0 ]; then
        rm -f -- "$destino"
        logar "removido incompatível nome=$nome destino=$destino"
      fi
    fi
    continue
  fi

  if [ -L "$destino" ]; then
    if [ "$(readlink "$destino")" != "$skill_dir" ]; then
      reportar "[$balde] atualizar symlink: $destino -> $skill_dir"
      if [ "$DRY_RUN" -eq 0 ]; then
        ln -sfn "$skill_dir" "$destino"
        logar "atualizado balde=$balde nome=$nome destino=$destino"
      fi
    fi
  elif [ -e "$destino" ]; then
    status="falha"
    printf 'ALERTA: preservado caminho real em %s; symlink não criado.\n' "$destino" >&2
    logar "preservado caminho real balde=$balde nome=$nome destino=$destino"
  else
    reportar "[$balde] criar symlink: $destino -> $skill_dir"
    if [ "$DRY_RUN" -eq 0 ]; then
      ln -sfn "$skill_dir" "$destino"
      logar "criado balde=$balde nome=$nome destino=$destino"
    fi
  fi
done

# Remove somente links simbólicos cujo alvo não existe.
for item in \
  "$CODEX_SKILLS"/* \
  "$CODEX_SKILLS"/.[!.]* \
  "$CODEX_SKILLS"/..?*
do
  if [ -L "$item" ] && [ ! -e "$item" ]; then
    orfaos_removidos=$((orfaos_removidos + 1))
    reportar "[ÓRFÃO] remover symlink: $item"
    if [ "$DRY_RUN" -eq 0 ]; then
      rm -f -- "$item"
      logar "removido órfão destino=$item"
    fi
  fi
done

# Mantém as regras do Claude disponíveis no Codex por symlink.
if [ -L "$CODEX_RULES" ]; then
  if [ "$(readlink "$CODEX_RULES")" != "$CLAUDE_RULES" ]; then
    reportar "[REGRAS] atualizar symlink: $CODEX_RULES -> $CLAUDE_RULES"
    if [ "$DRY_RUN" -eq 0 ]; then
      ln -sfn "$CLAUDE_RULES" "$CODEX_RULES"
      logar "atualizado rules-claude destino=$CODEX_RULES"
    fi
  fi
elif [ -e "$CODEX_RULES" ]; then
  status="falha"
  printf 'ALERTA: preservado caminho real em %s; symlink de regras não criado.\n' "$CODEX_RULES" >&2
  logar "preservado caminho real rules-claude destino=$CODEX_RULES"
else
  reportar "[REGRAS] criar symlink: $CODEX_RULES -> $CLAUDE_RULES"
  if [ "$DRY_RUN" -eq 0 ]; then
    ln -sfn "$CLAUDE_RULES" "$CODEX_RULES"
    logar "criado rules-claude destino=$CODEX_RULES"
  fi
fi
