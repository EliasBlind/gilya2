$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

# Keep this repository in sync with install.ps1 and uninstall.ps1.
$Repository = 'EliasBlind/gilya2'
$ReleaseBase = "https://github.com/$Repository/releases/latest/download"

try {
    # APP_NAME can be supplied explicitly when the installed command has an older name.
    $AppName = $env:APP_NAME
    if ([string]::IsNullOrWhiteSpace($AppName)) {
        $AppName = ([string](Invoke-RestMethod -Uri "$ReleaseBase/app-name.txt")).Trim().Trim([char]0xFEFF)
    }

    if ($AppName -notmatch '^[\p{L}\p{N}][\p{L}\p{N}_-]*$') {
        throw 'Недопустимое имя команды в app-name.txt или переменной APP_NAME.'
    }
    if ([string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        throw 'Не определена переменная LOCALAPPDATA.'
    }

    $Architecture = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
    switch ($Architecture) {
        'X64'   { $ArchSuffix = 'x86_64' }
        'Arm64' { $ArchSuffix = 'aarch64' }
        default { throw "Неподдерживаемая архитектура Windows: $Architecture" }
    }

    # Release asset names are stable ASCII names; installed command names may be Unicode.
    $Asset = "gilya2-windows-$ArchSuffix.exe"
    $InstallDir = Join-Path $env:LOCALAPPDATA "Programs\$AppName"
    $InstalledBinary = Join-Path $InstallDir "$AppName.exe"

    if (-not (Test-Path -LiteralPath $InstalledBinary -PathType Leaf)) {
        throw "Установленная программа не найдена: $InstalledBinary. Сначала выполните install.ps1. Если команда была переименована, задайте APP_NAME со старым именем."
    }
    if (-not (Test-Path -LiteralPath $InstallDir -PathType Container)) {
        throw "Папка установки не найдена: $InstallDir."
    }

    $TempDir = Join-Path $env:TEMP ([guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $TempDir -Force | Out-Null
    $StagedBinary = $null
    $BackupBinary = $null

    try {
        $BinaryPath = Join-Path $TempDir $Asset
        $ChecksumsPath = Join-Path $TempDir 'SHA256SUMS'

        Invoke-WebRequest -Uri "$ReleaseBase/$Asset" -OutFile $BinaryPath
        Invoke-WebRequest -Uri "$ReleaseBase/SHA256SUMS" -OutFile $ChecksumsPath

        $ChecksumPattern = '^\s*([0-9a-fA-F]{64})\s+\*?' + [regex]::Escape($Asset) + '$'
        $ExpectedHash = $null
        foreach ($Line in Get-Content -LiteralPath $ChecksumsPath) {
            if ($Line -match $ChecksumPattern) {
                $ExpectedHash = $Matches[1].ToLowerInvariant()
                break
            }
        }
        if (-not $ExpectedHash) {
            throw "В SHA256SUMS нет корректной суммы для $Asset."
        }

        $ActualHash = (Get-FileHash -LiteralPath $BinaryPath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($ActualHash -ne $ExpectedHash) {
            throw 'SHA-256 не совпадает: скачанный бинарник повреждён или изменён.'
        }

        # Stage beside the installed executable. If Windows has the app running, replacement
        # may fail because the executable is locked; in that case restore the previous file.
        $StagedBinary = Join-Path $InstallDir ".update-$([guid]::NewGuid().ToString('N')).exe"
        Copy-Item -LiteralPath $BinaryPath -Destination $StagedBinary
        $BackupBinary = Join-Path $InstallDir ".backup-$([guid]::NewGuid().ToString('N')).exe"

        Move-Item -LiteralPath $InstalledBinary -Destination $BackupBinary
        try {
            Move-Item -LiteralPath $StagedBinary -Destination $InstalledBinary
            $StagedBinary = $null
            Remove-Item -LiteralPath $BackupBinary -Force
            $BackupBinary = $null
        }
        catch {
            if ((Test-Path -LiteralPath $BackupBinary) -and -not (Test-Path -LiteralPath $InstalledBinary)) {
                Move-Item -LiteralPath $BackupBinary -Destination $InstalledBinary
                $BackupBinary = $null
            }
            throw 'Не удалось заменить бинарник. Закройте программу, если она запущена, и повторите обновление.'
        }

        Write-Host "`n$AppName успешно обновлён." -ForegroundColor Green
        Write-Host "Установленный файл: $InstalledBinary"
        Write-Host "Проверка: $AppName --help"
    }
    finally {
        if ($StagedBinary -and (Test-Path -LiteralPath $StagedBinary)) {
            Remove-Item -LiteralPath $StagedBinary -Force -ErrorAction SilentlyContinue
        }
        if ($BackupBinary -and (Test-Path -LiteralPath $BackupBinary) -and -not (Test-Path -LiteralPath $InstalledBinary)) {
            Move-Item -LiteralPath $BackupBinary -Destination $InstalledBinary -ErrorAction SilentlyContinue
        }
        Remove-Item -LiteralPath $TempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
catch {
    Write-Error "Ошибка обновления: $_"
    exit 1
}
