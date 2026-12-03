#!/usr/bin/env bash
set -Eeuo pipefail

# Keep this repository in sync with install.sh and uninstall.sh.
REPOSITORY="EliasBlind/gilya2"
RELEASE_BASE="https://github.com/${REPOSITORY}/releases/latest/download"

fail() {
  printf 'Ошибка обновления: %s\n' "$1" >&2
  exit 1
}

command -v curl >/dev/null 2>&1 || fail 'для скачивания обновления требуется curl'
command -v uname >/dev/null 2>&1 || fail 'не удалось определить операционную систему'
[[ -n "${HOME:-}" ]] || fail 'не определена домашняя папка пользователя'

OS="$(uname -s)"
ARCH="$(uname -m)"
case "$OS" in
  Linux) PLATFORM="linux" ;;
  Darwin) PLATFORM="macos" ;;
  *) fail "эта версия обновлятора поддерживает Linux и macOS, обнаружено: ${OS}" ;;
esac

case "$ARCH" in
  x86_64|amd64) ARCH="x86_64" ;;
  aarch64|arm64) ARCH="aarch64" ;;
  *) fail "неподдерживаемая архитектура: ${ARCH}" ;;
esac

ASSET="${PLATFORM}-${ARCH}"
ASSET_FILE="gilya2-${ASSET}"
INSTALL_DIR="${INSTALL_DIR:-${HOME}/.local/bin}"

TMP_DIR="$(mktemp -d)" || fail 'не удалось создать временную папку'
STAGED_FILE=''
cleanup() {
  [[ -z "$STAGED_FILE" ]] || rm -f "$STAGED_FILE"
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

fetch() {
  curl --fail --location --silent --show-error --retry 3 "$1" --output "$2"
}

fetch "${RELEASE_BASE}/app-name.txt" "${TMP_DIR}/app-name.txt" || \
  fail 'не удалось получить app-name.txt из последнего GitHub Release'

# APP_NAME can be supplied explicitly when the installed command has an older name.
if [[ -z "${APP_NAME:-}" ]]; then
  APP_NAME="$(tr -d '\r\n' < "${TMP_DIR}/app-name.txt")"
fi
BOM=$'\xEF\xBB\xBF'
APP_NAME="${APP_NAME#"$BOM"}"
[[ -n "$APP_NAME" ]] || fail 'имя команды пустое'
[[ "$APP_NAME" != -* && "$APP_NAME" != '.' && "$APP_NAME" != '..' ]] || \
  fail 'недопустимое имя команды'
[[ "$APP_NAME" != *'/'* && "$APP_NAME" != *'\'* && "$APP_NAME" != *[[:space:]]* ]] || \
  fail 'в имени команды запрещены пробелы и разделители пути'
ASCII_PART="$(printf '%s' "$APP_NAME" | LC_ALL=C tr -d '\200-\377')"
[[ "$ASCII_PART" =~ ^[A-Za-z0-9_-]*$ ]] || \
  fail 'в имени команды разрешены Unicode-буквы, латинские буквы, цифры, _ и -'
command -v iconv >/dev/null 2>&1 || fail 'для проверки UTF-8 требуется iconv'
printf '%s' "$APP_NAME" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1 || \
  fail 'имя команды должно быть корректной строкой UTF-8'

TARGET="${INSTALL_DIR}/${APP_NAME}"
[[ -d "$INSTALL_DIR" ]] || fail "папка установки не найдена: ${INSTALL_DIR}. Сначала установите программу или задайте INSTALL_DIR."
[[ -f "$TARGET" ]] || fail "установленная программа не найдена: ${TARGET}. Сначала выполните install.sh. Если команда была переименована, задайте APP_NAME со старым именем."
[[ -w "$INSTALL_DIR" ]] || fail "нет прав на запись в ${INSTALL_DIR}"

fetch "${RELEASE_BASE}/${ASSET_FILE}" "${TMP_DIR}/${ASSET_FILE}" || \
  fail "не удалось скачать бинарник ${ASSET_FILE} из последнего релиза"
fetch "${RELEASE_BASE}/SHA256SUMS" "${TMP_DIR}/SHA256SUMS" || \
  fail 'не удалось скачать SHA256SUMS из последнего GitHub Release'

EXPECTED_HASH="$(awk -v file="$ASSET_FILE" '$2 == file { print $1; exit }' "${TMP_DIR}/SHA256SUMS" | tr '[:upper:]' '[:lower:]')"
[[ "$EXPECTED_HASH" =~ ^[[:xdigit:]]{64}$ ]] || \
  fail "для ${ASSET_FILE} нет корректной SHA-256 суммы в SHA256SUMS"

if command -v sha256sum >/dev/null 2>&1; then
  ACTUAL_HASH="$(sha256sum "${TMP_DIR}/${ASSET_FILE}" | awk '{print $1}' | tr '[:upper:]' '[:lower:]')"
elif command -v shasum >/dev/null 2>&1; then
  ACTUAL_HASH="$(shasum -a 256 "${TMP_DIR}/${ASSET_FILE}" | awk '{print $1}' | tr '[:upper:]' '[:lower:]')"
else
  fail 'не найдена sha256sum или shasum для проверки бинарника'
fi
[[ "$ACTUAL_HASH" == "$EXPECTED_HASH" ]] || \
  fail 'SHA-256 не совпадает: скачанный бинарник повреждён или изменён'

# Stage the new executable in the install directory so the final rename stays on one filesystem.
STAGED_FILE="$(mktemp "${INSTALL_DIR}/.${APP_NAME}.update.XXXXXX")" || \
  fail "не удалось создать временный файл в ${INSTALL_DIR}"
cp "${TMP_DIR}/${ASSET_FILE}" "$STAGED_FILE" || fail 'не удалось подготовить новый бинарник'
chmod 0755 "$STAGED_FILE" || fail 'не удалось установить права на новый бинарник'
mv -f "$STAGED_FILE" "$TARGET" || fail 'не удалось заменить бинарник. Закройте запущенную программу и повторите обновление.'
STAGED_FILE=''

printf '\n%s успешно обновлён.\n' "$APP_NAME"
printf 'Установленный файл: %s\n' "$TARGET"
printf 'Проверка: %s --help\n' "$APP_NAME"
