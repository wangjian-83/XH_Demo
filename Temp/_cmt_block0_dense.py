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

def apply(path, mapping):
    lines = open(path, 'rb').read().decode('utf-8').splitlines(keepends=True)
    for ln, comment in sorted(mapping.items(), key=lambda x: x[0], reverse=True):
        check(comment)
        i = ln - 1
        target = lines[i]
        s = target.strip()
        if s == '' or s.startswith('#'):
            raise SystemExit(f"target blank/comment at {path}:{ln}: {s!r}")
        j = i - 1
        while j >= 0 and lines[j].strip() == '':
            j -= 1
        if j >= 0 and lines[j].strip().startswith('#'):
            raise SystemExit(f"already commented at {path}:{ln}: {s!r}")
        indent = target[:len(target) - len(target.lstrip('\t '))]
        end = '\r\n' if target.endswith('\r\n') else '\n'
        lines.insert(i, indent + comment + end)
    open(path, 'wb').write(''.join(lines).encode('utf-8'))
    print(path, 'inserted', len(mapping))

M = {
"Assets/Scripts/Core/define/GradeDefine.gd": {
7: "# 八档品阶 , 数值越大境界越高 .",
20: "# 品阶名称与枚举值一一对应 .",
32: "# 每个品阶对应的主题颜色 .",
},
"Assets/Scripts/Core/events/EventBus.gd": {
25: "# 首次订阅该事件时创建订阅列表 .",
27: "# 记录订阅句柄、回调、优先级和是否只触发一次 .",
},
"Assets/Scripts/Core/frame/FrameJobs.gd": {
98: "# 累计本帧耗时并记录执行统计 .",
},
"Assets/Scripts/Core/hotupdate/HotUpdateService.gd": {
154: "# 写入新版本记录并清理旧版本 .",
158: "# 让资源网关刷新到新版本 .",
},
"Assets/Scripts/Core/module/ModuleCatalog.gd": {
7: "# 输入模块 , 负责按键路由和键位绑定 .",
11: "# 数据模块 , 负责内容表读取和背包数据 , 必需装载 .",
16: "# 节点池模块 .",
20: "# 通用工具模块 .",
24: "# 时钟模块 , 负责昼夜时间 .",
28: "# 界面模块 , 依赖数据、时钟和养成 .",
32: "# AI 模块 , 依赖数据模块 .",
36: "# 养成模块 , 依赖数据模块 .",
40: "# 战斗模块 , 依赖数据、节点池、界面、AI 和养成 .",
44: "# 大世界模块 , 依赖数据、养成、节点池、时钟和 AI .",
48: "# 任务模块 , 依赖数据模块 .",
52: "# 音频模块 .",
},
"Assets/Scripts/Core/platform/AccountService.gd": {
77: "# 登录成功后保存账号编号和令牌 .",
81: "# 返回登录结果 , 包含版本号、实名状态和身份信息 .",
91: "# 保存错误码 , 判断是否需要重试 .",
238: "# 返回离线登录结果 .",
243: "# 离线模式跳过实名和存档检查 .",
},
"Assets/Scripts/Core/platform/AdService.gd": {
58: "# 同一个请求编号只发一次奖励 .",
63: "# 记录已发奖并通知回调 .",
186: "# 失败时记录错误并通知失败事件 .",
211: "# 后端不可用或插件缺失时不再重试 .",
217: "# 配置缺失或用户未看完视频也不需要重试 .",
236: "# 监听后端展示结果 , 只接收一次 .",
285: "# 按广告类型开始预加载 .",
291: "# 等待预加载结束并清理信号和计时器 .",
310: "# 按广告类型读取配置里的广告位编号 .",
},
"Assets/Scripts/Core/platform/DouyinAdBackend.gd": {
110: "# 已经加载过就不再重复加载 .",
170: "# 先准备 tt 节点 .",
174: "# 按广告类型分别创建或复用广告节点 .",
176: "# 激励视频已有可用节点时直接复用 .",
183: "# 绑定激励视频的关闭、错误和加载事件 .",
191: "# 插屏已有可用节点时直接复用 .",
198: "# 绑定插屏的关闭、错误和加载事件 .",
206: "# 横幅已有可用节点时直接复用 .",
213: "# 绑定横幅的错误和加载事件 .",
},
"Assets/Scripts/Core/platform/MockAdBackend.gd": {
19: "# 按模拟结果返回成功、错误或重复结果 .",
},
"Assets/Scripts/Core/platform/PlatformBridge.gd": {
38: "# 读取平台配置和登录开关 .",
45: "# 按平台名创建平台后端并初始化 .",
},
"Assets/Scripts/Core/platform/WebPlatformBackend.gd": {
73: "# 标记登录中并启动超时计时 .",
77: "# 绑定登录成功和失败回调 .",
96: "# 读取平台返回的授权码并发出登录完成信号 .",
138: "# 确认广告节点和广告位编号可用 .",
140: "# 保存广告节点并开始展示流程 .",
145: "# 绑定广告加载、关闭和错误回调 .",
151: "# 有加载步骤时先加载 , 否则直接展示 .",
},
"Assets/Scripts/Core/save/SaveStore.gd": {
125: "# 离线测试开关打开时使用默认存档 , 不连接服务器 .",
129: "# 首次进入离线模式时生成默认存档并广播玩家装载 .",
138: "# 测试模式关闭但后端不可用时返回离线错误 .",
155: "# 把云端存档合并进默认结构后转为已就绪 .",
165: "# 没有云端存档时创建默认存档并广播 .",
194: "# 检查序列化后的存档大小是否超过上限 .",
229: "# 当前没有上传任务时按需启动一次上传 .",
425: "# 用重新拉到的云端存档覆盖本地数据并标记冲突 .",
430: "# 重新整理存档并通知界面刷新 .",
522: "# 角色档案默认值 .",
530: "# 背包、合成盒默认空数组 .",
533: "# 养成数据默认结构 .",
540: "# 装备实例、心法和收藏默认空表 .",
549: "# 配方学习与心法进度默认空表 .",
551: "# 战场记录、标记、设置和统计默认值 .",
558: "# 声音、战斗速度、自动战斗和移动模式默认设置 .",
567: "# 统计数据默认值 .",
615: "# 逐级检查旧版本存档并执行对应迁移 .",
619: "# 版本 2 迁移背包槽位 .",
623: "# 版本 3 合并棋盘堆叠 .",
},
"Assets/Scripts/Autoload/Kernel.gd": {
82: "# 底座服务始终接收帧回调和退出通知 .",
85: "# 创建配置库、事件总线和存档仓库 .",
92: "# 创建角色名册并绑定存档仓库 .",
96: "# 创建场景路由 , 平台桥和资源网关 .",
114: "# 创建社交服务 .",
118: "# 创建账号服务 .",
122: "# 创建广告服务 .",
131: "# 创建性能看门狗节点并挂到事件总线 .",
135: "# 创建分帧任务阀节点 .",
139: "# 把底座服务逐个登记到服务注册表 .",
143: "# 登记资源、场景、平台和热更新服务 .",
146: "# 登记网络、社交、账号和广告服务 .",
150: "# 读取本地存档并配置关窗等待流程 .",
282: "# 激活失败时回滚模块并跳过 .",
288: "# 记录已激活模块 .",
334: "# 递归解析依赖模块的依赖 .",
338: "# 依赖全部满足后标记完成并加入顺序 .",
354: "# 依次调用模块停用和卸载 .",
359: "# 清空模块记录并等待最后一次存档上传 .",
363: "# 清空服务注册表和事件总线 .",
},
"Assets/Scripts/Boot/Login.gd": {
61: "# 把页签、登录按钮和实名提交按钮接到对应处理方法 .",
70: "# 默认打开账号密码页并应用平台入口配置 .",
204: "# 离线模式下跳过实名和云存档检查 .",
296: "# 账号名或密码错误提示 .",
302: "# 手机号和验证码错误提示 .",
310: "# 实名信息错误提示 .",
314: "# 其他错误交给启动屏统一翻译 .",
},
}

if __name__ == '__main__':
    for path, m in M.items():
        apply(path, m)
