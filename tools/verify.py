import re
import sys
from pathlib import Path


def check(headers, hashes, imports):
    required = {
        'armv7 executable': r'\bARM\s+V7\b[^\n]*\bEXECUTE\b',
        'PIE': r'\bPIE\b',
        'iOS 9.0 / SDK 9.3': r'cmd LC_VERSION_MIN_IPHONEOS\s+cmdsize \d+\s+version 9\.0(?:\.0)?\s+sdk 9\.3(?:\.0)?\s',
    }
    for name, pattern in required.items():
        if not re.search(pattern, headers + '\n', re.I):
            raise ValueError('Missing ' + name)
    if not re.search(r'CandidateCDHash sha1=[0-9a-f]{40}\b', hashes, re.I):
        raise ValueError('Missing SHA-1 code directory')
    for sym in ('clock_gettime', 'getentropy', 'objc_alloc_init', 'objc_opt_class', 'os_unfair_lock'):
        if '_' + sym in imports:
            raise ValueError('Unsupported import ' + sym)


if __name__ == '__main__':
    check(*(Path(x).read_text() for x in sys.argv[1:]))
    print('Passed armv7, PIE, iOS 9.0, SDK 9.3, SHA-1 and import checks.')
