# HOTD EX v1.1.12

- The Windows launcher has a new arcade home screen with a dedicated Play button, quick access to settings and a pink accent. Setup creates the background from your supported game dump.
- Setup now accepts folders by drag and drop. For a portable copy, run **Setup.cmd**, select the extracted dump and a writable destination, then check **Portable installation**. You can also use **-Portable** with **-DumpPath** and **-InstallDir**.
- Portable installations keep the game library inside the installation folder. Close the game and move the entire folder, including **portable.flag** and **Local**. Setup may still cache tools and logs on the host PC.

Use the built-in updater for an existing installation or extract the Local Builder ZIP and run **Setup.cmd**. Game files are not included.
