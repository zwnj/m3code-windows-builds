# Windows PowerShell 5.1. Runs interactively, never as SYSTEM.
param([switch]$Manual)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$root = $PSScriptRoot
$mutex = New-Object System.Threading.Mutex($false, 'Local\M3CodePersonalUpdater')
if (!$mutex.WaitOne(0)) { $mutex.Dispose(); return }
$temp = $null

function Get-InstallerDownload {
    param(
        [Parameter(Mandatory=$true)][string]$Uri,
        [Parameter(Mandatory=$true)][string]$Destination,
        [switch]$ShowProgress
    )
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) {
        $arguments = @('--location', '--fail', '--retry', '3', '--retry-delay', '2', '--output', $Destination)
        if ($ShowProgress) { $arguments += '--progress-bar' }
        else { $arguments += @('--silent', '--show-error') }
        $arguments += $Uri
        & $curl.Source @arguments
        if ($LASTEXITCODE -ne 0) { throw "Installer download failed (curl exit code $LASTEXITCODE)." }
        return
    }
    Invoke-WebRequest -UseBasicParsing -Uri $Uri -OutFile $Destination -TimeoutSec 1800
}

try {
    $config = Get-Content (Join-Path $root 'settings.json') -Raw | ConvertFrom-Json
    $repo = [string]$config.repository
    if ($repo -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') { throw 'Invalid repository' }
    $headers = @{ 'User-Agent' = 'Personal-M3-Updater'; Accept = 'application/vnd.github+json' }
    $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases/latest" -Headers $headers -TimeoutSec 30
    $manifestAsset = @($release.assets | Where-Object { $_.name -eq 'build-info.json' })
    $installerAsset = @($release.assets | Where-Object { $_.name -eq 'M3-Code-Setup.exe' })
    if ($manifestAsset.Count -ne 1 -or $installerAsset.Count -ne 1) { throw 'Missing release assets' }
    foreach ($asset in @($manifestAsset[0], $installerAsset[0])) {
        $uri = [uri]$asset.browser_download_url
        if ($uri.Scheme -ne 'https' -or $uri.Host -ne 'github.com' -or !$uri.AbsolutePath.StartsWith("/$repo/releases/download/", [StringComparison]::OrdinalIgnoreCase)) {
            throw 'Unexpected download origin'
        }
    }
    $manifest = Invoke-RestMethod -Uri $manifestAsset[0].browser_download_url -Headers $headers -TimeoutSec 30
    if ($manifest.schema -ne 1 -or $manifest.upstream -ne 'MiaAI-Lab/m3code' -or
        $manifest.commit -notmatch '^[0-9a-f]{40}$' -or $manifest.sha256 -notmatch '^[0-9a-f]{64}$' -or
        $manifest.asset -ne 'M3-Code-Setup.exe' -or $manifest.version -ne "1.0.$($manifest.sequence)" -or
        $manifest.sequence -notmatch '^\d+$' -or [long]$manifest.sequence -lt 1 -or
        [long]$manifest.size -ne [long]$installerAsset[0].size) { throw 'Invalid or incompatible manifest' }
    $statePath = Join-Path $root 'installed.json'
    $installed = 0
    if (Test-Path $statePath) { $installed = [long](Get-Content $statePath -Raw | ConvertFrom-Json).sequence }
    if ([long]$manifest.sequence -le $installed) {
        if ($Manual) { [void][Windows.Forms.MessageBox]::Show('No newer release found.', 'M3 Code') }
        return
    }
    $message = "Version $($manifest.version) is available.`nSource: $($manifest.upstream)@$($manifest.commit)`n`nReview the release at github.com/$repo/releases before proceeding. This installer is unsigned.`nClose M3 Code and stop its background service and active agents first.`n`nDownload, back up and install now?"
    if ([Windows.Forms.MessageBox]::Show($message, 'M3 Code update', 'YesNo', 'Warning') -ne 'Yes') { return }
    $temp = Join-Path $root ('download-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $temp | Out-Null
    $exe = Join-Path $temp 'M3-Code-Setup.exe'
    Get-InstallerDownload -Uri $installerAsset[0].browser_download_url -Destination $exe -ShowProgress:$Manual
    # Do not depend on PowerShell module autoloading in a scheduled session.
    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    $stream = [System.IO.File]::OpenRead($exe)
    try {
        $actualHash = ([BitConverter]::ToString($sha256.ComputeHash($stream))).Replace('-', '').ToLowerInvariant()
    } finally {
        $stream.Dispose()
        $sha256.Dispose()
    }
    if ($actualHash -ne $manifest.sha256 -or (Get-Item $exe).Length -ne [long]$manifest.size) {
        throw 'Installer integrity check failed'
    }
    # Check common process names and command lines; cannot prove all writers are stopped.
    $running = @(Get-CimInstance Win32_Process | Where-Object {
        $_.ProcessId -ne $PID -and ($_.Name -match '^(?:(?:M3 Code|T3 Code)(?: \((?:Alpha|Beta|Nightly)\))?|t3|m3code|t3code|t3-resource-monitor)(?:\.exe)?$' -or
        ($_.CommandLine -and $_.CommandLine -match '(?i)(m3code|t3code).*(server|dev-runner)|server\.asar'))
    })
    if ($running.Count -gt 0) { throw 'M3/T3 processes may still be running. Stop them and retry.' }
    if ([Windows.Forms.MessageBox]::Show('Confirm all M3/T3 desktop windows, background servers and agents are stopped. Backups contain sensitive local data. Continue?', 'Backup confirmation', 'YesNo', 'Warning') -ne 'Yes') { return }
    $backup = Join-Path $root ('backups\' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8))
    New-Item -ItemType Directory -Path $backup -Force | Out-Null
    $index = @()
    $n = 0
    foreach ($source in @($config.backupPaths)) {
        if (!(Test-Path -LiteralPath $source -PathType Container)) { continue }
        $item = Get-Item -LiteralPath $source -Force
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Backup source is a reparse point: $source" }
        $n++
        $dest = Join-Path $backup "data-$n"
        & robocopy.exe $source $dest /E /XJ /SL /R:1 /W:1 /MT:8 /COPY:DAT /DCOPY:DAT /NP /NFL /NDL | Out-Null
        if ($LASTEXITCODE -ge 8) { throw "Backup failed: $source" }
        $index += @{ source = $source; folder = "data-$n" }
    }
    if ($n -eq 0 -and $installed -gt 0) { throw 'No existing data folders found; check backup settings' }
    $index | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $backup 'paths.json') -Encoding UTF8
    Copy-Item (Join-Path $root 'settings.json') $backup
    if (Test-Path $statePath) { Copy-Item $statePath $backup }
    # Use ordinary interactive NSIS installation; no silent switch or signature bypass.
    $process = Start-Process -FilePath $exe -Wait -PassThru
    if ($process.ExitCode -ne 0) { throw "Installer exit code: $($process.ExitCode)" }
    if ([Windows.Forms.MessageBox]::Show('Did installation complete successfully? Confirm only if it did.', 'M3 Code', 'YesNo') -eq 'Yes') {
        $manifest | ConvertTo-Json | Set-Content $statePath -Encoding UTF8
    }
} catch {
    [void][Windows.Forms.MessageBox]::Show($_.Exception.Message, 'M3 Code updater error')
} finally {
    if ($temp -and (Test-Path -LiteralPath $temp)) { Remove-Item -LiteralPath $temp -Recurse -Force }
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}
