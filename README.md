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
