# HOTD EX native Linux preview 1

Build and run HOTD EX Arcade directly on x86-64 Linux. The builder checks the user's extracted arcade dump and compiles locally with SDL2, OpenGL and OpenAL. The installed **Play HOTD EX** script starts the game without Wine or PowerShell.

- Use the mouse and keyboard or enable SDL gamepad aiming in the installed `lindbergh.ini`.
- The installation keeps its settings and cabinet save on subsequent builds.

EX translates the original NVIDIA assembly shaders for desktop OpenGL and limits the number of shader programs it keeps in memory. The first launch can spend about a minute on the initialization screen.

See [Linux setup](https://github.com/davidptrssvea/HOTD-EX-recomp/blob/v1.1.8-linux.1/LINUX.md) for dependencies, installation, settings and controls.
