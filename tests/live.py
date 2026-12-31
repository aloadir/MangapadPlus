"""Run opt-in network checks independently. Publish only stage and status."""
import concurrent.futures
import os
import subprocess
import sys
import tempfile

final = os.environ.get('MP_FINAL_REGRESSION') == '1'
sources = 'md weebcentral mangapill mangalivre mangaread mangafox mangahere mangafreak mangademon mangahub mangakatana atsumaru mangaball'.split() if final else 'md weebcentral mangapill mangaread mangademon mangaball'.split()


def check(sid):
    with tempfile.TemporaryDirectory() as tmp:
        try:
            p = subprocess.run([sys.argv[1], sid, sys.argv[2]], cwd=tmp,
                               timeout=90, capture_output=True, text=True)
            line = p.stdout.strip().splitlines()[-1] if p.stdout.strip() else ''
            if sid == 'mangapill' and 'Cover result ' in p.stderr:
                code = p.stderr.split('Cover result ')[-1].splitlines()[0]
                if code.lstrip('-').isdigit():
                    print('MangaPill cover result', code)
            if line.startswith(sid + ' | '):
                return line
            return f'{sid} | process | {p.returncode}'
        except subprocess.TimeoutExpired:
            return f'{sid} | timeout | 90s'


with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
    lines = ['Source | Last test stage | Result (0 = pass)', '---|---|---', *pool.map(check, sources)]
if final:
    lines.extend(map(check, ('mangaball-pt', 'dandadan', 'global', 'popular', 'latest')))
print('\n'.join(lines))
for line in lines[2:]:
    if not line.endswith(' | 0') or '(partial,' in line:
        print('::warning::Review sample for ' + line.split(' | ')[0])
if os.environ.get('GITHUB_STEP_SUMMARY'):
    with open(os.environ['GITHUB_STEP_SUMMARY'], 'a') as out:
        print('### Live sample checks\n', '\n'.join(lines), sep='', file=out)
