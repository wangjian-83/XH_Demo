extends Control

# 世界 HUD 独立场景, 只认自己的控件句柄, 不装业务逻辑 .
# 由世界运行时 load 进界面中心, 世界逻辑按句柄取控件, 按钮事件回世界侧接 .

# 小地图外框 .
@onready var MiniPanel: PanelContainer = $MiniPanel
# 小地图 .
@onready var Minimap: Control = %Minimap
# 小地图底图 .
@onready var MiniTexture: TextureRect = %MiniTexture
# 小地图标记层 .
@onready var MiniMarkers: Control = %MiniMarkers
# 小地图英雄点 .
@onready var MiniHero: Panel = %MiniHero
# 底栏 .
@onready var BottomBar: PanelContainer = %BottomBar
# 聊天弹窗 .
@onready var ChatPopup: PanelContainer = %ChatPopup
# 测试天气面板 .
@onready var DebugPanel: Control = %DebugPanel
# 队伍栏开关 .
@onready var TeamToggle: Button = %TeamToggle
# 队伍槽栏 .
@onready var TeamSlotBar: Control = %TeamSlotBar
# 队伍编辑面板 .
@onready var TeamEditPanel: Control = %TeamEditPanel
# 队伍行为面板 .
@onready var AIPanel: Control = %TeamAIPanel
# 虚拟摇杆 .
@onready var VirtualJoystick: Control = %VirtualJoystick
# 大地图 .
@onready var BigMap: Control = %BigMap
# 主角名片 .
@onready var RoleBadge: Control = $RoleBadge
# 返回场景选择页并保存进度。
@onready var homeButton: Button = %homeButton
# 大地图按钮 .
@onready var MapButton: Button = %MapButton
# 返回按钮 .
@onready var BackButton: Button = %BackButton
# 设置按钮 .
@onready var SettingsButton: Button = %SettingsButton
# 队伍行为按钮 .
@onready var AIButton: Button = %AIButton
# 挖掘按钮 .
@onready var DigButton: Button = %DigButton
# 商城按钮 .
@onready var ShopButton: Button = %ShopButton
# 包裹按钮 .
@onready var BagButton: Button = %BagButton
# 制作按钮 .
@onready var CraftButton: Button = %CraftButton
# 场景标题 .
@onready var TitleLabel: Label = %Title
# 任务追踪锚点 .
@onready var QuestTrackerAnchor: Control = %QuestTrackerAnchor
# 任务详情锚点 .
@onready var QuestDetailAnchor: Control = %QuestDetailAnchor
