$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../tools/setup_paths.ps1')
function Assert($Condition,$Message){if(!$Condition){throw $Message}}
$previous=$env:LOCALAPPDATA
$sandbox=Join-Path ([IO.Path]::GetTempPath()) ('HOTD Setup paths '+[char]0xe5+' '+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($sandbox)
$env:LOCALAPPDATA=$sandbox
try {
 $dump=Join-Path $sandbox 'My dump';$install=Join-Path $sandbox 'Existing install'
 [void][IO.Directory]::CreateDirectory($dump);[void][IO.Directory]::CreateDirectory($install)
 foreach($edition in 'Normal','Special','EX'){
  Assert ((Read-BuilderPathHistory $edition).Count -eq 0) 'Missing history did not use defaults'
  Save-BuilderPathHistory $edition $dump ($install+' '+$edition)
  $loaded=Read-BuilderPathHistory $edition
  Assert ($loaded.DumpPath -ceq $dump -and $loaded.InstallDir -ceq ($install+' '+$edition)) 'Folder history roundtrip failed'
 }
 Save-BuilderPathHistory Special $dump (Join-Path $sandbox 'Special updated')
 Assert ((Read-BuilderPathHistory Normal).InstallDir -ceq ($install+' Normal')) 'Edition histories leaked'
 Assert ((Read-BuilderPathHistory Special).InstallDir -like '*Special updated') 'Atomic overwrite failed'
 [IO.File]::WriteAllText((Get-BuilderPathHistoryFile EX),'{broken')
 Assert ((Read-BuilderPathHistory EX).Count -eq 0) 'Corrupt history was not ignored'
 [IO.File]::WriteAllText((Get-BuilderPathHistoryFile EX),(@{Format=1;Edition='Normal';DumpPath=$dump;InstallDir=$install}|ConvertTo-Json))
 Assert ((Read-BuilderPathHistory EX).Count -eq 0) 'Wrong-edition history was accepted'
 [IO.File]::WriteAllText((Get-BuilderPathHistoryFile EX),(@{Format=1;Edition='EX';DumpPath='relative';InstallDir='relative'}|ConvertTo-Json))
 Assert ((Read-BuilderPathHistory EX).Count -eq 0) 'Relative history paths were accepted'
 'PASS defaults, spaces/Unicode, atomic overwrite, separate editions, corrupt/wrong-edition/relative history rejection'

 . (Join-Path $PSScriptRoot '../tools/setup_support.ps1')
 $standard=Get-BuilderStorage $install $false $false ''
 Assert ($standard.Base -eq (Join-Path $sandbox 'HOTDEX-Builder')) 'Standard cache changed'
 $local=Get-BuilderStorage $install $false $true ''
 Assert ($local.Base -eq (Join-Path $install 'HOTDEX-Builder')) 'Portable tools escaped the game'
 [IO.File]::WriteAllText((Join-Path $install 'portable.flag'),'1')
 $stage=Join-Path $install '.hotd-update-abc1234567\install'
 Assert ((Get-BuilderStorage $stage $true $false '').Base -eq $local.Base) 'Legacy portable update'
 Save-BuilderStorage $local
 Save-BuilderStorage (Get-BuilderStorage $install $false $true 'Shared')
 $moved=Join-Path $sandbox 'Moved library\My game'
 [void][IO.Directory]::CreateDirectory($moved)
 foreach($file in $local.Record,(Join-Path $install 'portable.flag')){
  [IO.File]::Copy($file,(Join-Path $moved (Split-Path $file -Leaf)))
 }
 $after=Get-BuilderStorage (Join-Path $moved '.hotd-update-0123456789\install') $true $false ''
 Assert ($after.Base -eq (Join-Path $sandbox 'Moved library\HOTD4-Builder')) 'Shared update followed an old or temporary location'
 $dialog=New-BuilderPathDialog EX $dump $moved
 try {
  Assert ($dialog.Portable.Checked -and $dialog.Shared.Checked -and $dialog.Status.Text.Contains($after.Base)) 'Setup did not restore Shared Portable'
  $dialog.Shared.Checked=$false
  Assert ($dialog.Status.Text.Contains((Join-Path $moved 'HOTDEX-Builder'))) 'Local preview is stale'
 } finally {$dialog.Form.Dispose()}
 [IO.File]::WriteAllText($after.Record,'..\untrusted')
 $failed=$false
 try {Get-BuilderStorage $moved $false $false ''} catch {$failed=$true}
 Assert $failed 'Invalid cache selector was accepted'
 'PASS Standard, Portable, Shared Portable, relocation, updater staging and invalid choice rejection'

 # Exercise the actual WinForms controls and Browse event handlers. Only the
 # OS folder picker is substituted so this test can run unattended on CI.
 function Select-BuilderSetupFolder([string]$Description,[string]$SelectedPath){$dump}
 $ui=New-BuilderPathDialog EX '' $install
 try {
  $ui.Form.StartPosition='Manual';$ui.Form.Location=[Drawing.Point]::new(-20000,-20000);$ui.Form.ShowInTaskbar=$false
  $ui.Form.Show();[Windows.Forms.Application]::DoEvents()
  $ui.Continue.PerformClick()
  Assert ($ui.Form.DialogResult -ne 'OK' -and $ui.Status.Text -like '*existing extracted*') 'Missing dump was accepted'
  $ui.DumpPathBrowse.PerformClick();Assert ($ui.DumpPath.Text -ceq $dump) 'Dump Browse did not update the editor'
  $ui.InstallDirBrowse.PerformClick();Assert ($ui.InstallDir.Text -ceq $dump) 'Install Browse did not update the editor'
  $ui.InstallDir.Text=Join-Path $sandbox 'A new installation'
  foreach($control in $ui.Form.Controls){Assert ($control.Bottom -le $ui.Form.ClientSize.Height -and $control.Right -le $ui.Form.ClientSize.Width) 'A Setup control is clipped'}
  $ui.Continue.PerformClick();Assert ($ui.Form.DialogResult -eq 'OK') 'Valid edited folders were rejected'
 } finally {$ui.Form.Dispose()}
 'PASS real Setup dialog editors/Browse, invalid-input feedback, new installation path, control bounds and Continue'
 Assert ([IO.File]::ReadAllText((Get-BuilderPathHistoryFile EX)) -like '*relative*') 'Selecting paths unexpectedly saved history before installation'
 'PASS folder selection alone does not overwrite last successful history'
 Save-BuilderPathHistory EX $dump $install
 $script:dialogResult=[Windows.Forms.DialogResult]::OK
 function New-BuilderPathDialog([string]$Edition,[string]$DumpPath,[string]$InstallDir){
  $form=[pscustomobject]@{}
  $form | Add-Member ScriptMethod ShowDialog {return $script:dialogResult}
  $form | Add-Member ScriptMethod Dispose {}
  return @{Form=$form;DumpPath=@{Text=$DumpPath};InstallDir=@{Text=$InstallDir}}
 }
 $selected=Select-BuilderSetupPaths EX (Join-Path $sandbox 'Default install') ''
 Assert ($selected.DumpPath -ceq $dump -and $selected.InstallDir -ceq $install) 'Saved folders did not prefill manual Setup'
 $explicit=Join-Path $sandbox 'Explicit output'
 $selected=Select-BuilderSetupPaths EX (Join-Path $sandbox 'Default install') $explicit
 Assert ($selected.InstallDir -ceq $explicit) 'Explicit installation path lost precedence'
 $script:dialogResult=[Windows.Forms.DialogResult]::Cancel
 $selected=Select-BuilderSetupPaths EX $explicit ''
 Assert ($null -eq $selected) 'Cancel was not propagated'
 Assert ((Read-BuilderPathHistory EX).InstallDir -ceq $install) 'Cancelled/edited dialog overwrote successful history'
 'PASS remembered prefill, explicit installation override and cancellation without saving'
} finally {$env:LOCALAPPDATA=$previous}
