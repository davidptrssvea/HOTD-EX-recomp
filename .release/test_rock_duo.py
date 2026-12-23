"""HOTD EX #2. Exercise the generated audience initializer with a mock texture loader."""
import hashlib
from pathlib import Path
import struct
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1] / "source/lindberghrecomp"
sys.path.insert(0, str(ROOT))
from tools.elf.elf32 import Elf32
from tools.recomp.driver import load_lifter, make_lifter_class, recompile

def test(path):
    if hashlib.sha256(path.read_bytes()).hexdigest() != '6977e02f75de33c51579aa43ebbda104b05dc993f83cc98cac745b8d023d0d14':
        raise ValueError('Use the supported hodexRI.elf')
    elf = Elf32(str(path))
    addr = 0x08287B62
    # Verify unrelated register jumps retain their normal dispatcher.
    lift = load_lifter()
    lift.IMAGE_BASE = elf.image_base
    x = make_lifter_class(lift, elf.plt_map())(str(path), elf.image_size, elf.read_va)
    body = elf.read_va(addr, elf.functions()[addr][0])
    for offset, value in ((0x08287b7c, 1), (0x08287b7c, 3), (0x08287b75, 255)):
        changed = bytearray(body)
        changed[offset - addr] = value
        x.lift_function(bytes(changed), addr)
        assert 0x08287b83 not in x.jumptables, 'unrelated jump became a switch'
    with tempfile.TemporaryDirectory() as work:
        d = Path(work)
        recompile(str(path), work, [addr])
        # Include the project's real CPU and arithmetic helpers, without the rest of SDL.
        rt = (ROOT / 'src/runtime/lindbergh_rt.h').read_text(encoding='utf-8')
        ops = '\n'.join(l for l in rt.splitlines() if l.startswith('static inline uint32_t nf_'))
        (d / 'lindbergh_rt.h').write_text('#include "cpu.h"\n' + ops +
            '\nvoid dispatch(CPU*, uint32_t);\nvoid dispatch_jmp(CPU*, uint32_t);\n')
        initial = []
        for table in (0x0850B458, 0x084FD1C0):
            for i, v in enumerate(struct.unpack('<5I', elf.read_va(table, 20))):
                initial.append('wr32(%d, %d);' % (table + 4*i, v))
        (d / 'test.c').write_text(r'''
#include <stdio.h>
#include <stdlib.h>
#include "recomp_funcs_0000.c"
uint32_t g_image_delta = 0;
static uint8_t memory[0xAA00000];
uint8_t *const g_guest_base = memory;
static unsigned calls;
static const unsigned start[5] = {26,42,58,74,92};
static const unsigned count[5] = {16,16,16,18,18};
void dispatch_jmp(CPU *c, uint32_t va) {
    fprintf(stderr, "unexpected external jump to 0x%08x\n", va);
    exit(2);
}
void dispatch(CPU *c, uint32_t va) {
    unsigned group = 0, index = calls;
    while (group < 5 && index >= count[group]) index -= count[group++];
    if (group >= 5 || va != 0x081A2470 || rd32(c->esp+8) != 70 ||
        rd32(c->esp+12) != start[group] + index) exit(3);
    c->eax = 0x80000 + calls++ * 128;
    wr32(c->eax+64, 0x1000 + calls);
    c->esp += 4;
}
int main(void) {
    CPU c = {0};
    c.eax = 0x20000; c.esp = 0x10000;
    c.ebp = 10; c.esi = 20; c.edi = 30; c.ebx = 40;
    INITIALIZE
    L_08287B62(&c);
    if (calls != 84 || c.esp != 0x10004 || c.ebp != 10 ||
        c.esi != 20 || c.edi != 30 || c.ebx != 40) return 4;
    unsigned n = 0;
    for (unsigned g=0;g<5;g++) for (unsigned i=0;i<count[g];i++,n++) {
        unsigned cell = 0x20000 + 0x6ec + 72*g + 4*i;
        if (rd32(cell) != 0x1001+n || rd32(cell+0x168) != 0x80000+128*n) return 5;
    }
    puts("PASS: 5 cases, 84 texture requests, output arrays, stack and saved registers");
    return 0;
}
'''.replace('INITIALIZE', '\n'.join(initial)))
        exe = d / 'test.exe'
        subprocess.run(['gcc', '-O2', '-DRECOMP_GUEST_BASE', '-I', str(ROOT/'pcrecomp/runtime/recomp32_cpu'),
                        str(d/'test.c'), '-o', str(exe)], check=True)
        return subprocess.run([str(exe)], timeout=15).returncode

if __name__ == '__main__':
    sys.exit(test(Path(sys.argv[1])))
