# The House of the Dead EX Windows Local Builder

## Verifying Windows downloads

Microsoft Defender SmartScreen may warn about a new or unsigned build. Download from [this project's Releases](https://github.com/davidptrssvea/HOTD-EX-recomp/releases). In PowerShell, run `Get-FileHash .\YOUR-FILE -Algorithm SHA256` with the actual filename and compare it with the matching SHA-256 entry. If it differs, do not run the file.

For files with a GitHub build attestation, use `gh attestation verify .\YOUR-FILE -R davidptrssvea/HOTD-EX-recomp` and check the reported workflow and revision. Older releases may have checksums only. Neither check is a Windows publisher signature or a guarantee of safety.

## Windows portable build tools

- **Standard** keeps the build tools and Setup logs in %LOCALAPPDATA%\HOTDEX-Builder.
- **Portable installation** keeps them in HOTDEX-PC\HOTDEX-Builder by default.
- **Shared Portable** uses HOTD4-Builder beside the game folder. HOTD4, Special and EX can reuse one toolchain when their installation folders have the same parent. Run one Setup or update at a time.

Setup remembers the choice in the portable game folder. Updates resolve it relative to the current location. Move the shared folder with your games to reuse it on another drive. Only share tools between installations you trust.

Existing portable installations without a saved choice use the cache inside the installation on the next build. To choose shared storage, run Setup with the original dump and select the existing installation folder. Changing location does not move or delete an old cache. Missing tools are downloaded on the next build. The cache is optional for playing.

For unattended Setup use -Portable or -BuilderMode Shared. An explicit -ToolchainPath overrides the toolchain for that run only.

## RecompLauncher Easy Setup

Choose your extracted HOTD EX arcade dump in **Easy Setup**. Select disk0 containing elf/hodexRI.elf and fs, or its parent. First setup downloads build tools if needed.
The desktop build and a private copy of the game stay in RecompLauncher's data folder.
**Play** starts the game directly. Updates can rebuild from the retained copy.
RecompLauncher can back up cabinet data and adjust volume, mute and off-screen reload.
Keep the data folder if you move or reinstall the launcher. Standalone Setup still works separately.

## Support the project

Enjoying The House of the Dead EX? If you'd like to help me keep testing controls and fine-tuning the minigames, you can [buy me a coffee on Ko-fi](https://ko-fi.com/sveakungen). Contributions are optional. Thanks for playing and sharing your feedback!

## Gamepad

Choose **Gamepad (P1 + P2)** in **Settings → Input Devices** and save. The first controller is assigned to P1 and the second to P2. Either stick aims. **RT / A** shoots, **X / LB** reloads, **LT / B** presses the pedal and **Menu / Start** joins. Click the left stick to insert a credit. **View / Back** opens the pause menu, where the D-pad navigates and **A** selects.

Build the Windows desktop port on your own PC using your own extracted arcade dump. This package contains source, scripts and launcher UI only. It contains no arcade executable, generated game code, game assets, screenshots, movies, audio, textures, cabinet save or prebuilt game executable.

**v1.1.2:** adds saved desktop V-Sync Off/On under Settings > Graphics. Includes the launcher updater, remembered Setup folders, pause menu, control/lightgun settings and optional arcade Test Menu.

**[Download the Windows builder](https://github.com/davidptrssvea/HOTD-EX-recomp/releases/latest)** Â· [Release notes](RELEASE-NOTES.md) Â· [Test coverage](BUILD-VERIFICATION.md) Â· [Report an issue](https://github.com/davidptrssvea/HOTD-EX-recomp/issues)

Other projects: [HOTD4](https://github.com/davidptrssvea/HOTD4-recomp) and [HOTD4 Special](https://github.com/davidptrssvea/HOTD-4-Special-recomp). Each game requires its own supported dump and installation.


## Display options (v1.1.2)

In **Settings > Graphics**, choose **V-Sync > On** to synchronize desktop presentation with the display. Save and restart the game to apply. Off remains the default. The desktop setting does not alter OpenXR headset timing.

## Install

1. Extract the entire builder ZIP into a short, writable folder, for example `D:\HOTDEX-Builder`. Do not run it inside the ZIP.
2. Run **Setup.cmd** and select your extracted HOTD EX dump (`disk0`, its parent, or `disk0\elf`). A lone ELF is insufficient: the complete `fs` data and both original sound libraries are required.
3. Leave Setup open while it verifies files, obtains its isolated build tools, generates the game code and compiles it locally. Progress and the full setup-log path are shown in the console.
4. Open **HOTDEX-PC\Play HOTD EX.exe**. The fullscreen menu includes Play Arcade, Settings, Arcade Test Menu, Updates and the Game Library.

To choose a different installation or tool-cache location:

```bat
Setup.cmd -DumpPath "D:\My arcade dump" -InstallDir "D:\Games\HOTDEX-PC" -ToolchainPath "D:\HOTDEX-Tools\msys64"
```

The default installation is `HOTDEX-PC` beside Setup. Build tools default to `%LOCALAPPDATA%\HOTDEX-Builder\msys64`. No administrator access, system Python, Git, Visual Studio or separate xz tool is required. The original dump remains unchanged.

## Game Library

Open **Game Library** in the main menu to choose between installed copies of HOTD4, HOTD4 Special, HOTD EX and Scarlet Dawn. **Play** starts the game using its saved settings. **Settings** opens that game's own settings, and **Menu** opens its regular launcher for features such as chapter selection. Older installations may offer **Menu** only. Setup registers each installation for your Windows account. The library also checks nearby folders and remembered Setup locations. Use **Locate installed game...** if an existing installation is missing.

## Supported input

The currently verified HOTD EX executable is **hodexRI.elf**, 9,544,868 bytes, with SHA-256:

```text
6977E02F75DE33C51579AA43EBBDA104B05DC993F83CC98CAC745B8D023D0D14
```

Expected layout:

```text
disk0/
  elf/hodexRI.elf
  elf/librnalindbergh_jr.so
  elf/libcri_soundoutput_lindbergh_jr.so
  fs/compiled/...
  fs/afs/...
  fs/sfd/title_bg.sfd
  ...the rest of the complete fs tree...
```

Both sound libraries are also hash-verified; exact SHA-256 values are in `tools/dump-files.json`. Other ELF revisions or VGA/patched variants are not assumed compatible. Setup reports the actual and expected hash if a required file differs. No game files are downloaded.

## Requirements and setup reliability

- Windows 10/11 **x64**, Windows PowerShell 5.1 and the Windows .NET Framework 4.x C# compiler. Start with Setup.cmd so the correct PowerShell host and process-only execution policy are used.
- Internet for initial official MSYS2/compiler/dependency downloads and the pinned pyelftools wheel. Subsequent runs reuse verified tools and unchanged generated code.

The launcher now includes an original illustration of a haunted carnival in neon pink. Setup no longer needs FFmpeg or a frame from the title movie to create the background. If the illustration is missing, the launcher can still use the old local JPEG.
- Allow roughly **12 GB free space beyond your original dump**, across the tool cache, extracted builder and installed game. The installed data copy alone is approximately 3.4 GB. Leave additional RAM/disk headroom for Windows; compiler workers are limited automatically by available RAM and CPU. Use `-Jobs 1` on a constrained machine.
- Gameplay needs a GPU driver with desktop OpenGL compatibility support. Rendering up to 4K is supported; no minimum CPU/GPU or frame-rate guarantee has been benchmarked. This builder targets the Windows desktop version; it does not advertise tested VR support for EX.
- Short writable local paths work best. Setup checks conflicting paths, write access and available space, and locks against simultaneous builds using the same builder, tool cache or install folder.

The official self-extracting MSYS2 archive is checked against its pinned size and SHA-256. Failed downloads are retried using an official mirror; checks are never bypassed. Missing compiler/header/Python dependencies are checked and repaired. pyelftools is obtained from a pinned, hash-verified wheel without relying on the removed MINGW64 pyelftools package or modifying system Python. DLL dependencies are resolved recursively from the chosen toolchain, including the dynamically loaded SDL3 runtime when MSYS2 selects sdl2-compat. See BUILD-VERIFICATION.md for tested coverage.

## Menu, controls and direct start

The launcher matches the HOTD4/Special menu style. Settings cover resolution (including custom sizes), fullscreen/windowed mode, MSAA Off/2x/4x, anisotropic filtering, mouse input/sensitivity/capture, extra crosshair, off-screen reload, sound and volume. The 3D scene renders at the selected resolution; original textures, video and HUD retain their original source detail. MSAA 8x is capped to 4x because it produced a black image in the tested EX configuration.

Default controls: **5 / 1** coin/start P1, **6 / 2** coin/start P2, **left mouse** shoot, **right mouse** reload/offscreen, **Space** pedal/action. **Start** skips logos, attract/story movies and minigame instructions, with an early press queued while loading finishes. **F1** releases/captures the mouse; **F2** toggles the extra mouse crosshair; **Alt+Enter / F11** toggles fullscreen. Game-native aiming indicators are separate.

Use **Settings.cmd** to open settings directly. **Play HOTD EX (Direct).cmd**, or `"D:\Games\HOTDEX-PC\Play HOTD EX.exe" --no-launcher`, starts with saved settings without the menu. `--skip-launcher` is an alias; `--settings` opens Settings. English and existing Swedish app-folder start files are included.

## Updating and keeping your data

Extract the new builder and rerun Setup with the same original dump and your **existing installation folder**:

```bat
Setup.cmd -InstallDir "D:\Games\HOTDEX-PC"
```

Your `HOTDEX_Recomp\lindbergh.ini`, control/calibration values, cabinet save and existing local menu background are preserved. Game data and program files are refreshed locally. Close the game before updating. Keep the whole installed HOTDEX-PC folder together.

After a successful build you may delete the extracted builder (including its local `build` and `generated` folders) and `%LOCALAPPDATA%\HOTDEX-Builder` tool cache. Gameplay does not need them. Keep your original complete arcade dump and installed game folder for future updates. A new builder can download the tools again.

## Troubleshooting

- Standard Setup logs: `%LOCALAPPDATA%\HOTDEX-Builder\Logs`. Game launch log: `HOTDEX-PC\HOTDEX_Recomp\hotdex-last-run.log`. Share the error and relevant log when reporting a problem; do not upload your dump or generated game code.
- Retry Setup after a network failure. Valid cached downloads are reused; an HTML/error page or truncated archive is rejected by size/hash checks.
- `Setup.cmd -RepairTools` preserves the previous MSYS2 cache and creates a fresh cache. It requires downloads. `-NoDownload` is available once all required tools and the verified Python wheel/module cache are present.
- `Setup.cmd -DumpPath "D:\My dump" -ValidateOnly` verifies the source package and required dump files without building/installing. It still writes a diagnostic setup log.
- If the menu illustration is missing, run Setup again to restore the bundled PNG.
- Do not change the system execution policy. The supplied launchers use `-ExecutionPolicy Bypass` for their own PowerShell process only.

## Source and licenses

The Lindbergh runtime, pcrecomp lifter and port source/licenses are under `source`. Setup generates game-specific C and library images from your verified files locally; generated code belongs to your installation/build and must not be redistributed. Dependency license notices are copied into the installed `HOTDEX_Recomp\licenses` folder. Package integrity checks detect accidental changes; they are not a substitute for obtaining this builder from a trusted source.

## Menu updates

The main menu checks GitHub for the latest stable release in the background. Open **Updates** to read the release notes and choose whether to download and install a newer version. Setup verifies the package and builds the update locally from the arcade dump in your installation. The menu reopens after installation.

The update replaces the launcher and runtime files. It keeps settings, control/device profiles, cabinet saves and the existing game dump. The update folder beside the installation holds the Setup log and the previous versions of replaced files. Internet access and free disk space for a local build are required.

To add the updater to an installation from an earlier release, run this builder's Setup and select the existing installation folder. Close the game before updating. The updater is available from the launcher; it is hidden while the game is paused.

## Remembered Setup folders

Manual Setup remembers your last successfully used **arcade dump** and **installation** folders, separately for HOTD4, Special and EX. Both paths are shown in the opening dialog; edit them or use **Browse** beside either field. Cancelled/failed builds and validation-only runs do not replace the last successful choices. Explicit command-line paths still take precedence, and the launcher updater remains automatic and does not change this history.

Folder history is stored locally in `%LOCALAPPDATA%\HOTD-Setup\Normal.json`, `Special.json` or `EX.json`. It contains paths only. A deleted/moved dump can be replaced using Browse; a corrupt history file falls back to the usual defaults. Settings and cabinet saves remain in your installed game folder.

## Portable installation on Windows

Run **Setup.cmd**, select the extracted game dump and a writable destination, then check **Portable installation**. For unattended setup, pass `-Portable` with `-DumpPath` and `-InstallDir`. Keep the entire installation folder together, including `portable.flag` and `Local`. Start the installed launcher after moving the folder. The portable game library is separate from the Windows library. Use Locate again for games on other drives if their drive letters change.

Windows may still use temporary files on the host. See [Windows portable build tools](#windows-portable-build-tools) for cache and log locations.
