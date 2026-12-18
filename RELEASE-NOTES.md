# HOTD EX v1.1.10

**Low Latency Mode** is now available on Windows desktop. Open the launcher's input settings, tick **Low Latency Mode** next to V-Sync, save and restart the game. The choice is saved and defaults to off. VR timing is unchanged.

The runtime checks for fresh input just before the game reads the cabinet controls. Median time from a scheduled simulated mouse press to that read fell from **12.3 ms to 8.3 ms** in our local test (87 presses with the mode off, 87 with it on, targeting 60 fps). This measures software input timing only. Physical light gun and display latency are outside the test.

Use the built-in updater or download the Local Builder ZIP. You still need your own arcade dump.
