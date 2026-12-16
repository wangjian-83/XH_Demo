import re

def check(text):
    allowed = set(' ,.!\"<>/;*()[]{}')
    t = text.lstrip('#').strip().replace('--', '').replace('==', '')
    bad = []
    for ch in t:
        if ord(ch) > 127 or ch.isspace():
            continue
        if ch.isalnum() or ch in allowed:
            continue
        bad.append(ch)
    if bad:
        raise SystemExit(f"bad punct {bad} in {text!r}")

def apply(path, items):
    lines = open(path, 'rb').read().decode('utf-8').splitlines(keepends=True)
    for ln, comment in sorted(items, key=lambda x: x[0], reverse=True):
        check(comment)
        i = ln - 1
        target = lines[i]
        s = target.strip()
        if s.startswith('#') or not re.match(r'^(?:(@\w+)\s+)?(static\s+)?(var|const|signal|func|for)\s+[A-Za-z_]\w*', s):
            raise SystemExit(f"not a decl at {path}:{ln}: {s!r}")
        j = i - 1
        while j >= 0 and lines[j].strip() == '':
            j -= 1
        if j >= 0 and lines[j].strip().startswith('#'):
            raise SystemExit(f"already commented at {path}:{ln}")
        indent = target[:len(target) - len(target.lstrip('\t '))]
        end = '\r\n' if target.endswith('\r\n') else '\n'
        lines.insert(i, indent + comment + end)
    open(path, 'wb').write(''.join(lines).encode('utf-8'))
    print(f"{path}: inserted {len(items)} comment lines")

M = {
"Assets/Scripts/Pool/Module.gd": [
(23, "# 性能看门狗 ."),
(27, "# 计时起点 ."),
],
"Assets/Scripts/Pool/NodePoolService.gd": [
(36, "# 是否首次登记该池 ."),
(45, "# 预热指定数量节点 ."),
(46, "# 新建节点 ."),
(64, "# 该池空闲列表 ."),
(65, "# 取出的节点 ."),
(105, "# 池上限 ."),
(106, "# 该池空闲列表 ."),
(115, "# 已释放节点数 ."),
(116, "# 遍历全部池 ."),
(117, "# 当前池空闲列表 ."),
(118, "# 需保留的常驻数 ."),
(119, "# 空闲回收秒数 ."),
(120, "# 当前扫描下标 ."),
(122, "# 列表原始项 ."),
(126, "# 有效节点 ."),
(127, "# 空闲起始时间 ."),
(140, "# 遍历全部池 ."),
(141, "# 释放池内节点 ."),
(156, "# 统计结果 ."),
(157, "# 遍历全部池 ."),
(176, "# 该池空闲列表 ."),
(185, "# 主场景树 ."),
(188, "# 底座节点 ."),
(194, "# 主场景树 ."),
(197, "# 底座节点 ."),
(207, "# 遍历全部池 ."),
(208, "# 遍历池内节点 ."),
(211, "# 有效节点 ."),
(221, "# 该池空闲列表 ."),
(222, "# 已裁掉数量 ."),
(224, "# 弹出的节点 ."),
],
}

if __name__ == '__main__':
    total = 0
    for path, items in M.items():
        apply(path, items)
        total += len(items)
    print("total", total)
