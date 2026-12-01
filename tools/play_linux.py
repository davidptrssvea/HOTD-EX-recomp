#!/usr/bin/env python3
"""Start a locally compiled Linux Arcade installation."""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import resource
import sys


def main():
    root = Path(__file__).resolve().parent
    with (root / ".hotd-linux.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise ValueError("A build or game is already using this installation.") from None
        record = json.loads((root / "linux-build.json").read_text())
        data = root / record["game_directory"]
        elf_dir = data / "elf"
        for name, expected in record["inputs"].items():
            with (data / name).open("rb") as stream:
                sha = hashlib.file_digest(stream, "sha256").hexdigest()
            if sha != expected:
                raise ValueError(f"{name} differs from the verified arcade build. Run the Linux builder again.")
        config = elf_dir / "lindbergh.ini"
        settings = {}
        for line in config.read_text(encoding="utf-8-sig").splitlines():
            key, sep, value = line.partition("#")[0].partition("=")
            if sep:
                settings[key.strip()] = value.strip()
        width = int(settings.get("width", "1360"))
        height = int(settings.get("height", "768"))
        if not (320 <= width <= 8192 and 240 <= height <= 4320):
            raise ValueError(f"Check width and height in {config}")
        env = os.environ | {
            "TEA_DIR": str(data),
            "LINDBERGH_WIDTH": str(width),
            "LINDBERGH_HEIGHT": str(height),
            "LINDBERGH_WINDOW": f"{width}x{height}",
            "LINDBERGH_SETTINGS_FILE": str(config),
            "LINDBERGH_NVRAM": str(root / "lindbergh_nvram.bin"),
            "HOTD4_SETTINGS_DIR": str(root),
        }
        env.setdefault("LINDBERGH_GAMEPAD", settings.get("gamepad", "0"))
        soft, hard = resource.getrlimit(resource.RLIMIT_STACK)
        target = 256 * 1024**2
        if soft != resource.RLIM_INFINITY and soft < target:
            limit = target if hard == resource.RLIM_INFINITY else min(target, hard)
            resource.setrlimit(resource.RLIMIT_STACK, (limit, hard))
        binary = root / record["target"]
        os.set_inheritable(lock.fileno(), True)
        os.chdir(elf_dir)
        os.execve(binary, [binary, data / record["elf"]], env)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError) as error:
        sys.exit(f"Linux launcher: {error}")
