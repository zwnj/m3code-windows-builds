$ErrorActionPreference = 'Stop'
Unregister-ScheduledTask -TaskName 'M3CodePersonalUpdate' -Confirm:$false
Write-Host 'Scheduled task removed. Settings and backups preserved in LocalAppData\M3CodePersonalUpdater.'
Write-Host 'T3CODE_HOME and T3CODE_DISABLE_AUTO_UPDATE were intentionally left unchanged.'
