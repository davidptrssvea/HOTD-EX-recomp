# HOTD EX v1.1.19 for Windows

Setup now works in folders with square brackets, including paths such as `Arcade [Games]`. This fixes two installation failures in both Standard and No-Artwork.

- Windows PowerShell can download and verify the build tools in these folders.
- CMake can find the compiler and game target during step 5 of 6. This fixes `ninja: error: unknown target 'hotdex'`. Setup uses temporary paths and leaves your original folders in place.

## How to retry

In Sveakungen Arcade, choose **Download & run setup** again. For a standalone installation, extract the new Local Builder ZIP into a fresh folder and run **Setup.cmd**. Select your original game files, the same destination and the same tool storage option. You can keep the brackets.

Working installations do not need a rebuild for this fix. The game and controls are unchanged. No game files are included.
