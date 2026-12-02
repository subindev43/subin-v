"""Allow OpenIV 'OPEN' (0x4e45504f) and 'NONE' (0x0ffffff9) unencrypted RPF7 packs to mount natively.

OpenIV marks unencrypted add-on DLC archives (`dlc.rpf` and nested `.rpf` files) with
encryption ID 0x4e45504f ('OPEN') at header offset 12, and CodeWalker uses 0x0ffffff9 ('NONE').
Vanilla GTA V without OpenIV.asi only recognizes Rockstar's stock key IDs inside
rage::AES::Decrypt (f1194), logs "Error: Unrecognized AES key id '4e45504f', using default.",
decrypts plaintext TOC/names/entries with the default AES key, and immediately crashes (SIGSEGV).

Returning early from rage::AES::Decrypt (f1194) for 0x4e45504f and 0x0ffffff9 keeps TOC tables,
filenames, metadata, and streamed resources untouched across fiPackfile::ReInit (f1882),
fiPackfile::ReadInternal (f1897), and pgStreamerDeviceHandler::ProcessDecompression (f2060).
"""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
FUNCTION = '1194'
MARK = 'pg_openiv_rpf_skip'
OLD = '  FUNC_PROLOGUE;\n'
NEW = (
    '  FUNC_PROLOGUE;\n'
    '  /* ' + MARK + ' */\n'
    '  if (var_p0 == 0x4e45504fu || var_p0 == 0x0ffffff9u) { FUNC_EPILOGUE; return; }\n'
)


def patch_source(source: str) -> str | None:
    pattern = r'^void w2c_game_f' + FUNCTION + r'\(w2c_game\*\s*instance,\s*u32 var_p0,\s*u64 var_p1,\s*u32 var_p2\) \{$'
    found = re.search(pattern, source, re.M)
    if not found:
        return None
    start = found.start()
    end = source.index('\n}\n', start)
    body = source[start:end]
    if MARK in body:
        return source
    if body.count(OLD) != 1 or 'w2c_game_f1190' not in body:
        raise RuntimeError(f'Pinned f{FUNCTION} (rage::AES::Decrypt) changed')
    return source[:start] + body.replace(OLD, NEW, 1) + source[end:]


if __name__ == '__main__':
    done = False
    for path in sorted((root / 'Generated').glob('game_*.c')):
        s = path.read_text()
        patched = patch_source(s)
        if patched is None:
            continue
        if patched != s:
            path.write_text(patched)
        done = True
        break
    if not done:
        raise RuntimeError(f'Pinned function f{FUNCTION} not found')
    print('Native OpenIV RPF7 patch: patched f1194 (rage::AES::Decrypt) for OPEN/NONE packs.')
