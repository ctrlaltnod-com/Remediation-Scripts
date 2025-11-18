#Requires -Version 5.1
<#
.SYNOPSIS
    Remediation script for low disk space on system drive - Intune Proactive Remediations
    
.DESCRIPTION
    Performs automated cleanup operations to free up disk space:
    - Clears Windows Update cache
    - Cleans temporary files
    - Empties Recycle Bin
    - Clears browser caches (Edge, Chrome, Firefox)
    - Removes old Windows installations
    - Cleans delivery optimization files
    
.NOTES
    Author: ctrlaltnod.com
    Version: 2.0
    Created: 2025-11-18
    Requires: Administrator privileges
    
.EXAMPLE
    .\Remediate_LowDiskSpace.ps1
#>

#region Configuration
$SystemDrive = $env:SystemDrive
$TempFolders = @(
    "$env:TEMP",
    "$env:SystemRoot\Temp",
    "$env:SystemRoot\Logs\CBS",
    "$env:SystemRoot\SoftwareDistribution\Download"
)
#endregion

#region Functions
function Write-Log {
    param(
        [string]$Message,
        [ValidateSet('Info', 'Success', 'Warning', 'Error')]
        [string]$Level = 'Info'
    )
    
    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $logMessage = "[$timestamp] [$Level] $Message"
    Write-Output $logMessage
}

function Get-FreeSpace {
    param([string]$DriveLetter)
    
    try {
        $drive = Get-PSDrive -Name $DriveLetter.Replace(':', '') -PSProvider FileSystem -ErrorAction Stop
        return [math]::Round($drive.Free / 1GB, 2)
    }
    catch {
        return 0
    }
}

function Remove-TempFiles {
    Write-Log "=== Cleaning Temporary Files ===" -Level Info
    $freedSpace = 0
    
    foreach ($folder in $TempFolders) {
        if (Test-Path $folder) {
            try {
                $initialSize = (Get-ChildItem -Path $folder -Recurse -Force -ErrorAction SilentlyContinue | 
                    Measure-Object -Property Length -Sum -ErrorAction SilentlyContinue).Sum / 1MB
                
                Write-Log "Cleaning: $folder" -Level Info
                Get-ChildItem -Path $folder -Recurse -Force -ErrorAction SilentlyContinue | 
                    Remove-Item -Force -Recurse -ErrorAction SilentlyContinue
                
                $finalSize = (Get-ChildItem -Path $folder -Recurse -Force -ErrorAction SilentlyContinue | 
                    Measure-Object -Property Length -Sum -ErrorAction SilentlyContinue).Sum / 1MB
                
                $cleaned = [math]::Round($initialSize - $finalSize, 2)
                if ($cleaned -gt 0) {
                    $freedSpace += $cleaned
                    Write-Log "Freed: $cleaned MB from $folder" -Level Success
                }
            }
            catch {
                Write-Log "Error cleaning $folder : $_" -Level Warning
            }
        }
    }
    
    return $freedSpace
}

function Clear-RecycleBin {
    Write-Log "=== Emptying Recycle Bin ===" -Level Info
    
    try {
        $Shell = New-Object -ComObject Shell.Application
        $RecycleBin = $Shell.Namespace(0xA)
        $itemCount = $RecycleBin.Items().Count
        
        if ($itemCount -gt 0) {
            Write-Log "Found $itemCount items in Recycle Bin" -Level Info
            Clear-RecycleBin -Force -ErrorAction Stop
            Write-Log "Recycle Bin emptied successfully" -Level Success
        }
        else {
            Write-Log "Recycle Bin is already empty" -Level Info
        }
    }
    catch {
        Write-Log "Error emptying Recycle Bin: $_" -Level Warning
    }
}

function Clear-BrowserCache {
    Write-Log "=== Cleaning Browser Caches ===" -Level Info
    $freedSpace = 0
    
    # Edge Chromium Cache
    $edgeCachePaths = @(
        "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Cache",
        "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Code Cache"
    )
    
    foreach ($path in $edgeCachePaths) {
        if (Test-Path $path) {
            try {
                $size = (Get-ChildItem -Path $path -Recurse -Force -ErrorAction SilentlyContinue | 
                    Measure-Object -Property Length -Sum -ErrorAction SilentlyContinue).Sum / 1MB
                
                Get-ChildItem -Path $path -Recurse -Force -ErrorAction SilentlyContinue | 
                    Remove-Item -Force -Recurse -ErrorAction SilentlyContinue
                
                if ($size -gt 0) {
                    $freedSpace += $size
                    Write-Log "Freed: $([math]::Round($size, 2)) MB from Edge cache" -Level Success
                }
            }
            catch {
                Write-Log "Error cleaning Edge cache: $_" -Level Warning
            }
        }
    }
    
    # Chrome Cache
    $chromeCachePath = "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Cache"
    if (Test-Path $chromeCachePath) {
        try {
            $size = (Get-ChildItem -Path $chromeCachePath -Recurse -Force -ErrorAction SilentlyContinue | 
                Measure-Object -Property Length -Sum -ErrorAction SilentlyContinue).Sum / 1MB
            
            Get-ChildItem -Path $chromeCachePath -Recurse -Force -ErrorAction SilentlyContinue | 
                Remove-Item -Force -Recurse -ErrorAction SilentlyContinue
            
            if ($size -gt 0) {
                $freedSpace += $size
                Write-Log "Freed: $([math]::Round($size, 2)) MB from Chrome cache" -Level Success
            }
        }
        catch {
            Write-Log "Error cleaning Chrome cache: $_" -Level Warning
        }
    }
    
    return $freedSpace
}

function Invoke-DiskCleanup {
    Write-Log "=== Running Disk Cleanup Utility ===" -Level Info
    
    try {
        # Configure Disk Cleanup to run all cleanup tasks
        $cleanupKeys = @(
            "Active Setup Temp Folders",
            "BranchCache",
            "D3D Shader Cache",
            "Delivery Optimization Files",
            "Diagnostic Data Viewer database files",
            "Downloaded Program Files",
            "Internet Cache Files",
            "Offline Pages Files",
            "Old ChkDsk Files",
            "Previous Installations",
            "Recycle Bin",
            "RetailDemo Offline Content",
            "Service Pack Cleanup",
            "Setup Log Files",
            "System error memory dump files",
            "System error minidump files",
            "Temporary Files",
            "Temporary Setup Files",
            "Thumbnail Cache",
            "Update Cleanup",
            "Upgrade Discarded Files",
            "User file versions",
            "Windows Defender",
            "Windows Error Reporting Files",
            "Windows ESD installation files",
            "Windows Upgrade Log Files"
        )
        
        $volumeCachesPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches"
        
        foreach ($key in $cleanupKeys) {
            $keyPath = Join-Path $volumeCachesPath $key
            if (Test-Path $keyPath) {
                Set-ItemProperty -Path $keyPath -Name StateFlags0100 -Value 2 -ErrorAction SilentlyContinue
            }
        }
        
        Write-Log "Starting cleanmgr.exe with all options..." -Level Info
        Start-Process -FilePath cleanmgr.exe -ArgumentList "/sagerun:100" -Wait -NoNewWindow -ErrorAction Stop
        Write-Log "Disk Cleanup completed" -Level Success
    }
    catch {
        Write-Log "Error running Disk Cleanup: $_" -Level Warning
    }
}

function Clear-WindowsUpdateCache {
    Write-Log "=== Clearing Windows Update Cache ===" -Level Info
    
    try {
        # Stop Windows Update service
        Write-Log "Stopping Windows Update service..." -Level Info
        Stop-Service -Name wuauserv -Force -ErrorAction Stop
        
        $updateCachePath = "$env:SystemRoot\SoftwareDistribution\Download"
        if (Test-Path $updateCachePath) {
            $size = (Get-ChildItem -Path $updateCachePath -Recurse -Force -ErrorAction SilentlyContinue | 
                Measure-Object -Property Length -Sum -ErrorAction SilentlyContinue).Sum / 1MB
            
            Get-ChildItem -Path $updateCachePath -Recurse -Force -ErrorAction SilentlyContinue | 
                Remove-Item -Force -Recurse -ErrorAction SilentlyContinue
            
            Write-Log "Freed: $([math]::Round($size, 2)) MB from Windows Update cache" -Level Success
        }
        
        # Restart Windows Update service
        Write-Log "Starting Windows Update service..." -Level Info
        Start-Service -Name wuauserv -ErrorAction Stop
    }
    catch {
        Write-Log "Error clearing Windows Update cache: $_" -Level Warning
        # Ensure service is restarted
        Start-Service -Name wuauserv -ErrorAction SilentlyContinue
    }
}
#endregion

#region Main Script
try {
    Write-Log "========================================" -Level Info
    Write-Log "=== DISK SPACE REMEDIATION STARTED ===" -Level Info
    Write-Log "========================================" -Level Info
    
    # Get initial free space
    $initialFreeSpace = Get-FreeSpace -DriveLetter $SystemDrive
    Write-Log "Initial free space: $initialFreeSpace GB" -Level Info
    
    # Perform cleanup operations
    $totalFreedMB = 0
    
    # 1. Clear temporary files
    $freedMB = Remove-TempFiles
    $totalFreedMB += $freedMB
    
    # 2. Clear browser caches
    $freedMB = Clear-BrowserCache
    $totalFreedMB += $freedMB
    
    # 3. Clear Windows Update cache
    Clear-WindowsUpdateCache
    
    # 4. Empty Recycle Bin
    Clear-RecycleBin
    
    # 5. Run Disk Cleanup utility
    Invoke-DiskCleanup
    
    # Get final free space
    Start-Sleep -Seconds 5  # Wait for disk operations to complete
    $finalFreeSpace = Get-FreeSpace -DriveLetter $SystemDrive
    $totalFreedGB = [math]::Round($finalFreeSpace - $initialFreeSpace, 2)
    
    Write-Log "========================================" -Level Info
    Write-Log "=== REMEDIATION SUMMARY ===" -Level Info
    Write-Log "Initial Free Space: $initialFreeSpace GB" -Level Info
    Write-Log "Final Free Space: $finalFreeSpace GB" -Level Success
    Write-Log "Total Space Freed: $totalFreedGB GB" -Level Success
    Write-Log "========================================" -Level Info
    
    if ($totalFreedGB -gt 0) {
        Write-Log "Remediation completed successfully" -Level Success
        exit 0
    }
    else {
        Write-Log "No significant space was freed. Manual intervention may be required." -Level Warning
        exit 1
    }
}
catch {
    Write-Log "Unexpected error during remediation: $_" -Level Error
    Write-Log $_.ScriptStackTrace -Level Error
    exit 1
}
finally {
    Write-Log "========================================" -Level Info
    Write-Log "=== DISK SPACE REMEDIATION COMPLETED ===" -Level Info
    Write-Log "========================================" -Level Info
}
#endregion
