# 全局事件话题表 , 只登记 topic 名 , 不放业务逻辑 .
class_name Topics
extends RefCounted

# 事件话题：boot.progress。
const BOOT_PROGRESS := &"boot.progress"
# 事件话题：boot.finished。
const BOOT_FINISHED := &"boot.finished"
# 事件话题：module.ready。
const MODULE_READY := &"module.ready"
# 事件话题：module.failed。
const MODULE_FAILED := &"module.failed"

# 拉档完成：服务器档已整包替换进内存（payload {created, saveRev}）。模块据此重放存档相关内存状态。
const PLAYER_LOADED := &"player.loaded"
# 事件话题：player.currencyChanged。
const CURRENCY_CHANGED := &"player.currencyChanged"
# 事件话题：player.inventoryChanged。
const INVENTORY_CHANGED := &"player.inventoryChanged"
# 事件话题：player.profileChanged。
const PROFILE_CHANGED := &"player.profileChanged"
# 事件话题：save.written。
const SAVE_WRITTEN := &"save.written"
# 事件话题：save.request。
const GAME_SAVE_REQUEST := &"save.request"

# 事件话题：ui.viewOpened。
const UI_VIEW_OPENED := &"ui.viewOpened"
# 事件话题：ui.viewClosed。
const UI_VIEW_CLOSED := &"ui.viewClosed"
# 事件话题：ui.toast。
const UI_TOAST := &"ui.toast"
# 事件话题：ui.back。
const UI_BACK := &"ui.back"

# 事件话题：merge.completed。
const MERGE_COMPLETED := &"merge.completed"
# 事件话题：item.obtained。
const ITEM_OBTAINED := &"item.obtained"
# 事件话题：item.selected。
const ITEM_SELECTED := &"item.selected"
# 制作判定完成（消息模式）：读条结束先掷成功/失败，发这条消息；
# 订阅方据此执行结算（成功给产物 / 失败按规则回退）。payload {recipe, capabilities, context, verdict}
const CRAFT_JUDGED := &"craft.judged"
# 制作结算完成（含附魔）：payload {ok, message, error, lost, recipe}。
# 制作持有者（CraftService）在无 UI 的情况下也会发，界面层据此提示。
const CRAFT_FINISHED := &"craft.finished"

# 事件话题：battle.requested。
const BATTLE_REQUESTED := &"battle.requested"
# 事件话题：battle.started。
const BATTLE_STARTED := &"battle.started"
# 事件话题：battle.turn。
const BATTLE_TURN := &"battle.turn"
# 事件话题：battle.log。
const BATTLE_LOG := &"battle.log"
# 事件话题：battle.finished。
const BATTLE_FINISHED := &"battle.finished"
# 战斗界面真正关掉，人已回到世界场景之后才发（payload = 结算结果）。
# 与 BATTLE_FINISHED 的区别：FINISHED 是"结果算出来了"（结算面板还开着），
# CLOSED 是"战斗场景已经离开"——跨场景的音频域切换只认这条，保证先换场景再换音乐。
const BATTLE_CLOSED := &"battle.closed"

# 事件话题：map.started。
const MAP_STARTED := &"map.started"
# 事件话题：map.scanned。
const MAP_SCANNED := &"map.scanned"
# 事件话题：map.moved。
const MAP_MOVED := &"map.moved"
# 事件话题：map.finished。
const MAP_FINISHED := &"map.finished"
# 事件话题：map.nodeTriggered。
const MAP_NODE_TRIGGERED := &"map.nodeTriggered"
# 事件话题：room.enterRequested。
const ROOM_ENTER_REQUESTED := &"room.enterRequested"
# 事件话题：room.exitRequested。
const ROOM_EXIT_REQUESTED := &"room.exitRequested"
# 事件话题：character.openRequested。
const CHARACTER_OPEN_REQUESTED := &"character.openRequested"
# 事件话题：settings.openRequested。
const SETTINGS_OPEN_REQUESTED := &"settings.openRequested"
# 设置面板里切了移动方式：payload 是 ConstDefine.MOVE_MODE_*。
const MOVE_MODE_CHANGED := &"settings.moveModeChanged"
# 建筑交互触发方式切了：payload 是 ConstDefine.DOOR_TRIGGER_*（auto/confirm）。
const DOOR_TRIGGER_CHANGED := &"settings.doorTriggerChanged"

# 事件话题：interact.rangeEntered。
const INTERACT_RANGE_ENTERED := &"interact.rangeEntered"
# 事件话题：interact.rangeExited。
const INTERACT_RANGE_EXITED := &"interact.rangeExited"
# 事件话题：interact.resourceGathered。
const RESOURCE_GATHERED := &"interact.resourceGathered"
# 事件话题：interact.groundDug。
const GROUND_DUG := &"interact.groundDug"
# 事件话题：interact.done。
const INTERACTION_DONE := &"interact.done"

# 对话生命周期：开面板发 STARTED，关面板（走完 / Esc / 触发器关）发 ENDED；
# payload 是 {npc_id, object}，object 为交互事件传来的 NPC 物件字典。
# 世界侧收到后暂停或恢复这只 NPC 的游走 AI，中控不直接调世界。
# 事件触发「打开功能面板」：payload {panel: 面板编号, args: 字典}，UI 层按编号开视图。
const PANEL_OPEN_REQUESTED := &"ui.panelOpenRequested"
# 事件触发「传送」：payload {cell: Vector2i}，世界视图接。
const TELEPORT_REQUESTED := &"world.teleportRequested"
# 事件话题：dialogue.started。
const DIALOGUE_STARTED := &"dialogue.started"
# 事件话题：dialogue.ended。
const DIALOGUE_ENDED := &"dialogue.ended"
# 事件话题：dialogue.effect。
const DIALOGUE_EFFECT := &"dialogue.effect"
# NPC 交谈请求：payload 是 {npc_id, dialogue, name, portrait, object}。
# 只说明点到了谁，要开哪段对话。对话怎么往下走由逻辑层处理。
const NPC_TALK_REQUESTED := &"npc.talkRequested"
# NPC 进屋（世界侧）：payload = {npcId, npcName, buildingId, buildingName, buildingCell:[x,y], insideCount, inside:[{id,name}]}。
# 到家走到绑定建筑的大门口后隐藏人物，建筑 insideNpcs 在屋名单 +1（记 id + 名字）并发这条消息。
const NPC_ENTERED_BUILDING := &"npc.enteredBuilding"
# NPC 出屋（世界侧）：payload 同上，insideNpcs 在屋名单 -1。
const NPC_LEFT_BUILDING := &"npc.leftBuilding"

# 事件话题：network.state。
const NETWORK_STATE := &"network.state"
# 事件话题：network.error。
const NETWORK_ERROR := &"network.error"
# 事件话题：social.chatStateChanged。
const CHAT_STATE_CHANGED := &"social.chatStateChanged"
# 事件话题：social.chatMessageReceived。
const CHAT_MESSAGE_RECEIVED := &"social.chatMessageReceived"
# 事件话题：social.chatSendAck。
const CHAT_SEND_ACK := &"social.chatSendAck"
# 事件话题：social.chatChannelChanged。
const CHAT_CHANNEL_CHANGED := &"social.chatChannelChanged"
# 事件话题：social.chatChannelsUpdated。
const CHAT_CHANNELS_UPDATED := &"social.chatChannelsUpdated"
# 事件话题：social.chatHistoryUpdated。
const CHAT_HISTORY_UPDATED := &"social.chatHistoryUpdated"
# 事件话题：social.chatSystemNotice。
const CHAT_SYSTEM_NOTICE := &"social.chatSystemNotice"
# 事件话题（UI→Social）：打开/关闭聊天面板 {open: bool}。
const CHAT_UI_PANEL_TOGGLED := &"social.chatUiPanelToggled"
# 事件话题（UI→Social）：发送聊天请求 {text, channel, subchannel, handled: bool}。
const CHAT_UI_SEND_REQUEST := &"social.chatUiSendRequest"
# 事件话题（UI→Social）：切换公屏分线 {channelId: int}。
const CHAT_UI_SWITCH_LINE := &"social.chatUiSwitchLine"
# 应用回到前台（小游戏 tt.onShow / 桌面原生 APPLICATION_RESUMED）。
const APP_RESUMED := &"app.resumed"

# 怪物死亡（世界侧）：payload = {id, enemy_id, level, cell:[x,y], group?}。
# 战斗结算时发。账本收到后记下死亡时间，并按 despawn_object 的规则从仓库里拆掉对应的件。同一条消息重复收到也不会重复处理。
const MONSTER_DIED := &"monster.died"
# 怪物视野：英雄进入/离开某只怪的感知半径。payload = {id, object}。
# 遭遇检测模块据此唤醒/休眠，不再让 AI 思考来驱动开战。
const MONSTER_SIGHT_ENTER := &"monster.sightEnter"
# 怪物失去视野事件 .
const MONSTER_SIGHT_EXIT := &"monster.sightExit"

# 事件话题：clock.DayChanged。
const CLOCK_DAY_CHANGED := &"clock.DayChanged"
# 事件话题：clock.RunningChanged。
const CLOCK_RUNNING_CHANGED := &"clock.RunningChanged"

# 风域消息（天气件 → 树所在的物件件）：只在"风场集合"变化时发一次（起风/停风/换档/换范围），
# 不逐帧广播。payload = {zones: Array, moderate: bool, dir: float}
#   zones 每项 {center: Vector2, radius: float, soft: float, amplitude: float}
#     center/radius/soft 是 map-root 像素（天气圆换算后的固定几何，和玩家/镜头无关）；
#     amplitude 是该档拉满的树摆倍率（Editor 手感段 tuning.wind_speed_*）。
#     zones 为空 = 风停。接收方按每棵树自己的格子算距离衰减，摆动动画由树自己管。
const WEATHER_WIND := &"weather.wind"

# 情绪事件，以后世界侧可以发。数据格式：{actor: {...}, event: "reunion"}。
# 情绪层是唯一写情绪的地方；行为节点只发事件，不直接改分。
const EMOTION_EVENT := &"emotion.event"
