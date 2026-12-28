import plistlib
import re
import shutil
import sys
from pathlib import Path

EXPORTS = """_memchr _memcmp _memcpy _memmove _memset _memccpy _memset_pattern4
_memset_pattern8 _memset_pattern16 _strchr _strcmp _strncmp _bzero""".split()


def repair(root):
    def devices(match):
        archs = [a.strip() for a in match[2].split(',')]
        return match[1] + '[ ' + ', '.join(a for a in archs if a not in ('i386', 'x86_64')) + ' ]'

    system = root / 'usr/lib/libSystem.B.tbd'
    for path in root.rglob('*.tbd'):
        if path.is_symlink():
            continue
        raw = path.read_text()
        fixed = re.sub(r'(\barchs:\s*)\[([^]]*)\]', devices, raw)
        if fixed != raw:
            path.write_text(fixed)
    data = system.read_text()
    for name in set(re.findall(r'/usr/lib/system/[\w.-]+\.dylib', data)):
        stub = (root / name[1:]).with_suffix('.tbd')
        if not stub.exists():
            stub.parent.mkdir(parents=True, exist_ok=True)
            stub.write_text(f'---\narchs: [ armv7, armv7s, arm64 ]\nplatform: ios\ninstall-name: {name}\nexports: []\n...\n')
    missing = [x for x in EXPORTS if x not in re.findall(r'\w+', data)]
    if missing:
        pos = re.search(r'\bsymbols:\s*\[', data).end()
        system.write_text(data[:pos] + ', '.join(missing) + ', ' + data[pos:])


if __name__ == '__main__':
    src, dest = map(Path, sys.argv[1:])
    if plistlib.loads((src / 'SDKSettings.plist').read_bytes())['CanonicalName'] != 'iphoneos9.3':
        sys.exit('Expected iPhoneOS9.3.sdk')
    shutil.copytree(src, dest, symlinks=True, dirs_exist_ok=True)
    repair(dest)
