$ErrorActionPreference = 'Stop'

# Must match the repository used by install.ps1.
$Repository = 'EliasBlind/gilya2'
$ReleaseBase = "https://github.com/$Repository/releases/latest/download"

try {
    # APP_NAME can be supplied explicitly to remove an older command name after a rename.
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

    $ProgramsRoot = [System.IO.Path]::GetFullPath((Join-Path $env:LOCALAPPDATA 'Programs'))
    $InstallDir = [System.IO.Path]::GetFullPath((Join-Path $ProgramsRoot $AppName))
    $RootPrefix = $ProgramsRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
    if (-not $InstallDir.StartsWith($RootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw 'Путь установки вышел за пределы LOCALAPPDATA\Programs; удаление отменено.'
    }

    if (-not (Test-Path -LiteralPath $InstallDir)) {
        Write-Host "$AppName не найден: $InstallDir" -ForegroundColor Yellow
        return
    }

    $MetadataPath = Join-Path $InstallDir '.gilya2-install.json'
    $PathAddedByInstaller = $false
    $HasMetadata = $false
    if (Test-Path -LiteralPath $MetadataPath -PathType Leaf) {
        try {
            $Metadata = Get-Content -LiteralPath $MetadataPath -Raw | ConvertFrom-Json
            $PathAddedByInstaller = [bool]$Metadata.PathAddedByInstaller
            $HasMetadata = $true
        }
        catch {
            Write-Warning 'Не удалось прочитать метаданные установки; запись PATH автоматически удаляться не будет.'
        }
    }

    $UserPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $PathEntries = @($UserPath -split ';' | Where-Object { $_ -and $_.Trim() })
    $MatchingEntries = @($PathEntries | Where-Object {
        $_.Trim().TrimEnd('\') -ieq $InstallDir.TrimEnd('\')
    })

    $RemovePathEntry = $PathAddedByInstaller
    if ($MatchingEntries.Count -gt 0 -and -not $HasMetadata) {
        Write-Warning 'Эта установка создана старой версией установщика без метаданных владения PATH.'
        $Answer = Read-Host "Удалить '$InstallDir' из пользовательского PATH? Введите Y для подтверждения"
        $RemovePathEntry = ($Answer -match '^(?i)y(es)?$')
    }

    if ($RemovePathEntry -and $MatchingEntries.Count -gt 0) {
        $NewPathEntries = @($PathEntries | Where-Object {
            $_.Trim().TrimEnd('\') -ine $InstallDir.TrimEnd('\')
        })
        [Environment]::SetEnvironmentVariable('Path', ($NewPathEntries -join ';'), 'User')
        $env:Path = (($env:Path -split ';' | Where-Object {
            $_ -and $_.Trim().TrimEnd('\') -ine $InstallDir.TrimEnd('\')
        }) -join ';')
        Write-Host 'Удалена запись PATH, созданная установщиком.'
    }

    # The installer uses a dedicated per-application directory. Remove only that directory.
    Remove-Item -LiteralPath $InstallDir -Recurse -Force

    Write-Host "`n$AppName успешно удалён." -ForegroundColor Green
    Write-Host "Удалена папка: $InstallDir"
    if ($MatchingEntries.Count -gt 0 -and -not $RemovePathEntry) {
        Write-Warning 'Запись PATH оставлена без изменений. При необходимости удалите её вручную из пользовательского PATH.'
    }
    Write-Host 'Откройте новое окно терминала, чтобы обновить PATH.'
    Write-Host 'Пользовательские снимки и данные проекта не удалялись.'
}
catch {
    Write-Error "Ошибка удаления: $_"
    throw
}
