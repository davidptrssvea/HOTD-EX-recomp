function Get-HotdexDesktopSize {
    if(-not ('HotdexDisplay' -as [type])){
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class HotdexDisplay {
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern bool EnumDisplaySettings(string device,int mode,IntPtr data);
 public static int[] Size(){IntPtr p=Marshal.AllocHGlobal(220);try{Marshal.Copy(new byte[220],0,p,220);Marshal.WriteInt16(p,68,220);if(!EnumDisplaySettings(null,-1,p))throw new InvalidOperationException("Cannot read display mode");return new[]{Marshal.ReadInt32(p,172),Marshal.ReadInt32(p,176)};}finally{Marshal.FreeHGlobal(p);}}
}
'@
    }
    return [HotdexDisplay]::Size()
}
function ConvertTo-HotdexMenuResolution([string]$Text,[int[]]$Desktop) {
    if($Text -match '^Desktop(?:\s+\(\d{3,5}\s*x\s*\d{3,5}\))?$') {return $Desktop}
    if($Text -match '^\s*(\d{3,5})\s*[xX]\s*(\d{3,5})\s*(?:\([^)]*\))?\s*$'){
        $w=[int]$Matches[1];$h=[int]$Matches[2]
        if($w -ge 640 -and $h -ge 480 -and $w -le 8192 -and $h -le 8192){return $w,$h}
    }
}
function Get-HotdexControlSummary([string]$Path) {
 $b=Get-HotdexBindings (Split-Path $Path -Parent)
 return "P1  Coin: $(Get-HotdexKeyName $b.coin1)   Start: $(Get-HotdexKeyName $b.start1)    |    P2  Coin: $(Get-HotdexKeyName $b.coin2)   Start: $(Get-HotdexKeyName $b.start2)`nShoot: $(Get-HotdexKeyName $b.trigger)     Reload: $(Get-HotdexKeyName $b.reload)`nPedal P1: $(Get-HotdexKeyName $b.action)     Pedal P2: $(Get-HotdexKeyName $b.action2)`nPause: $(Get-HotdexKeyName $b.pause)     Test: $(Get-HotdexKeyName $b.test)     Service: $(Get-HotdexKeyName $b.service)"
}
function Show-HotdexStartMenu {
    param([Parameter(Mandatory)][string]$RecompDir,[ValidateSet('Main','Settings')][string]$InitialPage='Main',[scriptblock]$Inspect,[switch]$InGame,[long]$GameWindow=0,[string]$PauseFrame)
    Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
    . (Join-Path $RecompDir 'hotdex-config.ps1')
    . (Join-Path $RecompDir 'hotdex-input.ps1')
    Initialize-HotdexPlatform
    $ini=Join-Path $RecompDir 'lindbergh.ini'
    $desktop=Get-HotdexDesktopSize
    [xml]$xaml=[IO.File]::ReadAllText((Join-Path $RecompDir 'hotdex-menu.xaml'))
    $window=[Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($xaml))
    if($InGame){$window.Width=[Windows.SystemParameters]::PrimaryScreenWidth;$window.Height=[Windows.SystemParameters]::PrimaryScreenHeight}else{$window.Width=1080;$window.Height=694}
    $ui=@{}
    foreach($node in $xaml.SelectNodes('//*[@Name]')){$ui[$node.Name]=$window.FindName($node.Name)}
    # Older updaters also copy operator-assets on desktop-only installations.
    $background = Join-Path $RecompDir 'operator-assets/arcade-home.png'
    if (![IO.File]::Exists($background)) {
        $background = Join-Path $RecompDir 'hotdex-menu.jpg'
    }
    if([IO.File]::Exists($background)){
        $brush=[Windows.Media.ImageBrush]::new([Windows.Media.Imaging.BitmapImage]::new([uri]$background))
        $brush.Stretch='UniformToFill';$brush.AlignmentX='Left';$ui.Backdrop.Background=$brush
    }
    $session=@{Page='MainPage';Result=0;Capture=$null;Bindings=@{}}
    $pages='MainPage','OptionsPage','GraphicsPage','MousePage','AudioPage','ArcadePage','DevicesPage','BindingsPage'
    $context=@{
        OptionsPage=@('MAKE IT YOURS','Choose your render resolution and display mode, then fine-tune graphics, mouse input and audio. Save to keep your changes.')
        GraphicsPage=@('A CLEARER VIEW','The 3D scene renders at your selected resolution. Anti-aliasing smooths edges; anisotropic filtering keeps angled surfaces clearer. V-sync applies after restarting Arcade. Original artwork retains its original detail.')
        MousePage=@('AIM YOUR WAY','Raw Relative uses mouse movement without Windows pointer acceleration and locks the pointer. F1 releases it. The extra mouse crosshair is separate from the game''s own aiming indicators.')
        AudioPage=@('SET THE VOLUME','Enable or mute the game and choose your master volume. Your selection is used by both launch shortcuts.')
        DevicesPage=@('TWO PLAYERS, TWO DEVICES','Gamepad mode assigns the first two connected controllers automatically. For lightguns, choose Raw Input and assign a separate device to each player. In mixed co-op, the mouse controls P2. Use Space or Right Ctrl for the pedals with a keyboard.')
        BindingsPage=@('YOUR CABINET, YOUR CONTROLS','Click a binding, then press a key or mouse button. Esc cancels capture. Duplicate assignments are rejected. Mouse bindings are available for shoot, reload and pedal. Save your changes on the Settings page.')
    }
    $showPage={param([string]$Page)
        foreach($p in $pages){$ui[$p].Visibility=if($p -eq $Page){'Visible'}else{'Collapsed'}}
        $session.Page=$Page;$ui.ControlSummary.Visibility=if($Page -eq 'MainPage'){'Visible'}else{'Collapsed'}
        $ui.ContextCard.Visibility=if($context.ContainsKey($Page)){'Visible'}else{'Collapsed'}
        if($context.ContainsKey($Page)){$ui.ContextTitle.Text=$context[$Page][0];$ui.ContextText.Text=$context[$Page][1]}
    }
    $addOption={param($Combo,[string]$Value,[string]$Label)
        $item=[Windows.Controls.ComboBoxItem]::new();$item.Tag=$Value;$item.Content=$Label;[void]$Combo.Items.Add($item)
    }
    foreach($size in @('1280x720','1360x768','1920x1080','2560x1440','3840x2160')){
        $label=switch($size){'1280x720'{'1280 x 720 (720p)'}'1360x768'{'1360 x 768 (Arcade)'}'1920x1080'{'1920 x 1080 (1080p)'}'2560x1440'{'2560 x 1440 (1440p)'}'3840x2160'{'3840 x 2160 (4K)'}}
        & $addOption $ui.Resolution $size $label
    }
    & $addOption $ui.Resolution ($desktop -join 'x') ("Desktop ($($desktop[0]) x $($desktop[1]))")
    foreach($pair in @(@('0','Windowed'),@('1','Fullscreen'))){& $addOption $ui.DisplayMode $pair[0] $pair[1]}
    foreach($pair in @(@('0','Off'),@('1','On (sync to display)'))){& $addOption $ui.VSync $pair[0] $pair[1]}
    foreach($pair in @(@('0','Off'),@('2','MSAA 2x'),@('4','MSAA 4x'))){& $addOption $ui.AntiAliasing $pair[0] $pair[1]}
    foreach($n in 1,2,4,8,16){& $addOption $ui.Filtering ([string]$n) $(if($n -eq 1){'Off'}else{"AF ${n}x"})}
    foreach($pair in @(@('0','Desktop Cursor'),@('1','Raw Relative'))){& $addOption $ui.MouseMode $pair[0] $pair[1]}
    foreach($pair in @(@('1','Show'),@('0','Hide'))){& $addOption $ui.Crosshair $pair[0] $pair[1]}
    foreach($pair in @(@('0','Mouse (Absolute)'),@('1','Mouse (Raw Relative)'),@('2','Lightguns (Raw Input)'),@('3','Co-op: Gun P1 + Mouse P2'),@('4','Co-op: Gun P1 + Mouse P2 (Relative)'),@('5','Gamepad (P1 + P2)'))){& $addOption $ui.InputMode $pair[0] $pair[1]}
    foreach($pair in @(@('25','Extra Thin (0.75%)'),@('50','Thin (1.5%, default)'),@('75','Medium (2.25%)'),@('100','Original (3%)'))){& $addOption $ui.BorderWidth $pair[0] $pair[1]}
    $selectOption={param($Combo,$Value)foreach($item in $Combo.Items){if([string]$item.Tag -eq [string]$Value){$Combo.SelectedItem=$item;return}}}
    $bindingButtons=@{}
    $refreshBindings={foreach($row in $script:HotdexControlRows){if($bindingButtons.ContainsKey($row[0])){$bindingButtons[$row[0]].Content=Get-HotdexKeyName $session.Bindings[$row[0]]}}}
    foreach($row in $script:HotdexControlRows){
      if($row[0] -eq 'firemode'){continue}
      $grid=[Windows.Controls.Grid]::new();[void]$grid.ColumnDefinitions.Add([Windows.Controls.ColumnDefinition]::new());$col=[Windows.Controls.ColumnDefinition]::new();$col.Width=[Windows.GridLength]::new(140);[void]$grid.ColumnDefinitions.Add($col)
      $label=[Windows.Controls.TextBlock]::new();$label.Text=$row[1];$label.FontSize=13;$label.VerticalAlignment='Center';$label.TextWrapping='Wrap';$label.Margin='0,0,10,0';[void]$grid.Children.Add($label)
      $button=[Windows.Controls.Button]::new();$button.Tag=$row[0];$button.FontSize=13;$button.Height=35;$button.Margin='0,2,8,2';[Windows.Controls.Grid]::SetColumn($button,1);[void]$grid.Children.Add($button);$bindingButtons[$row[0]]=$button
      $button.Add_Click({param($sender,$e)$session.Capture=[string]$sender.Tag;$ui.BindingStatus.Text='Press a key or mouse button. Esc cancels.';$sender.Content='Listening...'})
      [void]$ui.BindingList.Children.Add($grid)
    }
    $captureBinding={param([int]$Code)
      $id=$session.Capture;if(!$id){return}
      if($Code -eq 27){$session.Capture=$null;& $refreshBindings;$ui.BindingStatus.Text='Capture cancelled.';return}
      if(!$Code){$ui.BindingStatus.Text='That key is unsupported. Choose another key.';return}
      if($Code -lt 0 -and $id -notin 'trigger','reload','action','trigger2','reload2','action2'){$ui.BindingStatus.Text='Choose a keyboard key for this control.';return}
      foreach($key in $session.Bindings.Keys){if($key -ne $id -and $session.Bindings[$key] -eq $Code){$ui.BindingStatus.Text='That input is already assigned. Choose another key.';return}}
      $session.Bindings[$id]=$Code;$session.Capture=$null;& $refreshBindings;$ui.BindingStatus.Text='Binding changed. Save on the Settings page.'
    }
    $updateDevices={
      $mode=if($ui.InputMode.SelectedItem){[int]$ui.InputMode.SelectedItem.Tag}else{0}
      $ui.Gun1.IsEnabled=$mode -in 2,3,4;$ui.Gun2.IsEnabled=$mode -eq 2
      $ui.GamepadGuide.Visibility=if($mode -eq 5){'Visible'}else{'Collapsed'}
      $ui.MouseMode.IsEnabled=$mode -lt 2
      if($updateGrab){& $updateGrab}
      if($mode -lt 2){$session.SyncMode=$true;$ui.MouseMode.SelectedIndex=$mode;$session.SyncMode=$false}
    }
    $refreshDevices={param([string]$First,[string]$Second)
      $paths=@([HotdexPlatform]::Devices());foreach($p in 0,1){$combo=if($p){$ui.Gun2}else{$ui.Gun1};$selected=if($p){$Second}else{$First};$combo.Items.Clear();& $addOption $combo 'auto' 'Auto: distinct absolute gun';& $addOption $combo 'disabled' 'Disabled'
        $number=0;foreach($path in $paths){$number++;$id=if($path -match '(VID_[^#]+)'){$Matches[1]}else{($path -split '#')[1]};& $addOption $combo $path ("Device $number - $id")}
        if($selected -and $selected -notin 'auto','disabled' -and $selected -notin $paths){& $addOption $combo $selected ('Not connected - '+$selected)}
        & $selectOption $combo $(if($selected){$selected}elseif($p){'disabled'}else{'auto'})
      };& $updateDevices
    }
    $ui.InputMode.Add_SelectionChanged({& $updateDevices})
    $ui.RefreshDevices.Add_Click({& $refreshDevices ([string]$ui.Gun1.SelectedItem.Tag) ([string]$ui.Gun2.SelectedItem.Tag)})
    $ui.ResetBindings.Add_Click({foreach($row in $script:HotdexControlRows){$session.Bindings[$row[0]]=[int]$row[2]};$session.Capture=$null;& $refreshBindings;$ui.BindingStatus.Text='Defaults selected. Save on the Settings page.'})
    $window.Add_PreviewMouseDown({param($sender,$e)if($session.Capture){$code=switch($e.ChangedButton){'Left'{-1}'Middle'{-2}'Right'{-3}'XButton1'{-4}'XButton2'{-5}};if($code){& $captureBinding $code;$e.Handled=$true}}})
    $updateBorder={
      $on=[bool]$ui.Sinden.IsChecked;$ui.TrackingBorder.Visibility=if($on){'Visible'}else{'Collapsed'}
      if($on -and $ui.BorderWidth.SelectedItem){$scale=[int]$ui.BorderWidth.SelectedItem.Tag/100.0;$edge=[Math]::Max([Math]::Ceiling($window.Height*.03*$scale),[Math]::Ceiling(8*$scale));$black=[Math]::Max([Math]::Ceiling($window.Height*.005*$scale),[Math]::Ceiling(2*$scale));$ui.TrackingBorder.BorderThickness=[Windows.Thickness]::new($edge);$ui.TrackingOutline.BorderThickness=[Windows.Thickness]::new($black)}
    }
    $ui.Sinden.Add_Checked({& $updateBorder});$ui.Sinden.Add_Unchecked({& $updateBorder});$ui.BorderWidth.Add_SelectionChanged({& $updateBorder});$window.Add_SizeChanged({& $updateBorder})
    $updateGrab={
        if($ui.InputMode.SelectedItem -and [int]$ui.InputMode.SelectedItem.Tag -ge 2){$ui.MouseGrab.IsChecked=$false;$ui.MouseGrab.IsEnabled=$false;return}
        $raw=$ui.MouseMode.SelectedItem -and $ui.MouseMode.SelectedItem.Tag -eq '1'
        $ui.MouseGrab.IsEnabled=!$raw;if($raw){$ui.MouseGrab.IsChecked=$true}
    }
    $arcadeProfiles=[ordered]@{FreePlay='arcade-free-play.txt';MuteCreditSounds='arcade-mute-credit-sounds.txt'}
    $loadSettings={
        foreach($name in $arcadeProfiles.Keys){
            $path=Join-Path $RecompDir $arcadeProfiles[$name]
            $ui[$name].IsChecked=[IO.File]::Exists($path) -and [IO.File]::ReadAllText($path).Trim() -eq '1'
        }
        $s=Read-HotdexSettings $ini;$tag="$($s.width)x$($s.height)"
        $ui.Resolution.SelectedIndex=-1;& $selectOption $ui.Resolution $tag
        if($ui.Resolution.SelectedIndex -lt 0){$ui.Resolution.Text="$($s.width) x $($s.height)"}
        & $selectOption $ui.DisplayMode $s.fullscreen;& $selectOption $ui.AntiAliasing $s.aa;& $selectOption $ui.Filtering $s.af
        & $selectOption $ui.MouseMode $s.raw_mouse;& $selectOption $ui.Crosshair $s.crosshair
        $ui.Sensitivity.Value=[double]$s.mouse_sens;$ui.SensitivityValue.Text=('{0:0.00}' -f $ui.Sensitivity.Value)
        $ui.MouseGrab.IsChecked=[bool]$s.mouse_grab;$ui.LeaveReload.IsChecked=[bool]$s.leave_reload
        $ui.AudioEnabled.IsChecked=!$s.muted;$ui.Volume.Value=$s.volume;$ui.VolumeValue.Text=([string][int]$s.volume)+'%'
        $session.Bindings=Get-HotdexBindings $RecompDir;$session.Capture=$null;& $refreshBindings
        $latencyPath = Join-Path $RecompDir 'low-latency.txt'
    $ui.LowLatency.IsChecked = [IO.File]::Exists($latencyPath) -and [IO.File]::ReadAllText($latencyPath).Trim() -eq '1'
        $extra=Get-HotdexInputPreferences $RecompDir $s;& $selectOption $ui.VSync $extra.VSync;& $selectOption $ui.InputMode $extra.Mode;& $selectOption $ui.BorderWidth $extra.Width;$ui.Sinden.IsChecked=[string]$extra.Border -eq '1';& $refreshDevices $extra.Gun1 $extra.Gun2
        & $updateGrab;$ui.SettingsStatus.Text='';$ui.ControlSummaryText.Text=Get-HotdexControlSummary $ini
    }
    $saveSettings={
        $size=ConvertTo-HotdexMenuResolution $ui.Resolution.Text $desktop
        if(!$size){$ui.SettingsStatus.Text='Enter a resolution such as 2560 x 1440 (640 x 480 to 8192 x 8192).';return $false}
        try{
            if([int]$ui.InputMode.SelectedItem.Tag -eq 2 -and $ui.Gun1.SelectedItem.Tag -eq $ui.Gun2.SelectedItem.Tag -and $ui.Gun1.SelectedItem.Tag -notin 'auto','disabled'){throw 'Assign a different device to each player.'}
            $v=@{width=[int]$size[0];height=[int]$size[1];fullscreen=[int]$ui.DisplayMode.SelectedItem.Tag;
                aa=[int]$ui.AntiAliasing.SelectedItem.Tag;af=[int]$ui.Filtering.SelectedItem.Tag;
                raw_mouse=[int]$ui.MouseMode.SelectedItem.Tag;mouse_sens=[Math]::Round([double]$ui.Sensitivity.Value,2);
                crosshair=[int]$ui.Crosshair.SelectedItem.Tag;mouse_grab=[int][bool]$ui.MouseGrab.IsChecked;
                leave_reload=[int][bool]$ui.LeaveReload.IsChecked;muted=[int](!$ui.AudioEnabled.IsChecked);volume=[int]$ui.Volume.Value}
            foreach($row in $script:HotdexControlRows | Select-Object -First 11){$code=$session.Bindings[$row[0]];$v[$row[0]]=if($code -lt 0){'mouse'+(-$code)}else{$code}}
            $v.raw_mouse=[int]([int]$ui.InputMode.SelectedItem.Tag -eq 1)
            [IO.File]::WriteAllText((Join-Path $RecompDir 'low-latency.txt'),[string][int]$ui.LowLatency.IsChecked)
            Write-HotdexInputPreferences $RecompDir @{Mode=$ui.InputMode.SelectedItem.Tag;Gun1=$ui.Gun1.SelectedItem.Tag;Gun2=$ui.Gun2.SelectedItem.Tag;Border=[int][bool]$ui.Sinden.IsChecked;Width=$ui.BorderWidth.SelectedItem.Tag;AA=$v.aa;VSync=$ui.VSync.SelectedItem.Tag;Offscreen=$v.leave_reload;Speed=$v.mouse_sens} $session.Bindings
            foreach($name in $arcadeProfiles.Keys){
                [IO.File]::WriteAllText((Join-Path $RecompDir $arcadeProfiles[$name]),[string][int][bool]$ui[$name].IsChecked)
            }
            Write-HotdexSettings $ini $v;$ui.SettingsStatus.Text='';return $true
        }catch{$ui.SettingsStatus.Text=$_.Exception.Message;return $false}
    }
    $startGame={
        if($InGame){$window.Close();return}
        try{
            [void](New-HotdexStartInfo $RecompDir)
            $info=[Diagnostics.ProcessStartInfo]::new()
            $info.FileName=Join-Path $env:SystemRoot 'System32/WindowsPowerShell/v1.0/powershell.exe'
            $info.Arguments='-NoProfile -ExecutionPolicy Bypass -File "'+(Join-Path $RecompDir 'hotdex-launcher.ps1')+'" -ReturnToMenu'
            $info.UseShellExecute=$false;$info.CreateNoWindow=$true
            $child=[Diagnostics.Process]::Start($info);$child.Dispose();$window.Close()
        }catch{[void][Windows.MessageBox]::Show($window,$_.Exception.Message,'HOTD EX - Launch error')}
    }
    $ui.DevicesOpen.Add_Click({& $showPage 'DevicesPage'});$ui.BindingsOpen.Add_Click({& $showPage 'BindingsPage'})
    foreach($name in 'DevicesBack','BindingsBack'){$ui[$name].Add_Click({$session.Capture=$null;& $refreshBindings;& $showPage 'OptionsPage'})}
    $ui.RestartArcade.Add_Click({$session.Result=74;$window.Close()});$ui.ReturnMain.Add_Click({$session.Result=75;$window.Close()})
    $ui.TestMenu.Add_Click({if($InGame){$session.Result=76;$window.Close()}else{& $startOperator}})
    $startOperator={
        $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=Join-Path $env:SystemRoot 'System32/WindowsPowerShell/v1.0/powershell.exe';$info.Arguments='-NoProfile -ExecutionPolicy Bypass -File "'+(Join-Path $RecompDir 'hotdex-launcher.ps1')+'" -Mode Test -ReturnToMenu';$info.UseShellExecute=$false;$info.CreateNoWindow=$true;$child=[Diagnostics.Process]::Start($info);$child.Dispose();$window.Close()
    }
    $operatorDump=if($InGame -and $env:TEA_DIR){$env:TEA_DIR}else{Join-Path (Split-Path $RecompDir -Parent) 'disk0'}
    $ui.TestMenu.IsEnabled=[IO.File]::Exists((Join-Path $RecompDir 'hotdex-testmenu.exe')) -and [IO.File]::Exists((Join-Path $operatorDump 'elf/hodextestR.elf'))
    $ui.TestMenu.ToolTip=if($ui.TestMenu.IsEnabled){'Ends the current game and opens the arcade operator settings. Service selects; Test confirms.'}else{'Requires the supported hodextestR.elf from your dump. Rerun Setup with that file present.'}
    [Windows.Controls.ToolTipService]::SetShowOnDisabled($ui.TestMenu,$true)
    if($InGame){
      $window.ShowInTaskbar=$false
      if($PauseFrame -and [IO.File]::Exists($PauseFrame)){
        $stream=$null
        try{
          $stream=[IO.File]::OpenRead($PauseFrame)
          $frame=[Windows.Media.Imaging.BitmapImage]::new()
          $frame.BeginInit()
          $frame.CacheOption=[Windows.Media.Imaging.BitmapCacheOption]::OnLoad
          $frame.StreamSource=$stream
          $frame.EndInit()
          $frame.Freeze()
          $ui.Backdrop.Background=[Windows.Media.ImageBrush]::new($frame)
        }catch{
          Write-Verbose "Could not load the paused game frame: $($_.Exception.Message)"
        }finally{
          if($stream){$stream.Dispose()}
        }
      }
      $ui.Play.Content='Resume';$ui.RestartArcade.Visibility='Visible';$ui.ReturnMain.Visibility='Visible';$ui.RestartNotice.Visibility='Visible';$ui.SavePlay.Visibility='Collapsed';$ui.CollectionCaption.Text='PAUSED';$ui.ControlFooter.Text='The game clock and audio are paused. Save, then Resume or Restart Arcade.'
      if($GameWindow){$bounds=[HotdexPlatform]::Bounds([intptr]$GameWindow);if($bounds){$window.Left=$bounds[0];$window.Top=$bounds[1];$window.Width=$bounds[2];$window.Height=$bounds[3]};$owner=[Windows.Interop.WindowInteropHelper]::new($window);$owner.Owner=[intptr]$GameWindow}
    }
    $window.FindName('CoffeeLink').Add_Click({
        try {
            $link = [Diagnostics.ProcessStartInfo]::new('https://ko-fi.com/sveakungen')
            $link.UseShellExecute = $true
            [void][Diagnostics.Process]::Start($link)
        } catch { [void][Windows.MessageBox]::Show('Could not open Ko-fi in your browser.', 'Ko-fi') }
    })
    if ($InGame) { $window.FindName('CoffeeLink').Visibility = 'Collapsed' }
    $ui.Play.Add_Click({& $startGame});$ui.Quit.Add_Click({if($InGame){$session.Result=77};$window.Close()})
    $ui.Options.Add_Click({& $loadSettings;& $showPage 'OptionsPage';[void]$ui.Resolution.Focus()})
    $ui.ArcadeOpen.Add_Click({& $showPage 'ArcadePage';[void]$ui.FreePlay.Focus()})
    $ui.ArcadeBack.Add_Click({& $showPage 'OptionsPage';[void]$ui.ArcadeOpen.Focus()})
    $ui.GraphicsOpen.Add_Click({& $showPage 'GraphicsPage';[void]$ui.AntiAliasing.Focus()})
    $ui.MouseOpen.Add_Click({& $showPage 'MousePage';[void]$ui.MouseMode.Focus()})
    $ui.AudioOpen.Add_Click({& $showPage 'AudioPage';[void]$ui.AudioEnabled.Focus()})
    foreach($name in 'GraphicsBack','MouseBack','AudioBack'){$ui[$name].Add_Click({& $showPage 'OptionsPage';[void]$ui.GraphicsOpen.Focus()})}
    $ui.OptionsBack.Add_Click({& $loadSettings;& $showPage 'MainPage';[void]$ui.Options.Focus()})
    $ui.Save.Add_Click({if(& $saveSettings){& $loadSettings;& $showPage 'MainPage';[void]$ui.Play.Focus()}})
    $ui.SavePlay.Add_Click({if(& $saveSettings){& $startGame}})
    $ui.MouseMode.Add_SelectionChanged({& $updateGrab;if(!$session.SyncMode -and $ui.InputMode.SelectedItem -and [int]$ui.InputMode.SelectedItem.Tag -lt 2){$ui.InputMode.SelectedIndex=$ui.MouseMode.SelectedIndex}})
    $ui.Sensitivity.Add_ValueChanged({$ui.SensitivityValue.Text=('{0:0.00}' -f $ui.Sensitivity.Value)})
    $ui.Volume.Add_ValueChanged({$ui.VolumeValue.Text=([string][int]$ui.Volume.Value)+'%'})
    $window.Add_PreviewKeyDown({param($sender,$eventArgs)
        if($session.Capture){& $captureBinding (ConvertTo-HotdexKey $eventArgs);$eventArgs.Handled=$true;return}
        if($eventArgs.Key -eq 'Escape'){
            foreach($key in 'Resolution','DisplayMode','AntiAliasing','VSync','Filtering','MouseMode','Crosshair'){if($ui[$key].IsDropDownOpen){return}}
            switch($session.Page){'MainPage'{$window.Close()}'OptionsPage'{& $loadSettings;& $showPage 'MainPage';[void]$ui.Options.Focus()}default{& $showPage 'OptionsPage'}}
            $eventArgs.Handled=$true
        }elseif($eventArgs.Key -in 'Up','Down' -and $session.Page -eq 'MainPage'){
            $focused=[Windows.Input.Keyboard]::FocusedElement
            if($focused -is [Windows.UIElement]){$direction=if($eventArgs.Key -eq 'Up'){'Previous'}else{'Next'};[void]$focused.MoveFocus([Windows.Input.TraversalRequest]::new([Windows.Input.FocusNavigationDirection]$direction));$eventArgs.Handled=$true}
        }
    })
    & $loadSettings;& $showPage $(if($InitialPage -eq 'Settings'){'OptionsPage'}else{'MainPage'})
    if(!$InGame){
        . (Join-Path $RecompDir 'hotd-update.ps1')
        . (Join-Path $RecompDir 'hotd-game-library.ps1')
        [void](Add-Hotd4GameSwitcher $window $ui.MainPage $RecompDir EX $ui.Play $ui.Options)
        Add-HotdUpdater $window $ui.MainPage $RecompDir EX
    }
function Set-ArcadeHome($Window,$Artwork) {
    # Keep launcher geometry independent of the game's display mode.
    $desk = [Windows.SystemParameters]::WorkArea
    $fit = [Math]::Min(1.0, [Math]::Min(($desk.Width - 48) / 1080, ($desk.Height - 84) / 694))
    $window.WindowStyle = 'SingleBorderWindow'
    $window.WindowState = 'Normal'
    $window.ResizeMode = 'CanMinimize'
    $window.Topmost = $false
    $window.MinWidth = $window.MinHeight = 0
    $window.ClearValue([Windows.Window]::LeftProperty)
    $window.ClearValue([Windows.Window]::TopProperty)
    $window.WindowStartupLocation = 'CenterScreen'
    $window.Content.Width = [Math]::Floor(1080 * $fit)
    $window.Content.Height = [Math]::Floor(694 * $fit)
    $window.SizeToContent = 'WidthAndHeight'
    $window.Background = '#0E0F1D'
    # Native Windows caption and system menu, including when artwork is hidden.
    try {
        if(!('LauncherUI.ArcadeCaption' -as [type])){
            Add-Type -Name ArcadeCaption -Namespace LauncherUI -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("dwmapi.dll")]
public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int bytes);
'@
        }
        $window.Add_SourceInitialized({
            param($sender,$eventArgs)
            $handle=[Windows.Interop.WindowInteropHelper]::new($sender).Handle
            $dark=1
            [void][LauncherUI.ArcadeCaption]::DwmSetWindowAttribute($handle,20,[ref]$dark,4)
        })
    } catch { Write-Verbose $_.Exception.Message }
    $panel=$Window.FindName('MainPage')
    $page=[Windows.Markup.XamlReader]::Parse(@'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Background="#0B0C18" TextElement.Foreground="#FAFAFC" TextElement.FontFamily="Segoe UI">
    <Grid.Resources>
        <Style x:Key="Action" TargetType="Button">
            <Setter Property="Background" Value="#292743"/>
            <Setter Property="Foreground" Value="#F6F6F8"/>
            <Setter Property="FontSize" Value="15"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="BorderBrush" Value="#555174"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Padding" Value="14,0"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="Surface" Background="{TemplateBinding Background}" CornerRadius="8"
                                BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" Padding="{TemplateBinding Padding}">
                            <ContentPresenter VerticalAlignment="Center" HorizontalAlignment="Center" RecognizesAccessKey="True"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Surface" Property="BorderBrush" Value="#FFD2E7"/>
                                <Setter TargetName="Surface" Property="Opacity" Value="0.84"/>
                            </Trigger>
                            <Trigger Property="IsKeyboardFocused" Value="True">
                                <Setter TargetName="Surface" Property="BorderBrush" Value="#FFF2E8"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="Surface" Property="Opacity" Value="0.65"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="Surface" Property="Opacity" Value="0.5"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="Nav" TargetType="Button" BasedOn="{StaticResource Action}">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="BorderBrush" Value="Transparent"/>
            <Setter Property="Foreground" Value="#D7D8E0"/>
            <Setter Property="FontWeight" Value="Normal"/>
        </Style>
        <Style x:Key="Key" TargetType="Border">
            <Setter Property="Background" Value="#1E2239"/>
            <Setter Property="BorderBrush" Value="#454865"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="CornerRadius" Value="7"/>
            <Setter Property="Padding" Value="16,0"/>
            <Setter Property="Height" Value="40"/>
            <Setter Property="TextElement.FontWeight" Value="SemiBold"/>
        </Style>
    </Grid.Resources>
    <Grid>
        <Viewbox x:Name="HomeContent" Stretch="Uniform">
            <Canvas Width="1080" Height="694" Background="#0B0C18">
                <Border Width="1080" Height="73" Background="#0E0F1D" BorderBrush="#34324C" BorderThickness="0,0,0,1"/>
                <StackPanel Canvas.Left="31" Canvas.Top="18" Orientation="Horizontal">
                    <Path Fill="#CB377A" Margin="0,4,-7,0" Data="M0,0 H10 L21,15 10,30 H0 L11,15 Z"/>
                    <Path Fill="#FF82BB" Margin="0,4,-7,0" Data="M0,0 H10 L21,15 10,30 H0 L11,15 Z"/>
                    <Path Fill="#FFD2E7" Margin="0,4,13,0" Data="M0,0 H10 L21,15 10,30 H0 L11,15 Z"/>
                    <StackPanel>
                        <TextBlock Text="HOTD EX" FontSize="20" FontFamily="Segoe UI Black"/>
                        <TextBlock Text="A R C A D E" FontSize="11" Foreground="#FF82BB"/>
                    </StackPanel>
                </StackPanel>
                <StackPanel x:Name="Navigation" Orientation="Horizontal" Canvas.Left="212" Canvas.Top="13" Height="47">
                    <TextBlock Text="&#9655;   Play" Width="100" TextAlignment="Center" FontSize="16" FontWeight="SemiBold" VerticalAlignment="Center" Foreground="#FF82BB"/>
                </StackPanel>
                <Rectangle Canvas.Left="217" Canvas.Top="70" Height="3" Width="90" Fill="#FF82BB"/>
                <StackPanel x:Name="Exit" Canvas.Right="28" Canvas.Top="13"/>
                <Grid Canvas.Left="32" Canvas.Top="95" Width="1016" Height="390">
                    <Grid.Clip><RectangleGeometry Rect="0,0,1016,390" RadiusX="17" RadiusY="17"/></Grid.Clip>
                    <Rectangle Fill="#252731"/>
                    <Image x:Name="BackgroundShot" Stretch="UniformToFill"/>
                    <Rectangle>
                        <Rectangle.Fill>
                            <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                                <GradientStop Color="#FF23213E" Offset="0"/>
                                <GradientStop Color="#F318172D" Offset="0.30"/>
                                <GradientStop Color="#00191637" Offset="0.57"/>
                            </LinearGradientBrush>
                        </Rectangle.Fill>
                    </Rectangle>
                    <Border BorderBrush="#484563" BorderThickness="1" CornerRadius="17"/>
                    <Canvas>
                        <TextBlock Canvas.Left="29" Canvas.Top="29" Text="LOCAL PLAY" FontWeight="SemiBold" Foreground="#FF82BB" FontSize="12"/>
                        <TextBlock Canvas.Left="27" Canvas.Top="50" Text="House of the Dead EX" FontSize="27" FontFamily="Segoe UI Black" LineHeight="32" LineStackingStrategy="BlockLineHeight"/>
                        <Button x:Name="DisplayCard" Canvas.Left="29" Canvas.Top="116" Style="{StaticResource Action}" Width="306" Height="68" Background="#CC151429">
                            <Grid Width="266">
                                <TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE7F4;" VerticalAlignment="Center" FontSize="22" Foreground="#FFD2E7"/>
                                <StackPanel Margin="38,0,18,0">
                                    <TextBlock Text="DISPLAY" Foreground="#FFD2E7" FontSize="11"/>
                                    <TextBlock x:Name="DisplaySummary" FontSize="15" TextTrimming="CharacterEllipsis" Margin="0,3,0,0"/>
                                </StackPanel>
                                <TextBlock Text="&#8250;" HorizontalAlignment="Right" VerticalAlignment="Center" FontSize="25"/>
                            </Grid>
                        </Button>
                        <TextBlock Canvas.Left="29" Canvas.Top="198" Text="Check your devices and adjust your aim&#10;in Settings before you play." FontSize="14" TextWrapping="Wrap" Width="350" Foreground="#D7D8E0" LineHeight="21"/>
                        <StackPanel Canvas.Left="29" Canvas.Top="252" x:Name="Start" Width="306"/>
                        <UniformGrid Canvas.Left="29" Canvas.Top="315" x:Name="Tools" Rows="1" Width="306" Height="44"/>
                    </Canvas>
                </Grid>
                <TextBlock Text="Quick guide" Canvas.Left="32" Canvas.Top="508" FontSize="20" FontWeight="SemiBold"/>
                <UniformGrid Rows="1" Canvas.Left="32" Canvas.Top="560" Width="1016" Height="40" TextElement.FontSize="14">
                    <StackPanel Orientation="Horizontal"><Border Style="{StaticResource Key}"><TextBlock Text="Tab" VerticalAlignment="Center"/></Border><TextBlock Margin="12,0,0,0" Text="Navigate" VerticalAlignment="Center" Foreground="#CDD0DC"/></StackPanel>
                    <StackPanel Orientation="Horizontal"><Border Style="{StaticResource Key}"><TextBlock Text="Enter" VerticalAlignment="Center"/></Border><TextBlock Margin="12,0,0,0" Text="Select" VerticalAlignment="Center" Foreground="#CDD0DC"/></StackPanel>
                    <StackPanel Orientation="Horizontal"><Border Style="{StaticResource Key}"><TextBlock Text="↑  ↓" VerticalAlignment="Center"/></Border><TextBlock Margin="12,0,0,0" Text="Move" VerticalAlignment="Center" Foreground="#CDD0DC"/></StackPanel>
                    <StackPanel Orientation="Horizontal"><Border Style="{StaticResource Key}"><TextBlock Text="Esc" VerticalAlignment="Center"/></Border><TextBlock Margin="12,0,0,0" Text="Back" VerticalAlignment="Center" Foreground="#CDD0DC"/></StackPanel>
                </UniformGrid>
                <Rectangle Width="1016" Height="1" Canvas.Left="32" Canvas.Top="637" Fill="#373943"/>
                <TextBlock Canvas.Left="32" Canvas.Top="655" Text="THE HOUSE OF THE DEAD EX    /    ARCADE" FontSize="13" Foreground="#BBBDCA"/>
                <StackPanel x:Name="Support" Canvas.Right="32" Canvas.Top="643"/>
                <StackPanel x:Name="ArtActions" Canvas.Left="370" Canvas.Top="504" Orientation="Horizontal"/>
            </Canvas>
        </Viewbox>
    </Grid>
</Grid>
'@)
    if($Artwork -and [IO.File]::Exists($Artwork)){
        try {
            $image=[Windows.Media.Imaging.BitmapImage]::new()
            $image.BeginInit()
            $image.CacheOption='OnLoad'
            $image.UriSource=[Uri]::new($Artwork)
            $image.EndInit()
            $page.FindName('BackgroundShot').Source=$image
        } catch {Write-Verbose $_.Exception.Message}
    }
    # The optional launcher override is independent of the installed resources.
    $shot=$page.FindName('BackgroundShot')
    $dir=if($env:SVEA_ARTWORK){$env:SVEA_ARTWORK}else{Join-Path $env:LOCALAPPDATA 'Sveakungen Arcade\Artwork\hotdex'}
    $backdrop=$window.FindName('Backdrop')
    if(!$backdrop){$backdrop=[Windows.Controls.Border]::new()}
    $pictures=[Collections.Generic.List[Windows.Controls.Image]]::new()
    $original=$shot.Source
    $oldBrush=if($backdrop){$backdrop.Background}
    if($env:SVEA_HIDE_DEFAULTS -eq '1'){$original=$null;$oldBrush=$null}
    $reload={
        $override=$null
        $shot.Source=$original
        if($backdrop){$backdrop.Background=$oldBrush}
        foreach($key in @('launcher','settings')){
            $custom=Join-Path $dir ($key+'.png')
            if(![IO.File]::Exists($custom)){continue}
            try {
                $bmp=[Windows.Media.Imaging.BitmapImage]::new()
                $bmp.BeginInit()
                $bmp.CreateOptions='IgnoreImageCache'
                $bmp.CacheOption='OnLoad'
                $bmp.UriSource=[Uri]::new($custom)
                $bmp.EndInit()
                $bmp.Freeze()
                if($key -eq 'launcher'){$shot.Source=$bmp}
                elseif($backdrop){
                    $fill=[Windows.Media.ImageBrush]::new($bmp)
                    $fill.Stretch='UniformToFill'
                    $backdrop.Background=$fill
                    $override=$bmp
                }
            }catch{Write-Verbose $_.Exception.Message}
        }
        foreach($picture in $pictures){$picture.Source=if($override){$override}else{$shot.Source}}
    }.GetNewClosure()
    & $reload
    $artButton=[Windows.Controls.Button]::new()
    $artButton.Content='Artwork'
    $artButton.HorizontalAlignment='Right'
    $artButton.VerticalAlignment='Top'
    $artButton.Margin='0,14,16,0'
    $artButton.Width=112
    $artButton.Height=38
    $artButton.Background='#ED151822'
    $artButton.Foreground='White'
    $artButton.BorderBrush='#687180'
    $artButton.FontSize=15
    $artMenu=[Windows.Controls.ContextMenu]::new()
    $artMenu.PlacementTarget=$artButton
    $artMenu.Placement='Bottom'
    $artKeys=@('launcher')
    if($backdrop){$artKeys+='settings'}
    foreach($slot in $artKeys){
        foreach($remove in @($false,$true)){
            $item=[Windows.Controls.MenuItem]::new()
            $item.Header=if($remove){"Reset $slot image"}else{"Choose $slot image..."}
            $item.Add_Click({
                try{
                    $dest=Join-Path $dir ($slot+'.png')
                    if($remove){
                        if([IO.File]::Exists($dest)){[IO.File]::Delete($dest)}
                    }else{
                        $picker=[Microsoft.Win32.OpenFileDialog]::new()
                        $picker.Filter='Pictures|*.png;*.jpg;*.jpeg;*.bmp'
                        if(!$picker.ShowDialog($window)){return}
                        $photo=[Windows.Media.Imaging.BitmapImage]::new()
                        $photo.BeginInit()
                        $photo.CacheOption='OnLoad'
                        $photo.CreateOptions='IgnoreImageCache'
                        $photo.UriSource=[Uri]::new($picker.FileName)
                        $photo.EndInit()
                        $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
                        $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($photo))
                        [void][IO.Directory]::CreateDirectory($dir)
                        $temp=$dest+'.'+[guid]::NewGuid().ToString('N')
                        try{
                            $fs=[IO.File]::Create($temp)
                            try{$encoder.Save($fs)}finally{$fs.Dispose()}
                            if([IO.File]::Exists($dest)){[IO.File]::Replace($temp,$dest,$temp+'.bak');[IO.File]::Delete($temp+'.bak')}
                            else{[IO.File]::Move($temp,$dest)}
                        }finally{if([IO.File]::Exists($temp)){[IO.File]::Delete($temp)}}
                    }
                    & $reload
                }catch{[void][Windows.MessageBox]::Show($_.Exception.Message,'Artwork')}
            }.GetNewClosure())
            [void]$artMenu.Items.Add($item)
        }
    }
    $artButton.ContextMenu=$artMenu
    $artButton.Add_Click({
        $artMenu.IsOpen=$true
    }.GetNewClosure())
    $resetArt=[Windows.Controls.Button]::new()
    $resetArt.Content='Reset art'
    $resetArt.Add_Click({
        $artMenu.Items[1].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
    }.GetNewClosure())
    $row=$page.FindName('ArtActions')
    foreach($choice in $artButton,$resetArt){
        $choice.Style=$page.FindResource('Action')
        $choice.Width=132
        $choice.Height=32
        $choice.Margin='0,0,10,0'
        $choice.FontSize=14
        $choice.Foreground='#DED5FA'
        $choice.Background='#201F36'
        $choice.BorderBrush='#494463'
        [void]$row.Children.Add($choice)
    }

    # Keep the original controls, keyboard handlers and dynamic updater labels.
    $buttons=@($panel.Children | Where-Object {$_ -is [Windows.Controls.Button]})
    foreach($btn in $buttons){
        if($btn.Name -and !$Window.FindName($btn.Name)){
            $Window.RegisterName($btn.Name,$btn)
        }
        $panel.Children.Remove($btn)
        $slot='Tools'
        $btn.Style=$page.FindResource('Action')
        $btn.Padding='6,0'
        $btn.Margin='2,0,2,0'
        $btn.Height=44
        $btn.MinWidth=0
        $btn.FontSize=15
        $btn.HorizontalAlignment='Stretch'
        if($btn.Name -in 'Play','Arcade'){
            $slot='Start'
            $btn.Height=53
            $btn.Margin='0'
            $btn.Content='▷   Play Arcade'
            $btn.Background='#FF82BB'
            $btn.Foreground='#101114'
            $btn.FontSize=18
            $btn.BorderBrush='#FFD2E7'
        } elseif($btn.Name -in 'Options','Quit','Updates','Achievements','ModelViewer','PlayLogged'){
            $slot=if($btn.Name -eq 'Quit'){'Exit'}else{'Navigation'}
            $btn.Style=$page.FindResource('Nav')
            $btn.Height=46
            $btn.Margin='4,0'
            $btn.Padding='9,0'
            if($btn.Name -eq 'Options'){$btn.Content='⚙   Settings'}
            if($btn.Name -eq 'Quit'){$btn.Content='Quit    ×'}
            if($btn.Name -eq 'PlayLogged'){$btn.Content='Frame logging';$btn.ToolTip='Play with frame logging'}
        } elseif($btn.Name -eq 'GameLibrary'){$btn.Content='Game Library'}
        [void]$page.FindName($slot).Children.Add($btn)
    }
    $optionsButton=$Window.FindName('Options')
    $page.FindName('DisplayCard').Add_Click({
        $optionsButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    }.GetNewClosure())
    $summary=$page.FindName('DisplaySummary')
    $modeBox=$Window.FindName('DisplayMode')
    $resolutionBox=$Window.FindName('Resolution')
    $refreshSummary={
        $values=foreach($box in @($resolutionBox,$modeBox)){
            if($box -and $box.Text){$box.Text}
            elseif($box -and $box.SelectedItem){$box.SelectedItem.Content}
        }
        $summary.Text=if($values){$values -join '   /   '}else{'Resolution & window mode'}
    }.GetNewClosure()
    $page.Add_IsVisibleChanged({ & $refreshSummary }.GetNewClosure())
    & $refreshSummary
    $coffee=$Window.FindName('CoffeeLink')
    if($coffee){
        $coffee.Parent.Children.Remove($coffee)
        $coffee.Margin='0'
        [void]$page.FindName('Support').Children.Add($coffee)
    }
    $binding=[Windows.Data.Binding]::new('Visibility')
    $binding.Source=$panel
    [void]$page.SetBinding([Windows.UIElement]::VisibilityProperty,$binding)
    $frame=$Window.FindName('SindenFrame')
    [void]$Window.Content.Children.Add($page)
    # Reuse the game's live settings controls and navigation.
    $views=@(
        @{Node='OptionsPage';Title='Settings';Actions='OptionsBack Save SavePlay'}
        @{Node='GraphicsPage';Title='Graphics';Actions='GraphicsBack'}
        @{Node='MousePage';Title='Mouse / Aim';Actions='MouseBack'}
        @{Node='DevicesPage';Title='Input devices';Actions='DevicesBack'}
        @{Node='BindingsPage';Title='Key bindings';Actions='BindingsBack'}
        @{Node='ArcadePage';Title='Arcade rules';Actions='ArcadeBack'}
        @{Node='AudioPage';Title='Audio';Actions='AudioBack'}
    )
    foreach($view in $views){
        $skin=[Windows.Markup.XamlReader]::Parse(@'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Background="#0B0C18" TextElement.FontFamily="Segoe UI" TextElement.Foreground="White">
 <Grid.Resources>
  <Style x:Key="Command" TargetType="Button">
   <Setter Property="Background" Value="#292743"/><Setter Property="Foreground" Value="White"/>
   <Setter Property="FontFamily" Value="Segoe UI Semibold"/><Setter Property="FontSize" Value="16"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="Button">
     <Border x:Name="Frame" CornerRadius="7" Background="{TemplateBinding Background}" BorderBrush="#41434D" BorderThickness="1" Padding="8,0">
      <Viewbox StretchDirection="DownOnly"><ContentPresenter RecognizesAccessKey="True"/></Viewbox>
     </Border>
     <ControlTemplate.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Frame" Property="BorderBrush" Value="#FFD2E7"/></Trigger>
      <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Frame" Property="BorderBrush" Value="#FFD2E7"/><Setter TargetName="Frame" Property="BorderThickness" Value="2"/></Trigger>
      <Trigger Property="IsPressed" Value="True"><Setter Property="Opacity" Value=".72"/></Trigger>
      <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value=".45"/></Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>
 </Grid.Resources>
 <Viewbox>
  <Canvas Width="1080" Height="694">
   <Border Width="1080" Height="73" Background="#0E0F1D" BorderBrush="#34324C" BorderThickness="0,0,0,1"/>
   <StackPanel Canvas.Left="31" Canvas.Top="22" Orientation="Horizontal">
    <Path Fill="#CB377A" Margin="0,0,-6,0" Data="M0,0 H8 L18,14 8,28 H0 L10,14 Z"/>
    <Path Fill="#FF82BB" Margin="0,0,-6,0" Data="M0,0 H8 L18,14 8,28 H0 L10,14 Z"/>
    <Path Fill="#FFD2E7" Data="M0,0 H8 L18,14 8,28 H0 L10,14 Z"/>
   </StackPanel>
   <TextBlock Canvas.Left="86" Canvas.Top="15" Text="HOTD EX" FontFamily="Segoe UI Black" FontSize="18" Foreground="White"/>
   <TextBlock Canvas.Left="87" Canvas.Top="40" Text="A R C A D E" FontSize="11" Foreground="#FF82BB"/>
   <Border Canvas.Left="228" Width="123" Height="73" BorderBrush="#FF82BB" BorderThickness="0,0,0,3">
    <TextBlock Text="Settings" VerticalAlignment="Center" HorizontalAlignment="Center" FontFamily="Segoe UI Semibold" FontSize="17" Foreground="#FF82BB"/>
   </Border>
   <Button x:Name="PickPicture" Canvas.Left="758" Canvas.Top="16" Width="150" Height="41" Content="Settings art" Style="{StaticResource Command}"/>
   <Button x:Name="ResetPicture" Canvas.Left="919" Canvas.Top="16" Width="129" Height="41" Content="Reset art" Style="{StaticResource Command}"/>
   <StackPanel x:Name="Rail" Canvas.Left="32" Canvas.Top="95" Width="274">
    <Grid Height="145" Background="#20212A" ClipToBounds="True">
     <Image x:Name="Picture" Stretch="UniformToFill"/>
     <Border><Border.Background><LinearGradientBrush StartPoint="0,0" EndPoint="0,1"><GradientStop Color="#00101114" Offset="0.2"/><GradientStop Color="#FA101114" Offset="1"/></LinearGradientBrush></Border.Background></Border>
     <TextBlock Text="The House of the Dead EX" Foreground="White" FontFamily="Segoe UI Black" FontSize="18" Margin="13,0,6,14" VerticalAlignment="Bottom"/>
    </Grid>
    <TextBlock Text="ARCADE   /   SETTINGS" Foreground="#FF82BB" FontSize="12" FontWeight="SemiBold" Margin="0,20,0,12"/>
    <StackPanel x:Name="Links"/>
    <Viewbox x:Name="Tools" Width="274" MaxHeight="298" StretchDirection="DownOnly" Margin="0,8,0,0"/>
    <TextBlock x:Name="Feedback" TextWrapping="Wrap" Foreground="#CBD1E0" FontSize="14" Margin="0,12,0,0"/>
   </StackPanel>
   <Border x:Name="Card" Canvas.Left="330" Canvas.Top="95" Width="718" Height="511" CornerRadius="12" Background="#191A2B" BorderBrush="#383944" BorderThickness="1" Padding="22,16">
    <DockPanel>
     <TextBlock x:Name="Heading" DockPanel.Dock="Top" FontFamily="Segoe UI Semibold" FontSize="25" Foreground="White" Margin="0,0,0,14"/>
     <Grid x:Name="Body"/>
    </DockPanel>
   </Border>
   <Border x:Name="Divider" Canvas.Left="32" Canvas.Top="622" Width="1016" Height="1" Background="#383944"/>
   <StackPanel x:Name="Commands" Canvas.Left="32" Canvas.Top="637" Orientation="Horizontal"/>
  </Canvas>
 </Viewbox>
</Grid>
'@)
        [void]$pictures.Add($skin.FindName('Picture'))
        $skin.FindName('PickPicture').Add_Click({
            $artMenu.Items[2].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
        }.GetNewClosure())
        $skin.FindName('ResetPicture').Add_Click({
            $artMenu.Items[3].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
        }.GetNewClosure())
        $body=$skin.FindName('Body')
        $card=$skin.FindName('Card')
        $heading=$skin.FindName('Heading')
        $heading.Text=$view.Title
        $section=$Window.FindName($view.Node)
        $section.Parent.Children.Remove($section)
        $visibility=[Windows.Data.Binding]::new('Visibility')
        $visibility.Source=$section
        [void]$skin.SetBinding([Windows.UIElement]::VisibilityProperty,$visibility)
        if($view.Wide){
            $skin.FindName('Rail').Visibility='Collapsed'
            $skin.FindName('Divider').Visibility='Collapsed'
            $heading.Visibility='Collapsed'
            [Windows.Controls.Canvas]::SetLeft($card,32)
            $card.Width=1016
            $card.Height=575
            $card.Padding='0'
            $section.Margin='0'
            $section.Background='#191A2B'
            $section.BorderBrush='#383944'
            [void]$body.Children.Add($section)
        }else{
            $stack=if($section -is [Windows.Controls.ScrollViewer]){$section.Content}else{$section}
            foreach($item in $stack.Children){
                if($item -is [Windows.Controls.TextBlock] -and $item.FontSize -ge 21 -and !$item.Name){
                    $item.Visibility='Collapsed'
                    break
                }
            }
            foreach($group in 'Links','Actions'){
                if(!$view[$group]){continue}
                $side=$group -eq 'Links'
                $holder=if($side){$skin.FindName('Links')}else{$skin.FindName('Commands')}
                $choices=$view[$group].Split(' ')
                foreach($id in $choices){
                    $command=$Window.FindName($id)
                    $command.Parent.Children.Remove($command)
                    $command.Style=$skin.FindResource('Command')
                    $command.HorizontalAlignment='Stretch'
                    $command.Width=if($side){274}else{[math]::Floor(1028/$choices.Count)-12}
                    $command.Margin=if($side){'0,0,0,7'}else{'0,0,12,0'}
                    $command.Height=if($side){44}else{46}
                    $command.FontSize=16
                    $command.Background='#292743'
                    $command.Foreground='White'
                    if(!$side -and $choices.Count -gt 1 -and $id -eq $choices[-1]){
                        $command.Background='#FF82BB'
                        $command.Foreground='#101114'
                    }
                    [void]$holder.Children.Add($command)
                }
            }
            if($view.Tools){
                $tool=$Window.FindName($view.Tools)
                $tool.Parent.Children.Remove($tool)
                $tool.Margin='0'
                $skin.FindName('Tools').Child=$tool
            }
            if($section -is [Windows.Controls.ScrollViewer]){
                [void]$body.Children.Add($section)
            }else{
                $scroll=[Windows.Controls.ScrollViewer]::new()
                $scroll.VerticalScrollBarVisibility='Auto'
                $scroll.HorizontalScrollBarVisibility='Disabled'
                $scroll.Focusable=$false
                $scroll.Content=$section
                [void]$body.Children.Add($scroll)
            }
        }
        $info=$skin.FindName('Links')
        foreach($name in 'ContextTitle','ContextText'){
            $line=[Windows.Controls.TextBlock]::new()
            $line.TextWrapping='Wrap'
            $line.Foreground=if($name -eq 'ContextTitle'){'#FF82BB'}else{'#FEFDFA'}
            $line.FontSize=if($name -eq 'ContextTitle'){18}else{14}
            $line.Margin='0,4,0,6'
            $binding=[Windows.Data.Binding]::new('Text')
            $binding.Source=$Window.FindName($name)
            [void]$line.SetBinding([Windows.Controls.TextBlock]::TextProperty,$binding)
            [void]$info.Children.Add($line)
        }
        [Windows.Controls.Panel]::SetZIndex($skin,10)
        [void]$Window.Content.Children.Add($skin)
    }
    & $reload
    if($frame){[Windows.Controls.Panel]::SetZIndex($frame,100)}
}
    if(!$InGame){Set-ArcadeHome $window $background}
    if($Inspect){& $Inspect $window $ui $showPage $saveSettings $loadSettings;if($InGame){return [int]$session.Result};return}
    $focusFirstControl={if($session.Page -eq 'MainPage'){[void]$ui.Play.Focus()}else{[void]$ui.Resolution.Focus()}}
    if($InGame){$window.Add_Loaded($focusFirstControl)}else{$window.Add_ContentRendered($focusFirstControl)}
    [void]$window.ShowDialog()
    if($InGame){return [int]$session.Result}
}
