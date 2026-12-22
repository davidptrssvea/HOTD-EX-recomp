# HOTDEX v1.1.15

## Windows portable build tools

- **Standard** keeps the build tools and Setup logs in %LOCALAPPDATA%\HOTDEX-Builder.
- **Portable installation** keeps them in HOTDEX-PC\HOTDEX-Builder by default.
- **Shared Portable** uses HOTD4-Builder beside the game folder. HOTD4, Special and EX can reuse one toolchain when their installation folders have the same parent. Run one Setup or update at a time.

Setup remembers the choice in the portable game folder. Updates resolve it relative to the current location. Move the shared folder with your games to reuse it on another drive. Only share tools between installations you trust.

Existing portable installations without a saved choice use the cache inside the installation on the next build. To choose shared storage, run Setup with the original dump and select the existing installation folder. Changing location does not move or delete an old cache. Missing tools are downloaded on the next build. The cache is optional for playing.

For unattended Setup use -Portable or -BuilderMode Shared. An explicit -ToolchainPath overrides the toolchain for that run only.
