"""prep.py <ios folder> <new folder> <target folder>...

Copies the Swift files, rewriting line by line the few things Swift on Linux
has no compiler support for. Line numbers stay the same, so an error in the
copy points at the same line of the real file.
"""
import os
import re
import sys


def line(text, number):
    # @Entry is an Apple macro: a computed property of the same type.
    m = re.match(r'(\s*)@Entry (?:public )?var (\w+)(?:: ([^=]+?))? = (.*)$', text)
    if m:
        indent, name, kind, value = m.groups()
        if not kind:
            kind = 'Bool' if value in ('true', 'false') else re.match(r'([\w.]+)\(', value)[1]
        text = f'{indent}var {name}: {kind} {{ get {{ {value} }} set {{}} }}'
    # So is #Preview: a function, so what is in it is still checked.
    text = re.sub(r'#Preview(\("[^"]*"\))? \{',
                  lambda _: f'@ViewBuilder @MainActor fileprivate func _pv{number}() -> some View {{', text)
    text = text.replace('@Previewable ', '')
    # No Objective-C runtime.
    text = re.sub(r'#selector\((?:[^()]|\([^()]*\))*\)', 'Selector("")', text)
    text = re.sub(r'@objc(\([^)]*\))? ?', '', text)
    # No bridging to Core Foundation types.
    text = text.replace('CTRunGetAttributes(run) as NSDictionary', 'CTRunGetAttributes(run)')
    text = re.sub(r' as (CFString|CFData|CFDictionary|CFMutableData)\b', '', text)
    text = text.replace('[CFString: Any]', '[String: Any]')
    # Stand-ins have no submodules.
    return text.replace('import CoreImage.CIFilterBuiltins', 'import CoreImage')


def main():
    source, copy, *folders = sys.argv[1:]
    for folder in folders:
        for parent, _, files in os.walk(os.path.join(source, folder)):
            for name in files:
                if not name.endswith('.swift'):
                    continue
                path = os.path.join(parent, name)
                with open(path, encoding='utf-8') as f:
                    lines = f.read().split('\n')
                target = os.path.join(copy, os.path.relpath(path, source))
                os.makedirs(os.path.dirname(target), exist_ok=True)
                with open(target, 'w', encoding='utf-8') as f:
                    f.write('\n'.join(line(text, i) for i, text in enumerate(lines)))


main()
