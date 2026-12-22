"""results.py <known-failures.txt> <results folder> <Suite>...

Adds up the per-suite logs and lists every failure that isn't a known one.
"""
import re
import sys

known_file, folder, *suites = sys.argv[1:]
known = {}
with open(known_file, encoding='utf-8') as f:
    for row in f:
        name = row.split('#')[0].strip()
        if name:
            known[name] = row

passed, expected, new, fixed = 0, [], [], []
for suite in suites:
    with open(f'{folder}/{suite}.txt', encoding='utf-8', errors='replace') as f:
        log = re.sub(r'\x1b\[[0-9;]*m', '', f.read())
    test = r'Test (\w+)\([^)]*\) '
    started = set(re.findall(test + 'started', log))
    ok = set(re.findall(test + r'(?:with \d+ test cases? )?passed', log))
    bad = set(re.findall(test + r'(?:with \d+ test cases? )?failed', log))
    passed += len(ok)
    if log.rstrip().endswith('exit 69'):
        print(f'{suite}: no tests outside the simulator')
        continue
    crashed = not log.rstrip().endswith(('exit 0', 'exit 1'))
    for name in sorted(bad) + (sorted(started - ok - bad) if crashed else []):
        (expected if f'{suite}/{name}' in known else new).append(f'{suite}/{name}')
    fixed += [f'{suite}/{name}' for name in sorted(ok) if f'{suite}/{name}' in known]
    if crashed and f'{suite}/*' not in known:
        new.append(f'{suite} stopped early: ' + log.rstrip().split('\n')[-1])
    elif crashed:
        expected.append(f'{suite}/*')

print(f'{passed} passed, {len(expected)} failed as expected here, {len(new)} new failures')
for name in new:
    print('  NEW', name)
for name in fixed:
    print('  Listed as failing here, but passed:', name)
sys.exit(1 if new else 0)
