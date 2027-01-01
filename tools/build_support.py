"""Progress and resource limits shared by the two local Windows builders."""
import ctypes
from contextlib import ExitStack, contextmanager
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time


def _cmake_view(target, alias, stack):
    # CMake globs both games/* and its own compiler detection modules.
    # Use a private, short name for each affected tree, never rename it.
    if not any(c in str(target) for c in '[]'):
        return target
    try:
        import _winapi
        _winapi.CreateJunction(os.fspath(target).replace('/', '\\'),
                               os.fspath(alias).replace('/', '\\'))
    except (ImportError, AttributeError, OSError):
        # Network shares and some volumes cannot be junction targets.
        if os.path.lexists(alias):
            raise
        print('Copying a temporary CMake input tree:', target, flush=True)
        shutil.copytree(target, alias)
    else:
        stack.callback(alias.rmdir)  # unlink the junction without following it
    return alias


@contextmanager
def cmake_paths(root, prefix):
    if not any(c in str(p) for p in (root, prefix) for c in '[]'):
        yield root / 'source', root, prefix
        return
    print('Using temporary CMake paths for folders with square brackets.', flush=True)
    for folder in (tempfile.gettempdir(), os.getenv('LOCALAPPDATA'), os.getenv('TMP')):
        if folder and Path(folder).is_absolute() and not any(c in folder for c in '[];'):
            break
    else:
        raise ValueError('Set TEMP to a writable folder without square brackets or semicolons.')
    with tempfile.TemporaryDirectory(prefix='hotdex-', dir=folder) as temp:
        work = Path(temp)
        with ExitStack() as stack:
            src = _cmake_view(root / 'source', work / 'src', stack)
            tools = _cmake_view(prefix, work / 'tools', stack)
            yield src, work, tools


def available_memory():
    if os.name != 'nt':
        return None
    class Memory(ctypes.Structure):
        _fields_ = [('length', ctypes.c_uint32), ('load', ctypes.c_uint32)] + [
            (name, ctypes.c_uint64) for name in (
                'total', 'available', 'page_total', 'page_available',
                'virtual_total', 'virtual_available', 'extended')]
    memory = Memory()
    memory.length = ctypes.sizeof(memory)
    return memory.available if ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(memory)) else None


def build_jobs(requested=0, memory=None, cpus=None):
    if requested < 0:
        raise ValueError('--jobs must be zero (automatic) or a positive number.')
    if requested:
        return min(requested, 16)
    memory = available_memory() if memory is None else memory
    cpus = (os.cpu_count() or 1) if cpus is None else cpus
    # Lifted units can be large. Leave 2 GiB for Windows and ~1.5 GiB per job.
    limit = max(1, (memory - 2 * 1024**3) // (1536 * 1024**2)) if memory is not None else 2
    return max(1, min(cpus, limit, 8))


def run(args, cwd=None, stdout=None):
    command = list(map(str, args))
    print('+ ' + ' '.join(command), flush=True)
    started = time.monotonic()
    with subprocess.Popen(command, cwd=cwd, stdout=stdout) as process:
        while True:
            try:
                code = process.wait(timeout=20)
                break
            except subprocess.TimeoutExpired:
                print(f'Still working: {Path(command[0]).name} ({int(time.monotonic()-started)} seconds). Please keep Setup open.', flush=True)
        if code:
            raise subprocess.CalledProcessError(code, command)
