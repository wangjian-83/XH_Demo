extends Control

## 世界 HUD 独立场景（2026-11-10 三中心拆分）：只认自己的控件句柄，不装业务逻辑。
## 由 world_view.gd 运行时 load 进 MainScene 的 UIViewCenter（layer=5 CanvasLayer）；
## 世界逻辑按本句柄取控件，按钮事件仍回 world_view.gd 接，手感与拆分前一致。

@onready var miniPanel: PanelContainer = $MiniPanel
@onready var minimap: Control = %Minimap
@onready var miniTexture: TextureRect = %MiniTexture
@onready var miniMarkers: Control = %MiniMarkers
@onready var miniHero: Panel = %MiniHero
@onready var bottomBar: PanelContainer = %BottomBar
@onready var chatPopup: PanelContainer = %ChatPopup
@onready var debugPanel: Control = %DebugPanel
@onready var teamToggle: Button = %TeamToggle
@onready var teamSlotBar: Control = %TeamSlotBar
@onready var teamEditPanel: Control = %TeamEditPanel
@onready var aiPanel: Control = %TeamAIPanel
@onready var virtualJoystick: Control = %VirtualJoystick
@onready var bigMap: Control = %BigMap
@onready var roleBadge: Control = $RoleBadge
@onready var mapButton: Button = %MapButton
@onready var backButton: Button = %BackButton
@onready var settingsButton: Button = %SettingsButton
@onready var aiButton: Button = %AIButton
@onready var titleLabel: Label = %Title
@onready var questTracker: Control = %QuestTracker
@onready var questDetail: Control = %QuestDetail
