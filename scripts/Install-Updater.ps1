param(
    [Parameter(Mandatory=$true)][string]$Repository,
    [string]$DataHome = (Join-Path $env:USERPROFILE '.t3'),
    [string[]]$ExtraBackupPaths = @(),
    [string]$DailyTime = '09:00'
)
$ErrorActionPreference = 'Stop'
if ($Repository -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') { throw 'Use owner/repository' }
$DataHome = [IO.Path]::GetFullPath($DataHome)
$existing = [Environment]::GetEnvironmentVariable('T3CODE_HOME', 'User')
if ($existing -and $existing -ne $DataHome) { throw "Existing T3CODE_HOME is $existing. Pass that path explicitly after review." }
$root = Join-Path $env:LOCALAPPDATA 'M3CodePersonalUpdater'
New-Item -ItemType Directory -Force -Path $root | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'Update.ps1') (Join-Path $root 'Update.ps1') -Force
$paths = @($DataHome, (Join-Path $env:APPDATA 'M3 Code'), (Join-Path $env:APPDATA 'T3 Code'), (Join-Path $env:APPDATA '@t3tools\desktop'), (Join-Path $env:APPDATA 't3code'), (Join-Path $env:APPDATA 't3code-v2')) + $ExtraBackupPaths
@{ repository = $Repository; backupPaths = @($paths | Select-Object -Unique) } |
    ConvertTo-Json -Depth 4 | Set-Content (Join-Path $root 'settings.json') -Encoding UTF8
[Environment]::SetEnvironmentVariable('T3CODE_HOME', $DataHome, 'User')
[Environment]::SetEnvironmentVariable('T3CODE_DISABLE_AUTO_UPDATE', '1', 'User')
$env:T3CODE_HOME = $DataHome
$env:T3CODE_DISABLE_AUTO_UPDATE = '1'
$action = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument ('-NoProfile -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "' + (Join-Path $root 'Update.ps1') + '"')
$trigger = New-ScheduledTaskTrigger -Daily -At ([datetime]::ParseExact($DailyTime, 'HH:mm', [Globalization.CultureInfo]::InvariantCulture))
$principal = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -MultipleInstances IgnoreNew -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName 'M3CodePersonalUpdate' -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
Write-Host 'Updater installed. Sign out/in before starting M3 Code. Run the task manually for first installation.'
