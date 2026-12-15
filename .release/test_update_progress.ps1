param([string]$Case,[int]$WatchOwner,[string]$Download)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$updater=Join-Path $root 'ui/hotd-update.ps1'
if (![IO.File]::Exists($updater)) { $updater=Join-Path $root 'scarlet-update.ps1' }
. $updater

if ($Case) {
    $owner=[Diagnostics.Process]::GetProcessById($WatchOwner)
    try {
        $cancel=Join-Path $Case 'cancel.txt'
        if ($Download) {
            Receive-HotdUpdateArchive $Download (Join-Path $Case 'installer.zip') $owner $cancel
        } else {
            Invoke-HotdStagedBuild (Join-Path $Case 'test-setup.ps1') $Case $Case $true $Case $owner $cancel
        }
        exit 0
    } catch [OperationCanceledException] {
        exit 42
    } finally { $owner.Dispose() }
}

function Assert($Condition,[string]$Message) { if (!$Condition) { throw $Message } }
function Wait-For([scriptblock]$Check,[string]$Failure) {
    $age=[Diagnostics.Stopwatch]::StartNew()
    while ($age.Elapsed.TotalSeconds -lt 12) {
        if (& $Check) { return }
        Start-Sleep -Milliseconds 80
    }
    throw $Failure
}
function Start-TestWorker([string]$Fixture,[string]$Url) {
    $info=[Diagnostics.ProcessStartInfo]::new()
    $info.FileName=Get-HotdPowerShell
    $info.Arguments='-NoProfile -ExecutionPolicy Bypass -STA -File "{0}" -Case "{1}" -WatchOwner {2}' -f $PSCommandPath,$Fixture,$PID
    if ($Url) { $info.Arguments+=' -Download "'+$Url+'"' }
    $info.UseShellExecute=$false
    $info.CreateNoWindow=$true
    return [Diagnostics.Process]::Start($info)
}

$base=Join-Path ([IO.Path]::GetTempPath()) ('HOTD updater check '+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($base)

# Exercise the real process wait, with short timeouts in the timeout cases.
$handoffDir=Join-Path $base 'handoff'
[void][IO.Directory]::CreateDirectory($handoffDir)
$marker=Join-Path $handoffDir 'apply.txt'
$stopFile=Join-Path $handoffDir 'cancel.txt'
$self=[Diagnostics.Process]::GetCurrentProcess()
try {
    foreach($phase in 'did not confirm','still running','cancelled') {
        if($phase -eq 'still running'){[IO.File]::WriteAllText($marker,'apply')}
        if($phase -eq 'cancelled'){[IO.File]::WriteAllText($stopFile,'cancel')}
        $failure=''
        try { Wait-HotdLauncherExit $self $handoffDir 100 100 }
        catch { $failure=$_.Exception.Message }
        Assert ($failure -match $phase) "Wrong launcher outcome for $phase : $failure"
    }
} finally { $self.Dispose() }
[IO.File]::Delete($stopFile)
[IO.File]::Delete($marker)
$child=Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList '-NoProfile -Command "exit 0"' -WindowStyle Hidden -PassThru
try {
    Assert ($child.WaitForExit(15000)) 'Fixture did not exit'
    $cancelled=$false
    try { Wait-HotdLauncherExit $child $handoffDir }
    catch [OperationCanceledException] { $cancelled=$true }
    Assert $cancelled 'Unexpected exit must not authorize installation'
    [IO.File]::WriteAllText($marker,'apply')
    Wait-HotdLauncherExit $child $handoffDir
    [IO.File]::WriteAllText($stopFile,'cancel')
    $cancelled=$false
    try { Wait-HotdLauncherExit $child $handoffDir }
    catch [OperationCanceledException] { $cancelled=$true }
    Assert $cancelled 'Cancellation must override approval even after exit'
} finally { $child.Dispose() }
Write-Host 'PASS: launcher acknowledgement, exit, both timeout phases and cancellation.'


Add-Type -TypeDefinition @"
using System.IO;
using System.Threading;
public static class HotdUpdateTestLock {
    public static void ReleaseSoon(FileStream stream) {
        ThreadPool.QueueUserWorkItem(_ => { Thread.Sleep(600); stream.Dispose(); });
    }
}
"@
$status=Join-Path $base 'status.txt'
Set-HotdUpdateStatus $status 'Preparing'
$held=[IO.File]::Open($status,'Open','Read','Read')
try {
    [HotdUpdateTestLock]::ReleaseSoon($held)
    Set-HotdUpdateStatus $status 'Ready'
    Assert ((Read-HotdUpdateStatus $status) -eq 'Ready') 'A temporary lock lost the status update.'
} finally { $held.Dispose() }

$installed=Join-Path $base 'installed'
$staged=Join-Path $base 'staged'
$backup=Join-Path $base 'backup'
$locked=Join-Path $installed 'game.dll'
$settings=Join-Path $installed 'settings.json'
$paths=@('launcher.ps1','game.dll')
[void][IO.Directory]::CreateDirectory($installed)
[void][IO.Directory]::CreateDirectory($staged)
[IO.File]::WriteAllText($settings,'custom settings')
foreach ($name in $paths) {
    [IO.File]::WriteAllText((Join-Path $installed $name),'original')
    [IO.File]::WriteAllText((Join-Path $staged $name),'updated')
}
$held=[IO.File]::Open($locked,'Open','Read','Read')
try {
    $failure=$null
    try { Install-HotdManagedFiles $staged $installed $backup $paths }
    catch { $failure=$_.Exception.Message }
    Assert ($failure -and $failure.Contains($locked) -and $failure -match '0x80070020') 'A persistent lock did not report the path and sharing error.'
    foreach ($name in $paths) {
        Assert ([IO.File]::ReadAllText((Join-Path $installed $name)) -eq 'original') "Rollback did not preserve $name."
    }
} finally { $held.Dispose() }

[IO.File]::WriteAllText((Join-Path $staged 'launcher.ps1'),'updated')
$held=[IO.File]::Open($locked,'Open','Read','Read')
try {
    [HotdUpdateTestLock]::ReleaseSoon($held)
    Install-HotdManagedFiles $staged $installed $backup $paths
    foreach ($name in $paths) {
        Assert ([IO.File]::ReadAllText((Join-Path $installed $name)) -eq 'updated') "A temporary lock prevented updating $name."
        Assert ([IO.File]::ReadAllText((Join-Path $backup $name)) -eq 'original') "The backup of $name was lost."
    }
    Assert ([IO.File]::ReadAllText($settings) -eq 'custom settings') 'The update changed local settings.'
} finally { $held.Dispose() }
Write-Host 'PASS: temporary status and program file locks are retried, and persistent locks report the path and roll back.'

Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
foreach ($mode in 'Button','Close','Ready') {
    $fixture=Join-Path $base $mode
    [void][IO.Directory]::CreateDirectory($fixture)
    $status=Join-Path $fixture 'status.txt'
    Set-HotdUpdateStatus $status 'Verifying the installer...'
    Set-HotdUpdateStatus $status 'Installing build tools...'
    $ownerWindow=[Windows.Window]::new()
    $ownerWindow.Topmost=$true
    $ownerWindow.ShowActivated=$false
    $ownerWindow.Left=-10000; $ownerWindow.Top=-10000
    $ownerWindow.Show()
    $dialogCheck=${function:Show-HotdUpdateDialog}
    $observed=@{Error=$null;Shown=$false}
    $test=@{ Mode=$mode; Fixture=$fixture; Status=$status; Observed=$observed; SetStatus=${function:Set-HotdUpdateStatus} }
    $checkDialog={
        param($Parent,$Dialog)
        $localTest=$test
        $check=[Windows.Threading.DispatcherTimer]::new()
        $check.Interval=[TimeSpan]::FromMilliseconds(1000)
        $check.Add_Tick({
            $check.Stop()
            try {
                if ($Parent.Topmost -or $Dialog.Topmost) { throw 'An updater window stayed above other apps.' }
                $elements=$Dialog.Content.Children
                if ($elements[0].Text -ne 'Installing build tools...') { throw 'Live progress did not reach the dialog.' }
                if ($elements[2].Text -notlike 'Elapsed 00:00:0?') { throw 'Elapsed time did not reach the dialog.' }
                if ($localTest.Mode -eq 'Ready') {
                    & $localTest.SetStatus $localTest.Status 'Ready'
                } else {
                    if ($localTest.Mode -eq 'Close') { $Dialog.Close() }
                    else { $elements[3].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent)) }
                    if (![IO.File]::Exists((Join-Path $localTest.Fixture 'cancel.txt'))) { throw 'The dialog did not request cancellation.' }
                }
                $localTest.Observed.Shown=$true
            } catch { $localTest.Observed.Error=$_ }
            finally {
                if ($localTest.Mode -ne 'Ready' -or $localTest.Observed.Error) {
                    & $localTest.SetStatus $localTest.Status 'Cancelled'
                }
            }
        }.GetNewClosure())
        $check.Start()
        try { & $dialogCheck $Parent $Dialog }
        finally { $check.Stop() }
    }.GetNewClosure()
    try {
        $current=[Diagnostics.Process]::GetCurrentProcess()
        $signal=Show-HotdUpdateProgress $ownerWindow $current $fixture 'Updater test' $checkDialog ${function:Read-HotdUpdateStatus}
        if ($observed.Error) { throw $observed.Error }
        if ($mode -eq 'Ready') {
            Assert ($observed.Shown -and $signal.Install -and [IO.File]::Exists((Join-Path $fixture 'apply.txt'))) 'The installed launcher did not acknowledge the staged update.'
        } else {
            Assert ($observed.Shown -and $signal.CancelRequested -and $signal.Close -and !$signal.Install) 'Cancellation did not close the progress dialog normally.'
        }
    } finally { $current.Dispose(); $ownerWindow.Close() }
}
Write-Host 'PASS: progress and elapsed time are visible, both windows are unpinned and both Cancel and Close abort the update.'

$downloadWork=Join-Path $base 'download'
[void][IO.Directory]::CreateDirectory($downloadWork)
$server=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
$server.Start()
$client=$worker=$null
try {
    $accept=$server.AcceptTcpClientAsync()
    $worker=Start-TestWorker $downloadWork ("http://127.0.0.1:"+$server.LocalEndpoint.Port+'/installer.zip')
    Assert ($accept.Wait(10000)) 'The download worker did not connect.'
    $client=$accept.Result
    $stream=$client.GetStream()
    $response=[Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nContent-Length: 999999`r`nConnection: close`r`n`r`nx")
    $stream.Write($response,0,$response.Length)
    [IO.File]::WriteAllText((Join-Path $downloadWork 'cancel.txt'),'cancel')
    Assert ($worker.WaitForExit(8000) -and $worker.ExitCode -eq 42) 'A delayed download could not be cancelled promptly.'
} finally {
    if ($client) { $client.Dispose() }
    $server.Stop()
    if ($worker) { if (!$worker.HasExited) { $worker.Kill() }; $worker.Dispose() }
}
Write-Host 'PASS: the updater cancels a download that is still in progress.'

if (Get-Command Invoke-HotdStagedBuild -ErrorAction SilentlyContinue) {
    $setup=@'
param([string]$DumpPath,[string]$InstallDir,[switch]$StageUpdate,[switch]$OpenXR)
$ErrorActionPreference='Stop'
if (!$StageUpdate -or !$OpenXR -or $DumpPath -ne $InstallDir) { exit 19 }
$powerShell=Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell/v1.0/powershell.exe'
$child=Start-Process -FilePath $powerShell -ArgumentList '-NoProfile -Command "Start-Sleep -Seconds 90"' -WindowStyle Hidden -PassThru
[IO.File]::WriteAllText((Join-Path $InstallDir 'ids'),("$PID "+$child.Id))
Write-Output '+ C:/Tools/cmake.exe --build D:/Verify this/build-openxr --target hotd4 --parallel 1'
Write-Host '[16/115] Building C object example.obj'
Start-Sleep -Seconds 90
'@
    foreach ($mode in 'cancel-build','kill-worker') {
        $fixture=Join-Path $base $mode
        [void][IO.Directory]::CreateDirectory($fixture)
        [IO.File]::WriteAllText((Join-Path $fixture 'test-setup.ps1'),$setup)
        $worker=Start-TestWorker $fixture
        $children=@()
        try {
            $status=Join-Path $fixture 'status.txt'
            $ids=Join-Path $fixture 'ids'
            Wait-For { [IO.File]::Exists($ids) -and (Read-HotdUpdateStatus $status) -eq 'Compiling OpenXR (16/115)' } 'Live compiler progress did not appear.'
            $children=@([IO.File]::ReadAllText($ids).Split(' ') | ForEach-Object {[int]$_})
            if ($mode -eq 'kill-worker') { $worker.Kill() }
            else { [IO.File]::WriteAllText((Join-Path $fixture 'cancel.txt'),'cancel') }
            Assert ($worker.WaitForExit(8000)) 'The update worker did not stop.'
            if ($mode -eq 'cancel-build') { Assert ($worker.ExitCode -eq 42) 'The build did not report cancellation.' }
            Wait-For { !(Get-Process -Id $children -ErrorAction SilentlyContinue) } 'Setup or one of its children was left running.'
            Assert ([IO.File]::ReadAllText((Join-Path $fixture 'setup.log')) -match '\[16/115\]') 'A cancelled run lost its build output.'
        } finally {
            if (!$worker.HasExited) { $worker.Kill() }
            $worker.Dispose()
            foreach ($id in $children) { Stop-Process -Id $id -ErrorAction SilentlyContinue }
        }
    }
    Write-Host 'PASS: OpenXR progress appears during compilation, logs survive cancellation and the process tree stops on Cancel or worker termination.'
    $fixture=Join-Path $base 'successful-build'
    [void][IO.Directory]::CreateDirectory($fixture)
    $quickSetup=@'
param([string]$DumpPath,[string]$InstallDir,[switch]$StageUpdate,[switch]$OpenXR)
if (!$StageUpdate -or !$OpenXR -or $DumpPath -ne $InstallDir) { exit 19 }
[IO.File]::WriteAllText((Join-Path $InstallDir 'staged'), 'built')
Write-Host 'Build complete.'
'@
    [IO.File]::WriteAllText((Join-Path $fixture 'test-setup.ps1'),$quickSetup)
    $worker=Start-TestWorker $fixture
    try {
        Assert ($worker.WaitForExit(8000) -and $worker.ExitCode -eq 0) 'A successful staged build did not exit normally.'
        Assert ([IO.File]::Exists((Join-Path $fixture 'staged'))) 'Setup did not receive its original stage and OpenXR switches.'
        Assert ([IO.File]::ReadAllText((Join-Path $fixture 'setup.log')) -match 'Build complete') 'Completed build output was lost.'
    } finally {
        if (!$worker.HasExited) { $worker.Kill() }
        $worker.Dispose()
    }
    Write-Host 'PASS: successful builds finish normally with the original Setup arguments.'
}
