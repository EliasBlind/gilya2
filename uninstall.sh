#!/usr/bin/env bash
set -Eeuo pipefail

# Must match the repository used by install.sh.
REPOSITORY="EliasBlind/gilya2"
RELEASE_BASE="https://github.com/${REPOSITORY}/releases/latest/download"

fail() {
  printf 'Ошибка удаления: %s\n' "$1" >&2
  exit 1
}

command -v curl >/dev/null 2>&1 || fail 'для получения app-name.txt требуется curl'
[[ -n "${HOME:-}" ]] || fail 'не определена домашняя папка пользователя'

# APP_NAME can be supplied explicitly to remove an older command name after a rename.
APP_NAME="${APP_NAME:-}"
if [[ -z "$APP_NAME" ]]; then
  TMP_FILE="$(mktemp)"
  trap 'rm -f "$TMP_FILE"' EXIT
  curl --fail --location --silent --show-error --retry 3 \
    "${RELEASE_BASE}/app-name.txt" --output "$TMP_FILE" || \
    fail 'не удалось получить app-name.txt. Для приватного репозитория нужна авторизация; либо задайте APP_NAME вручную.'
  APP_NAME="$(tr -d '\r\n' < "$TMP_FILE")"
fi

# Accept UTF-8 names (including Cyrillic) but reject path separators and whitespace.
BOM=$'\xEF\xBB\xBF'
APP_NAME="${APP_NAME#"$BOM"}"
ASCII_PART="$(printf '%s' "$APP_NAME" | LC_ALL=C tr -d '\200-\377')"
[[ -n "$APP_NAME" && "$ASCII_PART" =~ ^[A-Za-z0-9_-]*$ ]] || \
  fail 'недопустимое имя команды; задайте APP_NAME без пробелов и разделителей пути'
[[ "$APP_NAME" != -* && "$APP_NAME" != *'/'* && "$APP_NAME" != *'\\'* && "$APP_NAME" != *[[:space:]]* ]] || \
  fail 'недопустимое имя команды'
if command -v iconv >/dev/null 2>&1; then
  printf '%s' "$APP_NAME" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1 || \
    fail 'APP_NAME должен быть корректной строкой UTF-8'
fi

INSTALL_DIR="${INSTALL_DIR:-${HOME}/.local/bin}"
INSTALLED_BINARY="${INSTALL_DIR}/${APP_NAME}"
REMOVED_BINARY=0
if [[ -f "$INSTALLED_BINARY" || -L "$INSTALLED_BINARY" ]]; then
  rm -f -- "$INSTALLED_BINARY" || fail "не удалось удалить ${INSTALLED_BINARY}; возможно, нет прав доступа"
  REMOVED_BINARY=1
fi

# Remove only PATH lines that this installer marked. User-authored PATH entries are kept.
MARKER="# Added by ${APP_NAME} installer"
RC_FILES=(
  "${HOME}/.bashrc"
  "${HOME}/.zshrc"
  "${HOME}/.profile"
  "${HOME}/.config/fish/config.fish"
)
REMOVED_PATH_BLOCKS=0
for RC_FILE in "${RC_FILES[@]}"; do
  [[ -f "$RC_FILE" ]] || continue
  TMP_RC="$(mktemp "${RC_FILE}.uninstall.XXXXXX")"
  awk -v marker="$MARKER" '
    {
      if (pending_marker) {
        if ($0 ~ /^[[:space:]]*(export[[:space:]]+PATH=|fish_add_path[[:space:]])/) {
          pending_marker = 0
          removed = 1
          next
        }
        print marker
        pending_marker = 0
      }
      if ($0 == marker) {
        pending_marker = 1
        next
      }
      print
    }
    END {
      if (pending_marker) print marker
      if (removed) exit 10
    }
  ' "$RC_FILE" > "$TMP_RC" || STATUS=$?
  STATUS="${STATUS:-0}"
  if [[ "$STATUS" -eq 10 ]]; then
    # Write back in place to preserve the original file permissions and ownership.
    cat "$TMP_RC" > "$RC_FILE"
    REMOVED_PATH_BLOCKS=$((REMOVED_PATH_BLOCKS + 1))
  elif [[ "$STATUS" -ne 0 ]]; then
    rm -f "$TMP_RC"
    fail "не удалось обработать ${RC_FILE}"
  fi
  rm -f "$TMP_RC"
  unset STATUS
 done

if [[ "$REMOVED_BINARY" -eq 1 || "$REMOVED_PATH_BLOCKS" -gt 0 ]]; then
  printf '\n%s удалён.\n' "$APP_NAME"
else
  printf '\nУстановка %s не найдена в %s.\n' "$APP_NAME" "$INSTALL_DIR"
fi
if [[ "$REMOVED_BINARY" -eq 1 ]]; then
  printf 'Удалён файл: %s\n' "$INSTALLED_BINARY"
fi
if [[ "$REMOVED_PATH_BLOCKS" -gt 0 ]]; then
  printf 'Удалены записи PATH, созданные установщиком (%s файл(ов)).\n' "$REMOVED_PATH_BLOCKS"
fi
printf 'Откройте новый терминал, чтобы обновить PATH.\n'
printf 'Папки ~/.local/bin и пользовательские снимки/данные проекта не удалялись.\n'
