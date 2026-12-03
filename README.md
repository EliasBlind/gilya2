# ctеst

`ctеst` запускает установленный в системе `ctest` и передаёт ему аргументы командной строки без изменений, кроме собственного параметра снимка `--save` / `-s`. Стандартный вывод и поток ошибок CTest наследуются напрямую.

```text
ctеst [--save <файл-или-каталог-исходников>] [параметры ctest ...]
```

Примеры:

```bash
ctеst --save ./src
ctеst --test-dir build --output-on-failure
ctеst --save ./src --test-dir build --output-on-failure
```

Во время работы CTest однократное нажатие Right Control выводит строки, удалённые или заменённые относительно сохранённого снимка. По умолчанию `ctest` ищется через `PATH`. Переменная `CWRAPPER_CTEST` задаёт путь к исполняемому файлу CTest.

## Установка

Установщик скачивает готовый бинарный файл из GitHub Releases. Исходный код проекта и зависимости Cargo на компьютер пользователя не скачиваются и не собираются. Перед установкой бинарник проверяется по SHA-256.

### Linux / macOS

```bash
curl -fsSL https://github.com/EliasBlind/gilya2/releases/latest/download/install.sh | bash
```

Устанавливается в `~/.local/bin`. Если этой папки ещё нет в `PATH`, установщик добавит её в конфигурацию текущей оболочки (`.bashrc`, `.zshrc`, `.profile` или Fish config). После установки откройте новый терминал.

### Windows (PowerShell)

```powershell
irm https://github.com/EliasBlind/gilya2/releases/latest/download/install.ps1 | iex
```

Из `cmd.exe` можно запустить ту же установку так:

```bat
powershell -NoProfile -ExecutionPolicy Bypass -Command "irm 'https://github.com/EliasBlind/gilya2/releases/latest/download/install.ps1' | iex"
```

Устанавливается в `%LOCALAPPDATA%\Programs\ctеst`, папка добавляется в пользовательский `PATH`. Откройте новое окно терминала после установки.

## Переименование команды

Измените только содержимое `app-name.txt`, например:

```text
my-new-command
```

Затем создайте новый тег релиза. GitHub Actions соберёт бинарники с этим именем, а установщики автоматически установят команду `my-new-command`.

## Публикация бинарников

Workflow `.github/workflows/release.yml` автоматически собирает и публикует бинарники, установщики и `app-name.txt` при отправке тега вида `v*`. Установочные команды выше берут установочный скрипт и метаданные из последнего опубликованного релиза.

Поддерживаемые сборки:

- Linux x86_64 и ARM64
- macOS Intel и Apple Silicon
- Windows x86_64 и ARM64

После добавления файлов в GitHub выполните:

```bash
git add .
git commit -m "Add cross-platform binary releases"
git push origin main
git tag v0.1.0
git push origin v0.1.0
```

После успешного завершения workflow появится GitHub Release с бинарниками и `SHA256SUMS`.

## Зависимости

Программа запускает `ctest`, поэтому CTest должен быть установлен отдельно и доступен через `PATH`. На Linux требуется runtime-библиотека `libX11`. Для отслеживания клавиши также нужна графическая сессия X11 (`DISPLAY`); без неё CTest продолжит выполняться, но горячая клавиша работать не будет.

Для публичной установки репозиторий `EliasBlind/gilya2` должен быть **Public**: GitHub Releases должны скачиваться без авторизации. В командах выше предполагается, что основная ветка называется `main`; если у репозитория другая основная ветка, измените инструкцию `git push origin main` на её имя.
