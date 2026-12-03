#!/usr/bin/env bash
set -Eeuo pipefail

REPOSITORY="EliasBlind/gilya2"
RELEASE_BASE="https://github.com/${REPOSITORY}/releases/latest/download"

fail() {
  printf 'Ошибка установки: %s\n' "$1" >&2
  exit 1
}

command -v curl >/dev/null 2>&1 || fail "для установки требуется curl"
command -v uname >/dev/null 2>&1 || fail "не удалось определить операционную систему"
[[ -n "${HOME:-}" ]] || fail 'не определена домашняя папка пользователя'

OS="$(uname -s)"
ARCH="$(uname -m)"
case "$OS" in
  Linux) PLATFORM="linux" ;;
  Darwin) PLATFORM="macos" ;;
  *) fail "эта версия установщика поддерживает Linux и macOS, обнаружено: ${OS}" ;;
esac

case "$ARCH" in
  x86_64|amd64) ARCH="x86_64" ;;
  aarch64|arm64) ARCH="aarch64" ;;
  *) fail "неподдерживаемая архитектура: ${ARCH}" ;;
esac

ASSET="${PLATFORM}-${ARCH}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

fetch() {
  curl --fail --location --silent --show-error --retry 3 "$1" --output "$2"
}

fetch "${RELEASE_BASE}/app-name.txt" "${TMP_DIR}/app-name.txt" || \
  fail "не удалось получить app-name.txt из последнего GitHub Release"
APP_NAME="$(tr -d '\r\n' < "${TMP_DIR}/app-name.txt")"
[[ "$APP_NAME" =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ ]] || \
  fail 'app-name.txt содержит недопустимое имя команды'

ASSET_FILE="${APP_NAME}-${ASSET}"
fetch "${RELEASE_BASE}/${ASSET_FILE}" "${TMP_DIR}/${ASSET_FILE}" || \
  fail "не найден бинарник ${ASSET_FILE}. Сначала опубликуйте GitHub Release с тегом v*"
fetch "${RELEASE_BASE}/SHA256SUMS" "${TMP_DIR}/SHA256SUMS" || \
  fail 'не удалось скачать SHA256SUMS из последнего GitHub Release'

EXPECTED_HASH="$(awk -v file="$ASSET_FILE" '$2 == file { print $1; exit }' "${TMP_DIR}/SHA256SUMS")"
[[ "$EXPECTED_HASH" =~ ^[[:xdigit:]]{64}$ ]] || \
  fail "для ${ASSET_FILE} нет корректной SHA-256 суммы в SHA256SUMS"

if command -v sha256sum >/dev/null 2>&1; then
  ACTUAL_HASH="$(sha256sum "${TMP_DIR}/${ASSET_FILE}" | awk '{print $1}')"
elif command -v shasum >/dev/null 2>&1; then
  ACTUAL_HASH="$(shasum -a 256 "${TMP_DIR}/${ASSET_FILE}" | awk '{print $1}')"
else
  fail 'не найдена sha256sum или shasum для проверки бинарника'
fi
[[ "$ACTUAL_HASH" == "$EXPECTED_HASH" ]] || \
  fail 'SHA-256 не совпадает: скачанный бинарник повреждён или изменён'

INSTALL_DIR="${INSTALL_DIR:-${HOME}/.local/bin}"
mkdir -p "$INSTALL_DIR" || fail "не удалось создать папку ${INSTALL_DIR}"
install -m 0755 "${TMP_DIR}/${ASSET_FILE}" "${INSTALL_DIR}/${APP_NAME}" || \
  fail "не удалось установить ${APP_NAME} в ${INSTALL_DIR}"

case ":${PATH:-}:" in
  *":${INSTALL_DIR}:"*)
    PATH_UPDATED=0
    ;;
  *)
    PATH_UPDATED=1
    SHELL_NAME="$(basename "${SHELL:-sh}")"
    case "$SHELL_NAME" in
      zsh)
        RC_FILE="${HOME}/.zshrc"
        printf -v ESCAPED_INSTALL_DIR '%q' "$INSTALL_DIR"
        PATH_LINE="export PATH=${ESCAPED_INSTALL_DIR}:\$PATH"
        ;;
      bash)
        RC_FILE="${HOME}/.bashrc"
        printf -v ESCAPED_INSTALL_DIR '%q' "$INSTALL_DIR"
        PATH_LINE="export PATH=${ESCAPED_INSTALL_DIR}:\$PATH"
        ;;
      fish)
        RC_FILE="${HOME}/.config/fish/config.fish"
        mkdir -p "$(dirname "$RC_FILE")"
        PATH_LINE="fish_add_path \"${INSTALL_DIR}\""
        ;;
      *)
        RC_FILE="${HOME}/.profile"
        printf -v ESCAPED_INSTALL_DIR '%q' "$INSTALL_DIR"
        PATH_LINE="export PATH=${ESCAPED_INSTALL_DIR}:\$PATH"
        ;;
    esac
    touch "$RC_FILE"
    if ! grep -Fqx -- "$PATH_LINE" "$RC_FILE"; then
      {
        printf '\n# Added by %s installer\n' "$APP_NAME"
        printf '%s\n' "$PATH_LINE"
      } >> "$RC_FILE"
    fi
    ;;
esac

printf '\n%s успешно установлен.\n' "$APP_NAME"
printf 'Путь: %s/%s\n' "$INSTALL_DIR" "$APP_NAME"
if [[ "$PATH_UPDATED" -eq 1 ]]; then
  printf 'Папка добавлена в настройки PATH (%s). Перезапустите терминал, затем выполните: %s --help\n' "$RC_FILE" "$APP_NAME"
else
  printf 'Проверка: %s --help\n' "$APP_NAME"
fi
