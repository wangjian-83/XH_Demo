import sys, os
sys.path.insert(0, os.path.dirname(__file__))
import _cmt_tool as t

PATH = 'Assets/Scripts/Adventure/MapGenJob.gd'

def rewrite(mapping):
    lines = open(PATH, 'rb').read().decode('utf-8').splitlines(keepends=True)
    for ln, comment in mapping.items():
        t.check_comment(comment)
        i = ln - 1
        old = lines[i]
        indent = old[:len(old) - len(old.lstrip('\t '))]
        end = '\r\n' if old.endswith('\r\n') else '\n'
        lines[i] = indent + comment + end
    open(PATH, 'wb').write(''.join(lines).encode('utf-8'))
    print('rewrote', len(mapping))
