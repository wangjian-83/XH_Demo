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
"Assets/Scripts/Input/InputBase.gd": [
(33, "# 事件翻译出的动作 ."),
],
"Assets/Scripts/Input/InputBindings.gd": [
(30, "# 默认键表副本 ."),
(31, "# 遍历全部动作 ."),
(48, "# 该动作的键位槽列表 ."),
(51, "# 槽位键码 ."),
(59, "# 被清掉的冲突动作 ."),
(62, "# 当前动作的键位槽 ."),
(67, "# 检查其他动作的冲突键 ."),
(72, "# 其他动作的键位槽 ."),
(73, "# 是否清掉了该动作的键 ."),
(74, "# 遍历其他动作的键位槽 ."),
(100, "# 遍历全部动作 ."),
(101, "# 对应 InputMap 动作名 ."),
(107, "# 当前动作的键位槽列表 ."),
(108, "# 逐个槽位键码 ."),
(109, "# 键码整数 ."),
(112, "# 新建按键事件 ."),
(119, "# 遍历全部动作 ."),
(120, "# 对应 InputMap 动作名 ."),
(127, "# 默认键表副本 ."),
(130, "# 存档里的键位原始值 ."),
(133, "# 遍历全部动作 ."),
(134, "# 该动作的存档键位 ."),
(137, "# 该动作默认槽数 ."),
(138, "# 重建的键位槽 ."),
(139, "# 按默认槽数补齐 ."),
(140, "# 槽位键码 ."),
(152, "# 写进存档的键位表 ."),
(153, "# 遍历已绑定动作 ."),
],
"Assets/Scripts/Input/InputModel.gd": [
(142, "# 转成按键事件 ."),
(143, "# 物理键码或逻辑键码 ."),
(179, "# 检查允许共享的键对 ."),
(189, "# 转成按键事件 ."),
(192, "# 遍历离散动作 ."),
(193, "# 对应 InputMap 动作名 ."),
],
"Assets/Scripts/Input/InputService.gd": [
(36, "# 查重已注册单元 ."),
(39, "# 最终顺位 ."),
(51, "# 倒序遍历查找 ."),
(58, "# 查找已注册单元 ."),
(67, "# 默认键位列表 ."),
(121, "# 已失效的单元条目 ."),
(122, "# 遍历已注册单元 ."),
(123, "# 输入单元节点 ."),
(135, "# 当前视口 ."),
(139, "# 清掉失效单元 ."),
],
}

if __name__ == '__main__':
    total = 0
    for path, items in M.items():
        apply(path, items)
        total += len(items)
    print("total", total)
