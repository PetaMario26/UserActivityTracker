$filename = Read-Host "Enter the filename.txt for general history (history.txt)"
$interval = Read-Host "Time interval in ms for update (recommended 1000-5000)"
$ignoredProcesses = @("svchost", "conhost", "lsass", "services", "explorer")
$browsers = @("chrome", "firefox", "msedge")
$currentUser = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
Write-Host "User: $currentUser"
Write-Host "Monitored browsers: $browsers"
$detailedLogging = 1

if (Test-Path $filename) {
    Write-Host "The file $filename already exists. New data will be appended."
} else {
    Write-Host "Creating file $filename..."
    New-Item -Path $filename -ItemType File | Out-Null
}

function Get-UserApplications {
    Get-Process | Where-Object {
        $_.MainWindowTitle -ne "" -and
        -not $ignoredProcesses.Contains($_.Name) -and
        $_.SessionId -eq (Get-Process -Id $PID).SessionId
    } | Select-Object -Property Name, Id, StartTime
}

function Get-ExplorerPaths {
    $shell = New-Object -ComObject Shell.Application
    $paths = @()

    foreach ($window in $shell.Windows()) {
        if ($window.Name -eq "File Explorer" -or $window.Name -eq "Windows Explorer") {
            $folder = $window.Document.Folder
            if ($folder) {
                $paths += $folder.Self.Path
            }
        }
    }

    return $paths
}

Write-Host "Monitoring applications, directories and web URLs. Press Ctrl+C to stop."
$appHistory = @{}
$lastPaths = @{}
while ($true) {
    $currentApps = @{}
    $activeProcesses = Get-UserApplications

    foreach ($app in $activeProcesses) {
        $currentApps[$app.Id] = $app
    }

    $newApps = $currentApps.Keys | Where-Object { -not $appHistory.ContainsKey($_) }
    if ($newApps.Count -gt 0) {
        foreach ($id in $newApps) {
            $app = $currentApps[$id]
            $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
            $line = if ($detailedLogging) {
                "[$timestamp] Application opened: $($app.Name) (ID: $($app.Id), StartTime: $($app.StartTime))"
            } else {
                "[$timestamp] Application opened: $($app.Name) (ID: $($app.Id))"
            }
            Write-Host $line
            Add-Content -Path $filename -Value $line
        }
    }

    $closedApps = $appHistory.Keys | Where-Object { -not $currentApps.ContainsKey($_) }
    if ($closedApps.Count -gt 0) {
        foreach ($id in $closedApps) {
            $app = $appHistory[$id]
            $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
            $line = "[$timestamp] Application closed: $($app.Name) (ID: $($app.Id))"
            Write-Host $line
            Add-Content -Path $filename -Value $line
        }
    }

    $currentPaths = Get-ExplorerPaths

    foreach ($path in $currentPaths) {
        if (-not ($lastPaths -contains $path)) {
            $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
            $line = "[$timestamp] Directory accessed: $path"

            Write-Host $line
            Add-Content -Path $filename -Value $line

            if (Test-Path $path) {
                $contents = Get-ChildItem -Path $path
                foreach ($item in $contents) {
                    if ($item.PSIsContainer) {
                        $itemDetails = "- $($item.Name) (Folder)"
                    } else {
                        $itemDetails = "- $($item.Name) (File, $($item.Length) bytes)"
                    }
                    Write-Host $itemDetails
                    Add-Content -Path $filename -Value $itemDetails
                }
            }
        }
    }

    foreach ($browser in $browsers) {
        $processes = Get-Process -Name $browser -ErrorAction SilentlyContinue
        if ($processes) {
            foreach ($process in $processes) {
                try {
                    $windowTitle = $process.MainWindowTitle
                    if ($windowTitle -and $windowTitle -ne "New Tab" -and $windowTitle -ne "") {
                        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
                        $line = "[$timestamp] ${browser}: $windowTitle"
                        Write-Host $line
                        Add-Content -Path $filename -Value $line
                    }
                } catch {
                }
            }
        }
    }

    $lastPaths = $currentPaths
    $appHistory = $currentApps

    Start-Sleep -Milliseconds $interval
}
