import re
import sys
import _cmt_tool as t


def normalize_body(body):
    s = body
    s = re.sub(r'(?:->|=>)', ' 到 ', s)
    s = re.sub(r'—+|–+', ' -- ', s)
    s = re.sub(r'(\d)\s*-\s*(\d)', r'\1 到 \2', s)
    s = re.sub(r'res://', 'res 路径 ', s)
    s = re.sub(r'https?://', lambda m: m.group(0)[:-3] + ' ', s)
    s = re.sub(r'(\d+(?:\.\d+)?)\s*[%％]', r'百分之 \1', s)
    repl = [
        ('：', ' -- '), ('，', ', '), ('、', ', '), ('；', '; '), ('。', '. '),
        ('！', '! '), ('？', '. '), ('（', '('), ('）', ')'), ('【', '['), ('】', ']'),
        ('《', '<'), ('》', '>'), ('“', '"'), ('”', '"'), ('「', '"'), ('」', '"'),
        ('『', '"'), ('』', '"'), ('‘', '"'), ('’', '"'),
        ('→', ' 到 '), ('⇒', ' 到 '), ('←', ' 到 '), ('↔', ' 与 '),
        ('×', ' 乘 '), ('÷', ' 除以 '), ('±', ' 加减 '), ('≥', ' 大于等于 '), ('≤', ' 小于等于 '),
        ('≈', '约'), ('√', ' 根号 '), ('…', '...'), ('＋', '加'), ('～', ' 到 '), ('~', ' 到 '),
        ('·', ' '), ('°', '度'), ('℃', '度'), ('%', '百分比'), ('％', '百分比'),
        ('<=', ' 小于等于 '), ('>=', ' 大于等于 '), ('!=', ' 不等于 '), ('==', ' 等于 '),
        ('^', ' 次方'), ('`', '"'), ("'", '"'), ('\\', '/'), ('|', '/'), ('&', ' 和 '),
        ('$', ' '), ('@', ' '), ('+', '加'),
    ]
    for a, b in repl:
        s = s.replace(a, b)
    s = re.sub(r' - ', ' 减 ', s)
    s = re.sub(r'(?<!-)-(?!-)', ' ', s)
    s = s.replace('=', ' 等于 ')
    s = s.replace('_', ' ')
    s = s.replace(':', ' -- ')
    s = s.replace('?', '. ')
    s = s.replace('#', ' ')
    s = re.sub(r'(?: -- ){2,}', ' -- ', s)
    s = re.sub(r'[ \t]+', ' ', s).strip()
    return s


def normalize_line(line):
    m = re.match(r'^(\s*)(#+)(.*)$', line)
    if not m:
        return line
    indent, hashes, rest = m.group(1), m.group(2), m.group(3)
    body = rest.strip()
    if body == '':
        return indent + hashes
    nb = normalize_body(body)
    if nb == '':
        return indent + hashes
    return indent + hashes + ' ' + nb


def dry(path, skip_lines=()):
    lines = open(path, encoding='utf-8').read().splitlines()
    skip = set(skip_lines)
    bad = 0
    for i, l in enumerate(lines, 1):
        s = l.strip()
        if not s.startswith('#') or i in skip:
            continue
        nl = normalize_line(l)
        ns = nl.strip()
        check_body = ns.lstrip('#').strip().replace('--', '').replace('==', '')
        b = [ch for ch in check_body if not ch.isspace() and not ch.isalnum() and ch not in ' ,.!\"<>/;*()[]{}']
        if b:
            bad += 1
            print(f'BAD {i}: {ns} bad={b}')
        if '--dry-show' in sys.argv and i < 100:
            print(f'{i}: {s}\n   -> {ns}')
    print('remaining bad', bad)


if __name__ == '__main__':
    dry(sys.argv[1])
