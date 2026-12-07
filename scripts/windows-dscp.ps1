#Requires -RunAsAdministrator
#Requires -Modules NetQos, ScheduledTasks

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('Menu', 'List', 'Add', 'Remove', 'Enable', 'Disable')]
    [string] $Action = 'Menu',

    [Parameter(Position = 1)]
    [string[]] $ExePath
)

$ErrorActionPreference = 'Stop'

function Select-Executable {
    param([string[]] $Paths)

    if (!$Paths.Count) {
        Write-Host 'Список пуст.' -ForegroundColor DarkGray
        return
    }

    for ($i = 0; $i -lt $Paths.Count; $i++) {
        Write-Host ('  {0,2}. {1}' -f ($i + 1), $Paths[$i])
    }
    Write-Host '   0. Назад' -ForegroundColor DarkGray
    $number = 0
    $choice = Read-Host 'Номер программы'
    if ($choice -eq '0' -or !$choice) { return }
    if (![int]::TryParse($choice, [ref]$number) -or $number -lt 1 -or $number -gt $Paths.Count) {
        throw 'Выбери номер из списка.'
    }
    $Paths[$number - 1]
}

if ($Action -eq 'Menu') {
    if ($ExePath) { throw 'Путь к EXE принимают только команды Add и Remove.' }

    while ($true) {
        $status = & $PSCommandPath List | ConvertFrom-Json
        Write-Host ''
        Write-Host '  VPN Manager | Обход VPN на Windows' -ForegroundColor Cyan
        Write-Host '  Windows ставит DSCP 8 (CS1), а панель на роутере отправляет помеченный трафик напрямую.'
        if ($status.StartupEnabled) {
            Write-Host '  Автозагрузка: включена' -ForegroundColor Green
        } else {
            Write-Host '  Автозагрузка: выключена' -ForegroundColor Yellow
        }

        Write-Host ''
        Write-Host '  Программы в списке' -ForegroundColor Cyan
        if (!$status.Executables.Count) {
            Write-Host '  Пока пусто. Добавь программу и включи автозагрузку.' -ForegroundColor DarkGray
        }
        foreach ($path in $status.Executables) {
            $marked = $status.ActivePolicies | Where-Object { $_.AppPathName -eq $path -and $_.DSCPValue -eq 8 }
            if ($marked) {
                Write-Host "  [DSCP 8] $path" -ForegroundColor Green
            } else {
                Write-Host "  [Неактивно] $path" -ForegroundColor Yellow
            }
        }

        Write-Host ''
        Write-Host '  1. Найти и добавить запущенную программу'
        Write-Host '  2. Добавить программу по пути к EXE'
        Write-Host '  3. Убрать программу из списка'
        Write-Host '  4. Применить и включить автозагрузку'
        Write-Host '  5. Снять метки и отключить автозагрузку'
        Write-Host '  0. Выход' -ForegroundColor DarkGray

        try {
            switch (Read-Host 'Выбери действие') {
                '1' {
                    $search = (Read-Host 'Часть имени программы, например qbittorrent (Enter — назад)').Trim()
                    if ($search) {
                        $pattern = '*' + [WildcardPattern]::Escape($search) + '*'
                        $candidates = @(Get-Process | Where-Object {
                            $_.ProcessName -like $pattern -and $_.Path -and $_.Path -notin $status.Executables
                        } | Select-Object -ExpandProperty Path -Unique | Sort-Object)
                        $path = Select-Executable $candidates
                        if ($path) { & $PSCommandPath Add $path }
                    }
                }
                '2' {
                    $path = (Read-Host 'Полный путь к EXE (Enter — назад)').Trim().Trim('"')
                    if ($path) { & $PSCommandPath Add $path }
                }
                '3' {
                    $path = Select-Executable $status.Executables
                    if ($path) { & $PSCommandPath Remove $path }
                }
                '4' { & $PSCommandPath Enable }
                '5' { & $PSCommandPath Disable }
                '0' { return }
                default { Write-Host 'Выбери действие от 0 до 5.' -ForegroundColor Yellow }
            }
        } catch {
            Write-Host "  Ошибка: $($_.Exception.Message)" -ForegroundColor Red
        }
    }
}

$taskName = 'VPN Manager DSCP'
$policyPrefix = 'VPNManagerDSCP-'
$task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
$paths = @()
if ($task) {
    $paths = @($task.Description | ConvertFrom-Json)
}

if ($Action -in 'Add', 'Remove') {
    if (!$ExePath) {
        throw 'Specify at least one full path to an .exe file.'
    }
    foreach ($path in $ExePath) {
        if ($path -notmatch '^[a-zA-Z]:[\\/]' -or [IO.Path]::GetExtension($path) -ne '.exe') {
            throw "Expected an absolute local .exe path: $path"
        }
        $path = [IO.Path]::GetFullPath($path)
        if ($Action -eq 'Add') {
            if (!(Test-Path -LiteralPath $path -PathType Leaf)) {
                throw "Executable not found: $path"
            }
            if ($path -notin $paths) {
                $paths += $path
            }
        } else {
            $paths = @($paths | Where-Object { $_ -ne $path })
        }
    }
} elseif ($ExePath) {
    throw 'Only Add and Remove accept an executable path.'
}

if ($Action -eq 'List') {
    [pscustomobject]@{
        StartupEnabled = [bool]($task -and $task.Settings.Enabled)
        Executables = $paths
        ActivePolicies = @(Get-NetQosPolicy -PolicyStore ActiveStore |
            Where-Object Name -like "$policyPrefix*" |
            Select-Object Name, AppPathName, DSCPValue)
    } | ConvertTo-Json -Depth 4
    return
}

if ($Action -eq 'Disable') {
    if ($task) {
        Disable-ScheduledTask -InputObject $task | Out-Null
        if ((Get-ScheduledTask -TaskName $taskName).State -eq 'Running') {
            Stop-ScheduledTask -TaskName $taskName
        }
    }
    Get-NetQosPolicy -PolicyStore ActiveStore | Where-Object Name -like "$policyPrefix*" |
        Remove-NetQosPolicy -Confirm:$false
    return
}

if ($Action -eq 'Enable' -and !$paths.Count) {
    throw 'Сначала добавь хотя бы одну программу.'
}

$enabled = $Action -eq 'Enable' -or ($task -and $task.Settings.Enabled)
$config = ConvertTo-Json -InputObject $paths -Compress
$config64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($config))
$apply = @'
$ErrorActionPreference = 'Stop'
$paths = @([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('__CONFIG__')) | ConvertFrom-Json)
$active = @(Get-NetQosPolicy -PolicyStore ActiveStore | Where-Object Name -like 'VPNManagerDSCP-*')
foreach ($policy in $active) {
    if ($policy.AppPathName -notin $paths -or $policy.DSCPValue -ne 8) {
        $policy | Remove-NetQosPolicy -Confirm:$false
    }
}
foreach ($path in $paths) {
    if (!($active | Where-Object { $_.AppPathName -eq $path -and $_.DSCPValue -eq 8 })) {
        $name = 'VPNManagerDSCP-' + [guid]::NewGuid().ToString('N')
        New-NetQosPolicy -Name $name -PolicyStore ActiveStore -AppPathNameMatchCondition $path -DSCPAction 8 | Out-Null
    }
}
'@
$apply = $apply.Replace('__CONFIG__', $config64)
$encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($apply))
$taskAction = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" `
    -Argument "-NoProfile -NonInteractive -EncodedCommand $encoded"
$settings = New-ScheduledTaskSettingsSet -Disable:(-not $enabled) -StartWhenAvailable `
    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName $taskName -Description $config -Action $taskAction `
    -Trigger (New-ScheduledTaskTrigger -AtStartup) -Settings $settings -User SYSTEM -RunLevel Highest -Force | Out-Null
if ($enabled) {
    & ([scriptblock]::Create($apply))
}
