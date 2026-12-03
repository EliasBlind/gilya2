$ErrorActionPreference = 'Stop'

$Repository = 'EliasBlind/gilya2'
$ReleaseBase = "https://github.com/$Repository/releases/latest/download"

try {
    $AppName = ([string](Invoke-RestMethod -Uri "$ReleaseBase/app-name.txt")).Trim().Trim([char]0xFEFF)
    # .NET Unicode categories allow mixed Cyrillic/Latin command names.
    if ($AppName -notmatch '^[\p{L}\p{N}][\p{L}\p{N}_-]*$') {
        throw 'app-name.txt: разрешены буквы, цифры, _ и -; пробелы запрещены.'
    }

    $Architecture = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
    switch ($Architecture) {
        'X64'   { $ArchSuffix = 'x86_64' }
        'Arm64' { $ArchSuffix = 'aarch64' }
        default { throw "Неподдерживаемая архитектура Windows: $Architecture" }
    }

    # Release asset names stay ASCII; the installed executable uses $AppName.
    $Asset = "gilya2-windows-$ArchSuffix.exe"
    $TempDir = Join-Path $env:TEMP ([guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $TempDir -Force | Out-Null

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

        $InstallDir = Join-Path $env:LOCALAPPDATA "Programs\$AppName"
        New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
        $InstalledBinary = Join-Path $InstallDir "$AppName.exe"
        Copy-Item -LiteralPath $BinaryPath -Destination $InstalledBinary -Force

        $UserPath = [Environment]::GetEnvironmentVariable('Path', 'User')
        $PathEntries = @($UserPath -split ';' | Where-Object { $_ -and $_.Trim() })
        $AlreadyPresent = $false
        foreach ($Entry in $PathEntries) {
            if ($Entry.TrimEnd('\') -ieq $InstallDir.TrimEnd('\')) {
                $AlreadyPresent = $true
                break
            }
        }
        if (-not $AlreadyPresent) {
            $NewUserPath = (@($PathEntries) + $InstallDir) -join ';'
            [Environment]::SetEnvironmentVariable('Path', $NewUserPath, 'User')
        }
        if (($env:Path -split ';') -notcontains $InstallDir) {
            $env:Path = "$InstallDir;$env:Path"
        }

        Write-Host "`n$AppName успешно установлен." -ForegroundColor Green
        Write-Host "Путь: $InstalledBinary"
        if (-not $AlreadyPresent) {
            Write-Host 'Папка добавлена в пользовательский PATH. Откройте новое окно терминала.'
        }
        Write-Host "Проверка: $AppName --help"
    }
    finally {
        Remove-Item -LiteralPath $TempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
catch {
    Write-Error "Ошибка установки: $_"
    exit 1
}
