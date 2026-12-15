# HOTD EX v1.1.9

This Windows update improves how the launcher hands off a finished update to the installer.

- A slow confirmation no longer uses up the time allotted for the launcher to close.
- Separate messages explain whether confirmation was missing or the launcher process stayed open.
- The installer releases its lock before displaying an error and avoids opening a second launcher on failure.

The installer still waits for approval and for the launcher to exit before replacing files. These changes apply to future updates once this version is installed.

Use **Updates > Download and install**. If your current updater stalls, close the launcher and run **Setup.cmd** from a freshly extracted release ZIP with your original game data and existing installation folder.
