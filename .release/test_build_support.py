import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
from build_support import cmake_paths


class CMakePathTests(unittest.TestCase):
    def test_existing_cache_for_plain_paths(self):
        root, prefix = Path("builder"), Path("tools/mingw64")
        with cmake_paths(root, prefix) as paths:
            self.assertEqual(paths, (root / "source", root, prefix))

    def test_arcade_and_portable_paths(self):
        with TemporaryDirectory() as folder:
            base = Path(folder)
            for builder, toolchain in [
                ('Arcade [user]', 'tools'),
                ('builder', 'HOTD 4 [2005] [Sega]'),
                ('Arcade [user]', 'HOTD 4 [2005] [Sega]'),
            ]:
                root, prefix = base / builder, base / toolchain / 'mingw64'
                for d in (root / 'source', prefix):
                    d.mkdir(parents=True, exist_ok=True)
                    (d / 'original').write_text('kept')
                with self.subTest(builder=builder, toolchain=toolchain):
                    with self.assertRaisesRegex(RuntimeError, 'cancelled'):
                        with cmake_paths(root, prefix) as (src, work, tools):
                            for path in (src, work, tools):
                                self.assertNotRegex(str(path), r'[\[\]]')
                            for d in (src, tools):
                                self.assertEqual((d / 'original').read_text(), 'kept')
                            (work / 'CMakeCache.txt').write_text('temporary')
                            raise RuntimeError('cancelled')
                    self.assertFalse(work.exists())
                    for d in (root / 'source', prefix):
                        self.assertEqual((d / 'original').read_text(), 'kept')

    def test_copy_if_junctions_unavailable(self):
        with TemporaryDirectory() as folder:
            root = Path(folder) / '[builder]'
            src = root / 'source'
            src.mkdir(parents=True)
            (src / 'input.c').write_text('original')
            with patch.dict(sys.modules, {'_winapi': None}):
                with cmake_paths(root, Path(folder)) as (copy, work, tools):
                    self.assertEqual((copy / 'input.c').read_text(), 'original')
                    (copy / 'input.c').write_text('changed')
            self.assertFalse(work.exists())
            self.assertEqual((src / 'input.c').read_text(), 'original')


if __name__ == '__main__':
    unittest.main()
