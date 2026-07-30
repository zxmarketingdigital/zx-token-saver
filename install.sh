#!/usr/bin/env bash

set -euo pipefail

FORCE=0
DRY_RUN=0

if [[ -t 1 ]]; then
  GREEN=$'\033[0;32m'
  YELLOW=$'\033[0;33m'
  RED=$'\033[0;31m'
  RESET=$'\033[0m'
else
  GREEN=''
  YELLOW=''
  RED=''
  RESET=''
fi

usage() {
  printf 'Uso: %s [--force] [--dry-run]\n' "${0##*/}"
}

ok() {
  printf '%sOK%s %s\n' "$GREEN" "$RESET" "$1"
}

warn() {
  printf '%sPULADO%s %s\n' "$YELLOW" "$RESET" "$1"
}

fail() {
  printf '%sERRO%s %s\n' "$RED" "$RESET" "$1" >&2
}

for arg in "$@"; do
  case "$arg" in
    --force)
      FORCE=1
      ;;
    --dry-run)
      DRY_RUN=1
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      fail "Opção desconhecida: $arg"
      usage >&2
      exit 2
      ;;
  esac
done

CLAUDE_DIR="$HOME/.claude"
if [[ ! -d "$CLAUDE_DIR" ]]; then
  fail "Claude Code não encontrado: o diretório $CLAUDE_DIR não existe."
  exit 1
fi

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SKILLS_SOURCE="$SCRIPT_DIR/skills"
HOOKS_SOURCE="$SCRIPT_DIR/hooks"
BIN_SOURCE="$SCRIPT_DIR/bin"

for source_dir in "$SKILLS_SOURCE" "$HOOKS_SOURCE" "$BIN_SOURCE"; do
  if [[ ! -d "$source_dir" ]]; then
    fail "Diretório de origem não encontrado: $source_dir"
    exit 1
  fi
done

CLAUDE_SKILLS="$CLAUDE_DIR/skills"
CLAUDE_HOOKS="$CLAUDE_DIR/hooks"
USER_BIN="$HOME/bin"
BACKUP_SUFFIX=".bak-$(date '+%Y%m%d-%H%M%S')"

installed=()
skipped=()

ensure_dir() {
  local dir="$1"

  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf '[dry-run] Criaria o diretório, se necessário: %s\n' "$dir"
  else
    mkdir -p "$dir"
  fi
}

backup_file() {
  local target="$1"
  local backup="${target}${BACKUP_SUFFIX}"

  if [[ -e "$backup" || -L "$backup" ]]; then
    fail "Backup já existe e não será sobrescrito: $backup"
    exit 1
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf '[dry-run] Criaria backup: %s\n' "$backup"
  else
    cp -p "$target" "$backup"
    ok "Backup criado: $backup"
  fi
}

backup_replaced_skill_files() {
  local source_dir="$1"
  local target_dir="$2"
  local source_file
  local relative_path
  local target_file

  while IFS= read -r -d '' source_file; do
    relative_path="${source_file#"$source_dir"/}"
    target_file="$target_dir/$relative_path"

    if [[ -f "$target_file" || -L "$target_file" ]]; then
      backup_file "$target_file"
    elif [[ -e "$target_file" ]]; then
      fail "Não é possível substituir arquivo por diretório: $target_file"
      exit 1
    fi
  done < <(find "$source_dir" \( -type f -o -type l \) -print0)
}

install_skill() {
  local source_dir="$1"
  local name="${source_dir##*/}"
  local target_dir="$CLAUDE_SKILLS/$name"
  local label="skill: $name"

  if [[ -e "$target_dir" || -L "$target_dir" ]]; then
    if [[ "$FORCE" -eq 0 ]]; then
      warn "$label ($target_dir já existe)"
      skipped+=("$label")
      return
    fi

    if [[ ! -d "$target_dir" ]]; then
      fail "O destino da skill existe, mas não é um diretório: $target_dir"
      exit 1
    fi

    backup_replaced_skill_files "$source_dir" "$target_dir"
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf '[dry-run] Instalaria %s em %s\n' "$label" "$target_dir"
  else
    mkdir -p "$target_dir"
    cp -Rp "$source_dir/." "$target_dir/"
    ok "$label instalado em $target_dir"
  fi

  installed+=("$label")
}

install_file() {
  local source_file="$1"
  local target_dir="$2"
  local kind="$3"
  local make_executable="$4"
  local name="${source_file##*/}"
  local target_file="$target_dir/$name"
  local label="$kind: $name"

  if [[ -e "$target_file" || -L "$target_file" ]]; then
    if [[ "$FORCE" -eq 0 ]]; then
      warn "$label ($target_file já existe)"
      skipped+=("$label")
      return
    fi

    if [[ -d "$target_file" ]]; then
      fail "O destino existe, mas não é um arquivo: $target_file"
      exit 1
    fi

    backup_file "$target_file"
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    printf '[dry-run] Instalaria %s em %s\n' "$label" "$target_file"
    if [[ "$make_executable" -eq 1 ]]; then
      printf '[dry-run] Aplicaria chmod +x em %s\n' "$target_file"
    fi
  else
    cp -p "$source_file" "$target_file"
    if [[ "$make_executable" -eq 1 ]]; then
      chmod +x "$target_file"
    fi
    ok "$label instalado em $target_file"
  fi

  installed+=("$label")
}

ensure_dir "$CLAUDE_SKILLS"
ensure_dir "$CLAUDE_HOOKS"
ensure_dir "$USER_BIN"

for skill_dir in "$SKILLS_SOURCE"/*; do
  [[ -d "$skill_dir" ]] || continue
  install_skill "$skill_dir"
done

for hook_file in "$HOOKS_SOURCE"/*; do
  [[ -f "$hook_file" || -L "$hook_file" ]] || continue
  install_file "$hook_file" "$CLAUDE_HOOKS" "hook" 0
done

for bin_file in "$BIN_SOURCE"/*; do
  [[ -f "$bin_file" || -L "$bin_file" ]] || continue
  install_file "$bin_file" "$USER_BIN" "binário" 1
done

printf '\n'
if [[ "$DRY_RUN" -eq 1 ]]; then
  printf 'Resumo (dry-run): %d item(ns) seria(m) instalado(s); %d pulado(s).\n' \
    "${#installed[@]}" "${#skipped[@]}"
else
  printf 'Resumo: %d item(ns) instalado(s); %d pulado(s).\n' \
    "${#installed[@]}" "${#skipped[@]}"
fi

if [[ "${#skipped[@]}" -gt 0 ]]; then
  printf '%sItens pulados — execute novamente com --force para substituí-los com backup:%s\n' \
    "$YELLOW" "$RESET"
  for item in "${skipped[@]}"; do
    printf '  - %s\n' "$item"
  done
fi

printf '\nCole este bloco JSON em %s/.claude/settings.json:\n' "$HOME"
cat <<'JSON'
{
  "hooks": {
    "PostToolUse": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "$HOME/.claude/hooks/context-handoff-chip.js"
          }
        ]
      }
    ],
    "UserPromptSubmit": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "$HOME/.claude/hooks/modo-economico-nudge.sh"
          }
        ]
      }
    ]
  }
}
JSON

printf '\n%sAVISO%s Certifique-se de que %s/bin esteja no PATH.\n' \
  "$YELLOW" "$RESET" "$HOME"
