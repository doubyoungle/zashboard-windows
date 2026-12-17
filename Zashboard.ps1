# Run from PowerShell: .\Zashboard.ps1 [Install|Start|Stop|Check|Uninstall]
[CmdletBinding()]
param([ValidateSet('Install','Start','Stop','Check','Uninstall')][string]$Mode='Install')
$ErrorActionPreference='Stop'
$name='Zashboard'
$site=Join-Path $PSScriptRoot 'dist'
$url='http://127.0.0.1:8080/'
$icon=Join-Path $site 'favicon.ico'
function Sync-PanelShortcut {
    $link=Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) 'Zashboard.url'
    $marker='ManagedBy=Zashboard-Caddy-Local'
    if (Test-Path -LiteralPath $link) {
        $item=Get-Item -LiteralPath $link -Force
        if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            Write-Warning "Skipping unexpected desktop item: $link"
            return
        }
        # Adopt the original manually created shortcut as well.
        $lines=[IO.File]::ReadAllLines($link)
        if ($lines -notcontains $marker -and $lines -notcontains "URL=$url") {
            Write-Warning "Leaving unrelated shortcut unchanged: $link"
            return
        }
    }
    if ($Mode -eq 'Uninstall') {
        [IO.File]::Delete($link)
        return
    }
    $data=@('[InternetShortcut]',"URL=$url","IconFile=$icon",'IconIndex=0',$marker)
    $encoding=if ($icon -match '[^\x00-\x7F]') { [Text.Encoding]::Unicode } else { [Text.Encoding]::ASCII }
    [IO.File]::WriteAllLines($link,$data,$encoding)
    Write-Host "Desktop shortcut: $link"
}
$zip=Join-Path $PSScriptRoot 'dist.zip'
function Initialize-PanelArchive([string]$Path) {
    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        Write-Host "Using local archive: $Path"
        return
    }
    if (Test-Path -LiteralPath $Path) { throw "Expected a file at $Path" }

    # Keep incomplete downloads out of the local cache, even on interruption.
    $temp="$Path.$([guid]::NewGuid()).part"
    $ProgressPreference='SilentlyContinue'
    try {
        $release=Invoke-RestMethod -Uri 'https://api.github.com/repos/Zephyruso/zashboard/releases/latest' -TimeoutSec 30
        $assets=@($release.assets | Where-Object name -ceq 'dist.zip')
        if ($assets.Count -ne 1) { throw 'The latest release has no unique dist.zip asset.' }
        $asset=$assets[0]
        Write-Host "Downloading Zashboard $($release.tag_name) from GitHub Releases..."
        Invoke-WebRequest -UseBasicParsing -Uri $asset.browser_download_url -OutFile $temp -TimeoutSec 300
        if ((Get-Item -LiteralPath $temp).Length -ne $asset.size) { throw 'Download size mismatch.' }
        if ($asset.digest -like 'sha256:*' -and "sha256:$((Get-FileHash -LiteralPath $temp -Algorithm SHA256).Hash)" -ne $asset.digest) {
            throw 'Download SHA-256 mismatch.'
        }
        $archive=[IO.Compression.ZipFile]::OpenRead($temp)
        try {
            if (!$archive.GetEntry('dist/index.html') -or !$archive.GetEntry('dist/favicon.ico')) {
                throw 'Unexpected dist.zip layout.'
            }
        } finally { $archive.Dispose() }
        [IO.File]::Move($temp,$Path)
    } catch {
        throw "Could not fetch Zashboard: $($_.Exception.Message) Save dist.zip from https://github.com/Zephyruso/zashboard/releases/latest to $Path and retry Install."
    } finally {
        if (Test-Path -LiteralPath $temp) { [IO.File]::Delete($temp) }
    }
}
$exe=Join-Path $HOME 'scoop\apps\caddy\current\caddy.exe'
$arguments='file-server --listen 127.0.0.1:8080 --root "'+$site+'"'
$launcher=Join-Path $PSScriptRoot 'ZashboardLauncher.exe'
$launchArgs='"'+$exe+'" '+$arguments
# Windows GUI subsystem: no terminal is allocated for the launcher or Caddy.
# Wait for Caddy so Task Scheduler controls the lifetime of the whole job.
function New-PanelLauncher {
    $compiler=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
    $source=Join-Path $PSScriptRoot 'ZashboardLauncher.cs'
    $code=@'
using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
internal static class ZashboardLauncher {
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern IntPtr CreateJobObject(IntPtr attributes, string name);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool SetInformationJobObject(IntPtr job, int kind, byte[] data, int size);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    // Keep the only job handle open until Windows tears down this process.
    // Caddy inherits job membership, but not the non-inheritable handle.
    static bool BindLifetime() {
        IntPtr job = CreateJobObject(IntPtr.Zero, null);
        if (job == IntPtr.Zero) return false;
        // JOBOBJECT_EXTENDED_LIMIT_INFORMATION, BasicLimitInformation.LimitFlags
        byte[] limits = new byte[IntPtr.Size == 8 ? 144 : 112];
        BitConverter.GetBytes(0x2000).CopyTo(limits, 16); // KILL_ON_JOB_CLOSE
        return SetInformationJobObject(job, 9, limits, limits.Length)
            && AssignProcessToJobObject(job, Process.GetCurrentProcess().Handle);
    }
    static int Main(string[] args) {
        if (args.Length != 6 || args[1] != "file-server" ||
            args[2] != "--listen" || args[3] != "127.0.0.1:8080" ||
            args[4] != "--root" || !String.Equals(Path.GetFileName(args[0]),
                "caddy.exe", StringComparison.OrdinalIgnoreCase)) return 2;
        try {
            if (!BindLifetime()) return 3;
            var info = new ProcessStartInfo(args[0],
                "file-server --listen 127.0.0.1:8080 --root \"" + args[5] + "\"");
            info.UseShellExecute = false;
            info.CreateNoWindow = true;
            using (var child = Process.Start(info)) {
                child.WaitForExit();
                return child.ExitCode;
            }
        } catch (Exception) { return 1; }
    }
}
'@
    if ((Test-Path -LiteralPath $launcher -PathType Leaf) -and
        (Test-Path -LiteralPath $source -PathType Leaf) -and
        [IO.File]::ReadAllText($source) -ceq $code) { return }
    $build=Join-Path $PSScriptRoot ('build-'+[guid]::NewGuid())
    $null=[IO.Directory]::CreateDirectory($build)
    [IO.File]::WriteAllText("$build\ZashboardLauncher.cs",$code)
    & $compiler /nologo /target:winexe /optimize+ "/out:$build\ZashboardLauncher.exe" "$build\ZashboardLauncher.cs" | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'Launcher compilation failed.' }
    return $build
}
$sid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$tag="Zashboard local Caddy | $sid | $site"
$scheduler=New-Object -ComObject Schedule.Service
$scheduler.Connect()
$folder=$scheduler.GetFolder('\')
$task=$folder.GetTasks(1) | Where-Object Name -eq $name
if ($task) {
    $def=$task.Definition
    $action=$def.Actions.Item(1)
    $legacy=($action.Path -eq $exe -and $action.Arguments -eq $arguments)
    $silent=($action.Path -eq $launcher -and $action.Arguments -eq $launchArgs)
    if ($def.RegistrationInfo.Description -ne $tag -or $def.Actions.Count -ne 1 -or
        !($legacy -or $silent)) {
        throw 'Unrecognized task. No changes made.'
    }
} elseif ($Mode -notin 'Install','Uninstall') {
    if ($Mode -eq 'Stop') { return }
    throw 'Run Install first.'
}
function Get-PanelListeners {
    [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() |
        Where-Object Port -eq 8080
}
function Stop-PanelTask {
    if ($task.State -in 2,4) {
        $task.Stop(0)
        for ($i=0; $i -lt 50; $i++) {
            if ($folder.GetTask($name).State -notin 2,4 -and !(Get-PanelListeners)) { return }
            Start-Sleep -Milliseconds 200
        }
        throw 'Task did not stop.'
    }
}
if ($Mode -in 'Stop','Uninstall') {
    if ($task) { Stop-PanelTask }
    if ($Mode -eq 'Uninstall') {
        if ($task) { $folder.DeleteTask($name,0) }
        Sync-PanelShortcut
    }
    Write-Output "$Mode completed. Site files retained."
    return
}
if (!(Test-Path -LiteralPath $exe -PathType Leaf)) { throw "Missing $exe" }
function Test-PanelListener {
    $rows=@(Get-NetTCPConnection -State Listen | Where-Object LocalPort -eq 8080)
    if ($rows.Count -ne 1 -or $rows[0].LocalAddress -ne '127.0.0.1' -or $task.State -ne 4) {
        throw 'Unexpected TCP 8080 listener or task state. No process killed.'
    }
    $proc=Get-CimInstance Win32_Process -Filter "ProcessId=$($rows[0].OwningProcess)"
    if ($proc.Name -ne 'caddy.exe' -or !$proc.CommandLine.EndsWith($arguments) -or
        (Get-FileHash -LiteralPath $proc.ExecutablePath).Hash -ne (Get-FileHash -LiteralPath $exe).Hash) {
        throw 'TCP 8080 is not served by the expected Caddy command.'
    }
    $proc
}
if (Get-PanelListeners) { $null=Test-PanelListener }
if ($Mode -eq 'Install') {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    Initialize-PanelArchive $zip
    $hash=(Get-FileHash -LiteralPath $zip).Hash
    $stamp=Join-Path $PSScriptRoot '.dist.sha256'
    $fresh=!(Test-Path -LiteralPath "$site\index.html") -or !(Test-Path -LiteralPath $icon -PathType Leaf) -or
        !(Test-Path -LiteralPath $stamp) -or
        (Get-Content -LiteralPath $stamp -Raw).Trim() -ne $hash
    if ($fresh) {
        $stage=Join-Path $PSScriptRoot ('.stage-'+[guid]::NewGuid())
        [IO.Compression.ZipFile]::ExtractToDirectory($zip,$stage)
        if (!(Test-Path -LiteralPath "$stage\dist\favicon.ico" -PathType Leaf) -or
            [IO.File]::ReadAllText("$stage\dist\index.html") -notmatch '<title>zashboard</title>') {
            throw 'Invalid Zashboard archive.'
        }
    }
    $build=New-PanelLauncher
    $def=$scheduler.NewTask(0)
    $def.RegistrationInfo.Description=$tag
    $def.Principal.UserId=$sid
    $def.Principal.LogonType=3 # InteractiveToken
    $def.Principal.RunLevel=0 # LeastPrivilege
    $trigger=$def.Triggers.Create(9) # Logon
    $trigger.UserId=$sid
    $trigger.Enabled=$true
    $def.Settings.ExecutionTimeLimit='PT0S'
    $def.Settings.MultipleInstances=2 # IgnoreNew
    $def.Settings.DisallowStartIfOnBatteries=$false
    $def.Settings.StopIfGoingOnBatteries=$false
    $action=$def.Actions.Create(0)
    $action.Path=$launcher
    $action.Arguments=$launchArgs
    $action.WorkingDirectory=$PSScriptRoot
    $flags=2 # create only
    if ($task) { Stop-PanelTask; $flags=4 }
    if (Get-PanelListeners) { throw 'TCP 8080 busy. No process killed.' }
    if ($build) {
        Move-Item -LiteralPath "$build\ZashboardLauncher.exe" -Destination $launcher -Force
        Move-Item -LiteralPath "$build\ZashboardLauncher.cs" -Destination "$PSScriptRoot\ZashboardLauncher.cs" -Force
        [IO.Directory]::Delete($build)
    }
    if ($fresh) {
        if (Test-Path -LiteralPath $site) {
            [IO.Directory]::Move($site,($site+'.backup-'+[guid]::NewGuid()))
        }
        [IO.Directory]::Move("$stage\dist",$site)
        if (!(Get-ChildItem -LiteralPath $stage -Force)) { [IO.Directory]::Delete($stage) }
        [IO.File]::WriteAllText($stamp,$hash)
    }
    $task=$folder.RegisterTaskDefinition($name,$def,$flags,$sid,$null,3)
}
if ($Mode -ne 'Check' -and $task.State -notin 2,4) {
    $null=$task.Run($null)
    for ($i=0; $i -lt 60; $i++) {
        if ((Get-PanelListeners) -and $folder.GetTask($name).State -eq 4) { break }
        Start-Sleep -Milliseconds 200
    }
}
$task=$folder.GetTask($name)
$def=$task.Definition
$trigger=$def.Triggers.Item(1)
function Resolve-PanelSid([string]$account) {
    if ($account -like 'S-1-*') { return $account }
    ([Security.Principal.NTAccount]$account).Translate([Security.Principal.SecurityIdentifier]).Value
}
if (!$task.Enabled -or $def.Triggers.Count -ne 1 -or !$trigger.Enabled -or $trigger.Type -ne 9 -or
    (Resolve-PanelSid $trigger.UserId) -ne $sid -or (Resolve-PanelSid $def.Principal.UserId) -ne $sid -or
    $def.Principal.RunLevel -ne 0 -or $def.Principal.LogonType -ne 3 -or
    $def.Settings.ExecutionTimeLimit -ne 'PT0S' -or $def.Settings.MultipleInstances -ne 2) {
    throw 'Task settings check failed.'
}
$processInfo=Test-PanelListener
if ($def.Actions.Item(1).Path -eq $launcher) {
    $parent=Get-Process -Id $processInfo.ParentProcessId
    $child=Get-Process -Id $processInfo.ProcessId
    if ($parent.Path -ne $launcher -or $parent.MainWindowHandle -ne 0 -or $child.MainWindowHandle -ne 0) {
        throw 'Unexpected Caddy launcher or visible application window.'
    }
}
Add-Type -AssemblyName System.Net.Http
$handler=New-Object Net.Http.HttpClientHandler
$handler.UseProxy=$false
$handler.AllowAutoRedirect=$false
$client=[Net.Http.HttpClient]::new($handler)
try {
    $response=$client.GetAsync($url).GetAwaiter().GetResult()
    $html=$response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
    if ([int]$response.StatusCode -ne 200 -or $html -notmatch '<title>zashboard</title>' -or
        $html -cne [IO.File]::ReadAllText("$site\index.html")) { throw 'Page verification failed.' }
    if ($Mode -eq 'Install') { Sync-PanelShortcut }
    [pscustomobject]@{URL=$url; HTTP=200; Task=$task.Path; Logon=$trigger.UserId
        Process=$processInfo.ExecutablePath; PID=$processInfo.ProcessId; Root=$site}
} finally { $client.Dispose() }
