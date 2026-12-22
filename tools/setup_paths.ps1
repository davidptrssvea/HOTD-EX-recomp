function Get-BuilderPathHistoryFile([ValidateSet('Normal','Special','EX')][string]$Edition) {
    Join-Path (Join-Path $env:LOCALAPPDATA 'HOTD-Setup') ($Edition+'.json')
}

function Read-BuilderPathHistory([string]$Edition) {
    try {
        $file=Get-BuilderPathHistoryFile $Edition
        if(![IO.File]::Exists($file)){return @{}}
        $data=[IO.File]::ReadAllText($file) | ConvertFrom-Json
        if($data.Format -ne 1 -or $data.Edition -cne $Edition){return @{}}
        $result=@{}
        foreach($key in 'DumpPath','InstallDir') {
            if($data.$key -is [string] -and [IO.Path]::IsPathRooted($data.$key)) {
                $result[$key]=[IO.Path]::GetFullPath($data.$key)
            }
        }
        return $result
    } catch { return @{} }
}

function Save-BuilderPathHistory([string]$Edition,[string]$DumpPath,[string]$InstallDir) {
    $temporary=$null;$backup=$null
    try {
        $file=Get-BuilderPathHistoryFile $Edition
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
        $temporary=$file+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
        $data=@{Format=1;Edition=$Edition;DumpPath=[IO.Path]::GetFullPath($DumpPath);InstallDir=[IO.Path]::GetFullPath($InstallDir)}
        [IO.File]::WriteAllText($temporary,($data | ConvertTo-Json))
        if([IO.File]::Exists($file)){$backup=$temporary+'.previous';[IO.File]::Replace($temporary,$file,$backup)}
        else{[IO.File]::Move($temporary,$file)}
    } catch { Write-Warning "Installation succeeded, but Setup could not remember the selected folders: $($_.Exception.Message)" }
    finally {foreach($owned in @($temporary,$backup)){if($owned -and [IO.File]::Exists($owned)){try{[IO.File]::Delete($owned)}catch{Write-Verbose 'Setup history temporary file could not be removed.'}}}}
}

function Select-BuilderSetupFolder([string]$Description,[string]$SelectedPath) {
    $picker=[Windows.Forms.FolderBrowserDialog]::new()
    try {
        $picker.Description=$Description;$picker.ShowNewFolderButton=$true
        if($SelectedPath -and [IO.Directory]::Exists($SelectedPath)){$picker.SelectedPath=$SelectedPath}
        if($picker.ShowDialog() -eq [Windows.Forms.DialogResult]::OK){return $picker.SelectedPath}
    } finally {$picker.Dispose()}
}

function New-BuilderPathDialog([string]$Edition,[string]$DumpPath,[string]$InstallDir) {
    Add-Type -AssemblyName System.Windows.Forms,System.Drawing
    $form=[Windows.Forms.Form]::new()
    $title=switch($Edition){Normal{'HOTD4'} Special{'HOTD4 Special'} EX{'HOTD EX'} Scarlet{'Scarlet Dawn'}}
    $form.Text="$title Setup - folders";$form.StartPosition='CenterScreen'
    $form.ClientSize=[Drawing.Size]::new(690,394);$form.MinimumSize=[Drawing.Size]::new(658,433)
    $form.AutoScaleMode='Dpi';$form.Font=[Drawing.Font]::new('Segoe UI',10)
    $intro=[Windows.Forms.Label]::new();$intro.Text=">>>  $title   /   SETUP"
    $form.BackColor=[Drawing.ColorTranslator]::FromHtml('#101114')
    $form.ForeColor=[Drawing.Color]::WhiteSmoke
    $accent=[Drawing.ColorTranslator]::FromHtml(@{Normal='#69E4BD';Special='#FFB14F';EX='#FF82BB';Scarlet='#FF695D'}[$Edition])
    $intro.Font=[Drawing.Font]::new('Segoe UI',14,[Drawing.FontStyle]::Bold)
    $intro.ForeColor=$accent
    $intro.SetBounds(18,16,650,28);$intro.Anchor='Top,Left,Right';$form.Controls.Add($intro)
    $controls=@{Form=$form}
    $browseFolder=${function:Select-BuilderSetupFolder}
    $row=0
    foreach($key in 'DumpPath','InstallDir') {
        $y=72+$row*72
        $label=[Windows.Forms.Label]::new();$label.Text=if($key -eq 'DumpPath'){'01    Extracted arcade dump   /   Drop a folder or browse'}else{'02    Installation folder'}
        $label.SetBounds(18,$y,640,23);$label.Anchor='Top,Left,Right';$form.Controls.Add($label)
        $text=[Windows.Forms.TextBox]::new();$text.Text=if($key -eq 'DumpPath'){$DumpPath}else{$InstallDir}
        $text.BackColor=[Drawing.ColorTranslator]::FromHtml('#25272E')
        $text.ForeColor=$form.ForeColor
        $text.AllowDrop=$true
        $text.Add_DragEnter({param($sender,$eventArgs)
            if($eventArgs.Data.GetDataPresent('FileDrop')){$eventArgs.Effect='Copy'}
        })
        $text.Add_DragDrop({param($sender,$eventArgs)
            $paths=$eventArgs.Data.GetData('FileDrop')
            if($paths.Count -eq 1 -and [IO.Directory]::Exists($paths[0])){$sender.Text=$paths[0]}
        })
        $text.SetBounds(18,($y+25),544,27);$text.Anchor='Top,Left,Right';$form.Controls.Add($text);$controls[$key]=$text
        $button=[Windows.Forms.Button]::new();$button.Text='Browse...';$button.SetBounds(572,($y+23),100,31);$button.Anchor='Top,Right'
        $description=$label.Text
        $button.Add_Click({$folder=& $browseFolder $description $text.Text;if($folder){$text.Text=$folder}}.GetNewClosure())
        $form.Controls.Add($button);$controls[$key+'Browse']=$button;$row++
    }
    $status=[Windows.Forms.Label]::new();$status.SetBounds(18,315,450,70);$status.Anchor='Bottom,Left,Right'
    $status.Text='Folders are remembered separately for each game after a successful install.'
    $form.Controls.Add($status);$controls.Status=$status
    $ok=[Windows.Forms.Button]::new();$ok.Text='Continue';$ok.SetBounds(478,343,94,31);$ok.Anchor='Bottom,Right'
    $ok.Add_Click({
        try {
            $dump=$controls.DumpPath.Text.Trim();$install=$controls.InstallDir.Text.Trim()
            if(!$dump -or ![IO.Directory]::Exists($dump)){throw 'Select an existing extracted arcade dump folder.'}
            if(!$install -or ![IO.Path]::IsPathRooted($install)){throw 'Select or enter an absolute installation folder.'}
            [void][IO.Path]::GetFullPath($install)
            $form.DialogResult=[Windows.Forms.DialogResult]::OK;$form.Close()
        } catch {$status.Text=$_.Exception.Message;$status.ForeColor=[Drawing.Color]::Salmon}
    }.GetNewClosure())
    $form.Controls.Add($ok);$form.AcceptButton=$ok;$controls.Continue=$ok
    $cancel=[Windows.Forms.Button]::new();$cancel.Text='Cancel';$cancel.DialogResult='Cancel';$cancel.SetBounds(580,343,92,31);$cancel.Anchor='Bottom,Right'
    $form.Controls.Add($cancel);$form.CancelButton=$cancel;$controls.Cancel=$cancel
    $portable=[Windows.Forms.CheckBox]::new()
    $portable.SetBounds(18,221,600,32)
    $portable.Text='Portable installation   /   Keep the game library in this folder'
    $portable.FlatStyle='Flat'
    $portable.ForeColor=$accent
    $form.Controls.Add($portable)
    $controls.Portable=$portable
    $share=[Windows.Forms.CheckBox]::new()
    $share.Text='Shared Portable   /   Share tools with HOTD games in the parent folder'
    $share.SetBounds(38,255,620,30)
    $share.FlatStyle='Flat'
    $form.Controls.Add($share)
    $controls.Shared=$share
    $refresh={
        $share.Enabled=$portable.Checked
        $status.ForeColor=$form.ForeColor
        try {
            $folder=[IO.DirectoryInfo]::new($controls.InstallDir.Text.Trim())
            $base=if(!$portable.Checked){Join-Path $env:LOCALAPPDATA 'HOTDEX-Builder'}
                  elseif($share.Checked){Join-Path $folder.Parent.FullName 'HOTD4-Builder'}
                  else{Join-Path $folder.FullName 'HOTDEX-Builder'}
            $status.Text="Build tools and logs: $base"
        } catch {$status.Text='Choose an installation folder below the drive root.'}
    }.GetNewClosure()
    $syncMode={
        $path=$controls.InstallDir.Text.Trim()
        $locked=[IO.File]::Exists([IO.Path]::Combine($path,'portable.flag'))
        $portable.Enabled=!$locked
        if($locked){$portable.Checked=$true}
        $record=[IO.Path]::Combine($path,'HOTDEX-builder-mode.txt')
        $share.Checked=$false
        if($locked -and [IO.File]::Exists($record)){
            try {$share.Checked=[IO.File]::ReadAllText($record).Trim() -eq 'Shared'} catch {}
        }
        & $refresh
    }.GetNewClosure()
    $controls.InstallDir.Add_TextChanged($syncMode)
    $portable.Add_CheckedChanged($refresh)
    $share.Add_CheckedChanged($refresh)
    & $syncMode
    foreach($btn in $ok,$cancel,$controls.DumpPathBrowse,$controls.InstallDirBrowse){
        $btn.FlatStyle='Flat'
        $btn.FlatAppearance.BorderSize=0
        $btn.BackColor=[Drawing.ColorTranslator]::FromHtml('#343740')
    }
    $ok.BackColor=$accent
    $ok.ForeColor=$form.BackColor
    return $controls
}

function Select-BuilderSetupPaths([string]$Edition,[string]$DefaultInstall,[string]$InstallDir) {
    $last=Read-BuilderPathHistory $Edition
    $install=if($InstallDir){$InstallDir}elseif($last.InstallDir){$last.InstallDir}else{$DefaultInstall}
    $ui=New-BuilderPathDialog $Edition $last.DumpPath $install
    try {
        if($ui.Form.ShowDialog() -ne [Windows.Forms.DialogResult]::OK){return $null}
        return @{DumpPath=$ui.DumpPath.Text.Trim();InstallDir=$ui.InstallDir.Text.Trim();Portable=$ui.Portable.Checked;BuilderMode=$(if($ui.Shared.Checked){'Shared'}else{'Portable'})}
    } finally {$ui.Form.Dispose()}
}
