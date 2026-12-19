class_name AudioService
extends RefCounted

## 音频服务 -- 只管出声, 不读任何别的模块, 不依赖存档, 不依赖场景. 调用方只经 AudioMgr 一条线.
##
## key 三种写法都认 --
##   1. 登记名     "uiClick"  --> 依次找 res 的 Assets/Resources/Audio/ 与 user 的 audio/ 下的
##                                 uiClick.ogg / .mp3 / .wav(扩展名可省)
##   2. 完整路径   以 res 或 user 开头的路径, 以及 http(s) 远程地址(视频)
##   3. 带扩展名   "sfx/uiClick.ogg"(相对上面两个根目录)
##
## 三档播放 --
##   * 平面音效 PlaySfx       -- 音效池多路并发, 音乐/语音互不抢占
##   * 3D 音效 PlaySfx3d     -- 距离越远越轻; 听者由 SetListener / FollowListener 指定
##   * 音乐 / 语音 / 视频       -- 各自独占通道, 可暂停, 继续, 停止
## 所有 play 都返回句柄(3D 音效也是), 可 stop / pause / resume.
##
## 总线 -- Music / SFX / Voice / Video 各一条挂在 Master 下, 音量/静音按总线整体生效.
##
## 视频格式 -- .ogv(Theora)桌面与编辑器可播; mp4 只有抖音运行时(TTVideoStream 原生类)能播,
## 桌面/普通浏览器 Godot 核心不支持 mp4, PlayVideo 会返回 null 并在日志里说明.

## 音效池 -- 同时最多叠这么多条, 满了抢最早的一条(游戏里比直接丢弃自然).
const DEFAULT_SFX_VOICES := 12
## 3D 音效池同时最多叠这么多条
const DEFAULT_SFX3D_VOICES := 8
## 音频默认查找根目录, 包内资源目录在前, 用户目录在后
const SEARCH_ROOTS := ["res://Assets/Resources/Audio/", "user://audio/"]
## 音频支持的扩展名, 依次尝试
const AUDIO_EXTS := [".ogg", ".mp3", ".wav"]
## 视频支持的扩展名, 依次尝试
const VIDEO_EXTS := [".ogv", ".mp4"]
## 静音音量, 线性 0 对应的 dB 值
const SILENT_DB := -80.0

## 世界是 2D 像素坐标(一格 176x88, 视野约 1280x720), 3D 音效的默认距离标尺按像素给 --
## 300px 以内满音量, 2000px 之外完全听不到; 中间按平方反比衰减.
const DEFAULT_3D_UNIT_SIZE := 300.0
## 3D 音效默认最远距离, 超过后完全听不到
const DEFAULT_3D_MAX_DISTANCE := 2000.0
## 3D 音效默认最大增益 dB
const DEFAULT_3D_MAX_DB := 3.0
## 3D 音效默认声像强度, 0 到 1
const DEFAULT_PAN := 0.6

## 主总线名称, 其余总线都挂到它下面
const BUS_MASTER := "Master"
## 音乐总线名称
const BUS_MUSIC := "Music"
## 音效总线名称
const BUS_SFX := "SFX"
## 语音总线名称
const BUS_VOICE := "Voice"
## 视频总线名称
const BUS_VIDEO := "Video"
## 需要自动创建的总线列表, 不含 Master
const BUS_NAMES := [BUS_MUSIC, BUS_SFX, BUS_VOICE, BUS_VIDEO]

## 音频域 -- 同一时刻只有一个"前台域"(世界/战斗/以后的室内, 副本).
## 本服务不认识任何具体场景, 只按域标签冻结/恢复音乐, 循环音效与语音;
## 谁进谁出由场景自己的生命周期调 EnterZone / DisposeZone.
## global 是"不归属任何域"的声音(UI 提示, 跨场景报警), 任何域切换都不动它.
const ZONE_GLOBAL := &"global"

## 服务宿主节点, 播放器与补间都挂在它下面
var host: Node
## 音频流缓存, 键为路径加循环标记
var streamCache: Dictionary = {}

## 平面音效池(pool 0)与 3D 音效池(pool 1); 句柄 --> {pool, slot}
var sfxPlayers: Array[AudioStreamPlayer] = []
## 3D 音效播放器池
var sfx3dPlayers: Array[AudioStreamPlayer3D] = []
## 平面音效槽位当前占用的句柄, 0 表示空槽
var sfxSlots: Array[int] = []
## 3D 音效槽位当前占用的句柄, 0 表示空槽
var sfx3dSlots: Array[int] = []
## 活跃音效句柄表, 句柄到 pool 与 slot 等记录
var handles: Dictionary = {}
## 通道名到句柄的映射, 同通道新音效会打断旧音效
var channels: Dictionary = {}
## 播放器到完成回调的映射, 换声音前要摘掉旧回调
var slotCallbacks: Dictionary = {}
## 暂停记账 -- 句柄 --> 暂停时的播放位置(秒). 不依赖引擎的 streamPaused 回读,
## 因为部分音频驱动(如无头 Dummy)在暂停期间会把播放实例回收, streamPaused 自行复位.
var pausedPositions: Dictionary = {}
## 下一个待分配的句柄编号, 单调递增
var nextHandle := 1

## 音乐交叉淡入淡出用的播放器 A
var musicA: AudioStreamPlayer
## 音乐交叉淡入淡出用的播放器 B
var musicB: AudioStreamPlayer
## 当前正在使用的音乐播放器
var musicPlayer: AudioStreamPlayer
## 当前音乐键名, 空串表示没有音乐
var musicId := ""
## 当前音乐/语音归属的域; 空 == 没有域(按 global 看待).
var musicZone := &""
## 当前语音归属的域
var voiceZone := &""
## 域栈 -- 栈顶 == 前台域; 下面的域处于冻结态(媒体已暂停并记位置).
var zoneStack: Array[StringName] = []
## 域被冻结时的音乐快照 -- zone --> 曲目 id 与播放位置 pos 的字典.
## 音乐只有一条通道, 换域时不能把上一域的歌丢掉, 回来按这个位置续播.
var zoneMusic: Dictionary = {}
## 因域切换被自动暂停的音效句柄 -- handle --> zone(用户自己 pause 的不进这张表).
var zonePausedHandles: Dictionary = {}
## 音乐默认淡出时长, 秒
var musicFadeOut := 0.4
## 暂停位置(秒); 小于 0 表示未暂停. 同 sfx 的 pausedPositions, 不依赖引擎回读.
var musicPausedPosition := -1.0
## 播放状态自己记 -- 无头 Dummy 驱动下 player.playing 的回读不可靠(实测会闪 0).
var musicActive := false
## 播放器到音乐淡入淡出补间的映射
var fadeTweens: Dictionary = {}

## 单通道语音播放器
var voicePlayer: AudioStreamPlayer
## 语音暂停位置, 秒, 小于 0 表示未暂停
var voicePausedPosition := -1.0
## 语音播放状态自己记, 不依赖引擎回读
var voiceActive := false

## 视频全屏覆盖层节点
var videoLayer: CanvasLayer
## 当前视频播放器
var videoPlayer: VideoStreamPlayer
## 当前视频键名, 空串表示没有视频
var videoId := ""

## 3D 音效听者节点
var listener: AudioListener3D
## 听者跟随来源, 可为 Callable 或 2D 与 3D 节点
var listenerSource: Variant = null
## 听者节点是否已经创建
var listenerReady := false
## 每个 3D 音效句柄的淡出补间 -- 句柄 --> Tween(雨声渐隐用).
var sfxFadeTweens: Dictionary = {}
## 听者节点 setup 即建好(挂在原点); 这个标志只表示"调用方显式指定过听者没有".
var listenerSet := false
## 是否已经提示过未设置听者的警告
var listenerWarned := false
## 带位置的平面音效 -- 句柄 --> {pos, baseDb, unitSize, maxDistance}.
## 距离到音量换算两帧一次(33ms 的更新差听不出来); 起播/挪位时立刻算一次, 不等节流.
var spatial: Dictionary = {}
## 空间音效音量更新节流计数
var spatialTick := 0

## 总线是否已经初始化完成
var busesReady := false


## 初始化音频服务, 创建总线, 播放器与听者
func Setup(host: Node) -> bool:
	self.host = host
	EnsureBuses()
	CreatePlayers()
	EnsureListener()
	return true


## 销毁音频服务, 停掉全部声音并释放节点
func Destroy() -> void:
	StopAllSfx()
	StopMusic(0.0)
	StopVoice()
	StopVideo()
	# 逐个终止残留的音乐淡入淡出补间
	for _tweenValue in fadeTweens.values():
		# 当前遍历到的补间对象
		var _tween := _tweenValue as Tween
		if _tween != null and _tween.is_valid():
			_tween.kill()
	fadeTweens.clear()
	# 清理所有 3D 音效的淡出补间
	for _handle in sfxFadeTweens.keys():
		KillSfxFade(int(_handle))
	# 释放平面音效播放器节点
	for _player in sfxPlayers:
		if is_instance_valid(_player):
			_player.queue_free()
	# 释放 3D 音效播放器节点
	for _player in sfx3dPlayers:
		if is_instance_valid(_player):
			_player.queue_free()
	sfxPlayers.clear()
	sfx3dPlayers.clear()
	sfxSlots.clear()
	sfx3dSlots.clear()
	handles.clear()
	channels.clear()
	# 释放音乐与语音播放器节点
	for _player in [musicA, musicB, voicePlayer]:
		if _player != null and is_instance_valid(_player):
			_player.queue_free()
	musicA = null
	musicB = null
	# 清空音乐播放器引用与状态
	musicPlayer = null
	voicePlayer = null
	listenerSource = null
	listenerSet = false
	zoneStack.clear()
	zoneMusic.clear()
	# 清空自动暂停表, 域归属与音频流缓存
	zonePausedHandles.clear()
	musicZone = &""
	voiceZone = &""
	streamCache.clear()


# ---------------------------------------------------------------- 听者(3D 音效的耳朵)

## 世界坐标(像素)设定听者; 和 PlaySfx3d 传同一套坐标即可.
func SetListener(pos: Vector2) -> void:
	listenerSource = null
	listenerSet = true
	PlaceListener(Vector3(pos.x, pos.y, 0.0))


## 用 3D 世界坐标设置听者位置
func SetListenerWorld(pos: Vector3) -> void:
	listenerSource = null
	listenerSet = true
	PlaceListener(pos)


## 自动跟随 -- 传 Callable(返回 Vector2/Vector3), Node2D 或 Node3D, 每帧由模块 tick 更新.
func FollowListener(source: Variant) -> void:
	listenerSource = source
	listenerSet = source != null
	Tick()


## 返回当前听者位置, 没有听者时返回原点
func ListenerPosition() -> Vector3:
	return listener.position if listener != null else Vector3.ZERO


## 调用方是否显式指定过听者(没指定时 3D 音效按原点算距离, 会警告一次).
func HasListener() -> bool:
	return listenerSet


## 每帧更新听者位置并按节流刷新空间音效音量
func Tick() -> void:
	# 听者跟随(有绑定源才动).
	if listener != null and listenerSource != null:
		# 听者跟随来源算出的位置, 先置空
		var _pos: Variant = null
		# 当前绑定的听者跟随来源
		var _source := listenerSource
		if _source is Callable:
			_pos = (_source as Callable).call()
		elif _source is Node3D and is_instance_valid(_source):
			_pos = (_source as Node3D).global_position
		# 节点来源取全局坐标, 兼容 3D 与 2D
		elif _source is Node2D and is_instance_valid(_source):
			_pos = (_source as Node2D).global_position
		if _pos is Vector3:
			PlaceListener(_pos)
		elif _pos is Vector2:
			# 2D 坐标转 3D 时展平得到的坐标
			var _flat := _pos as Vector2
			PlaceListener(Vector3(_flat.x, _flat.y, 0.0))
	# 空间音效的近大远小 -- 两帧一次; 没设听者/没空间音效时零开销.
	if spatial.is_empty() or not listenerSet:
		return
	spatialTick += 1
	if spatialTick % 2 != 0:
		return
	# 逐个刷新空间音效句柄的音量
	for _handle in spatial.keys():
		UpdateSpatialVolume(int(_handle))

## 确保听者节点存在, 不存在就创建并设为当前
func EnsureListener() -> void:
	if listener != null:
		return
	listener = AudioListener3D.new()
	listener.name = "AudioListener"
	host.add_child(listener)
	listener.make_current()
	listenerReady = true

## 把听者移动到指定 3D 位置
func PlaceListener(pos: Vector3) -> void:
	EnsureListener()
	listener.position = pos


# ---------------------------------------------------------------- 音效(平面, 多路并发)

## 平面音效. 带 "position"(Vector2 世界坐标)就是"空间音效" -- 离听者近响, 远轻,
## 由 tick 每帧按距离改音量; 不带位置就是普通全局音效(UI 点击等).
## 衰减参数 -- unitSize(多近开始衰减, 默认 300px)/ maxDistance(多远到最轻, 默认 2000px)/
## falloffDb(整段距离压低多少 dB, 默认 22).
func PlaySfx(key: String, options: Dictionary = {}) -> int:
	# 取音频流, 失败时下面直接返回
	var _stream := GetStream(key, bool(options.get("loop", false)))
	if _stream == null:
		return -1
	InterruptChannel(str(options.get("channel", "")))
	# 申请一个平面音效空槽
	var _slot := FreeSlot(0)
	# 取槽位对应的平面播放器
	var _player := sfxPlayers[_slot]
	# 注册新句柄并绑定槽位与选项
	var _handle := RegisterHandle(0, _slot, options)
	_player.stream = _stream
	_player.bus = str(options.get("bus", BUS_SFX))
	_player.volume_db = float(options.get("volumeDb", 0.0))
	_player.pitch_scale = maxf(0.01, float(options.get("pitch", 1.0)))
	_player.stream_paused = false
	_player.play()
	# 读取可选的世界坐标位置
	var _position: Variant = options.get("position", null)
	if _position is Vector2:
		spatial[_handle] = {
			"pos": _position as Vector2,
			"baseDb": float(options.get("volumeDb", 0.0)),
			"unitSize": maxf(1.0, float(options.get("unitSize", DEFAULT_3D_UNIT_SIZE))),
			"maxDistance": maxf(1.0, float(options.get("maxDistance", DEFAULT_3D_MAX_DISTANCE))),
			"falloffDb": maxf(0.0, float(options.get("falloffDb", 22.0))),
		}
		# 起播后立刻按当前位置算一次音量
		UpdateSpatialVolume(_handle)
	return _handle


## 空间音效每帧更新 -- 听者位置变了或音源挪了, 就按"到雨区/声源的距离"重算音量.
## 只作用于 spatial 里的句柄; 静止时算出来的 dB 不变也不写回(有阈值).
func UpdateSpatialVolume(handle: int) -> void:
	# 取该句柄的空间音效记录
	var _info: Variant = spatial.get(handle, null)
	if not (_info is Dictionary):
		return
	# 把记录整理为字典引用
	var _data := _info as Dictionary
	# 取句柄对应的平面播放器
	var _player := PlayerOfHandle(handle) as AudioStreamPlayer
	if _player == null:
		return
	# 当前听者位置
	var _listenerPos := listener.position
	# 音源到听者的平面距离
	var _dist := Vector2(_listenerPos.x, _listenerPos.y).distance_to(_data["pos"] as Vector2)
	# 满音量半径
	var _unit := float(_data["unitSize"])
	# 最远可听距离
	var _maxD := float(_data["maxDistance"])
	# 整段距离的音量衰减量
	var _falloff := float(_data["falloffDb"])
	# 中心满音量, 越靠 maxDistance 越轻; 平方曲线, 圈内不至于一下子变没.
	var _t := clampf((_dist - _unit) / maxf(_maxD - _unit, 1.0), 0.0, 1.0)
	# 按平方曲线算出的目标音量 dB
	var _target := float(_data["baseDb"]) - _t * _t * _falloff
	if absf(_player.volume_db - _target) > 0.2:
		_player.volume_db = _target


## 3D 音效 -- 距离近声音高, 距离远声音低(默认 500px 内满音量, 3000px 外静音),
## 左右声像按听者位置自动算. 听者先 SetListener 或 FollowListener.
func PlaySfx3d(key: String, pos: Vector2, options: Dictionary = {}) -> int:
	return PlaySfx3dWorld(key, Vector3(pos.x, pos.y, 0.0), options)


## 用 3D 世界坐标播放 3D 音效
func PlaySfx3dWorld(key: String, pos: Vector3, options: Dictionary = {}) -> int:
	# 取音频流, 失败时返回空句柄
	var _stream := GetStream(key, bool(options.get("loop", false)))
	if _stream == null:
		return -1
	if not listenerSet and not listenerWarned:
		listenerWarned = true
		push_warning("AudioService: 3D 音效未设听者，按原点计算距离；先调 AudioMgr.SetListener(...) 或 FollowListener(...)")
	InterruptChannel(str(options.get("channel", "")))
	# 申请一个 3D 音效空槽
	var _slot := FreeSlot(1)
	# 取槽位对应的 3D 播放器
	var _player := sfx3dPlayers[_slot]
	# 注册新句柄并绑定槽位与选项
	var _handle := RegisterHandle(1, _slot, options)
	_player.stream = _stream
	_player.bus = str(options.get("bus", BUS_SFX))
	_player.volume_db = float(options.get("volumeDb", 0.0))
	_player.pitch_scale = maxf(0.01, float(options.get("pitch", 1.0)))
	_player.unit_size = maxf(1.0, float(options.get("unitSize", DEFAULT_3D_UNIT_SIZE)))
	# 配置 3D 衰减, 声像与位置参数
	_player.max_distance = maxf(0.0, float(options.get("maxDistance", DEFAULT_3D_MAX_DISTANCE)))
	_player.max_db = float(options.get("maxDb", DEFAULT_3D_MAX_DB))
	_player.panning_strength = clampf(float(options.get("panningStrength", DEFAULT_PAN)), 0.0, 1.0)
	_player.attenuation_model = AttenuationModel(str(options.get("attenuation", "inverse"))) as AudioStreamPlayer3D.AttenuationModel
	_player.position = pos
	_player.stream_paused = false
	_player.play()
	return _handle


## 句柄通用控制 -- stop / pause / resume 对平面与 3D 音效都生效.
## 淡出后停止 -- seconds 秒内把音量线性压到静音再停. 雨声离开雨圈时用它做渐隐.
## 重复调用同一个句柄只会重启一条补间, 不会叠加.
func StopFade(handle: int, seconds: float = 0.6) -> void:
	if not handles.has(handle):
		return
	# 取该句柄对应的播放器
	var _player := PlayerOfHandle(handle)
	if _player == null or seconds <= 0.0:
		Stop(handle)
		return
	KillSfxFade(handle)
	# 摘掉空间记账 -- 渐隐期间每帧距离音量不能再覆盖补间.
	spatial.erase(handle)
	# 创建淡出补间
	var _tween := host.create_tween()
	sfxFadeTweens[handle] = _tween
	# 记录起始音量 dB
	var _fromDb := float(_player.volume_db)
	_tween.tween_property(_player, "volume_db", SILENT_DB, seconds)
	_tween.tween_callback(func() -> void:
		if handles.has(handle):
			Stop(handle))


## 终止并移除指定句柄的淡出补间
func KillSfxFade(handle: int) -> void:
	# 取旧的淡出补间
	var _previous: Variant = sfxFadeTweens.get(handle, null)
	if _previous is Tween and (_previous as Tween).is_valid():
		(_previous as Tween).kill()
	sfxFadeTweens.erase(handle)


## 运行中搬动音源(雨区中心移动时跟上) -- 3D 句柄改节点位置, 空间平面句柄改记账位置.
func SetHandlePosition(handle: int, pos: Vector2) -> void:
	if spatial.has(handle):
		(spatial[handle] as Dictionary)["pos"] = pos
		UpdateSpatialVolume(handle)
		return
	SetHandlePositionWorld(handle, Vector3(pos.x, pos.y, 0.0))


## 用 3D 坐标搬动音源, 3D 句柄改节点位置
func SetHandlePositionWorld(handle: int, pos: Vector3) -> void:
	if spatial.has(handle):
		(spatial[handle] as Dictionary)["pos"] = Vector2(pos.x, pos.y)
		UpdateSpatialVolume(handle)
		return
	if not handles.has(handle):
		return
	# 取句柄记录
	var _info := handles[handle] as Dictionary
	if int(_info.get("pool", 0)) != 1:
		return
	# 取句柄对应的 3D 播放器
	var _player := PlayerOf(_info) as AudioStreamPlayer3D
	if _player != null:
		_player.position = pos


## 运行中改音量(淡出取消时恢复原音量用). 空间音效改的是"基准音量", 距离衰减照旧生效.
func SetHandleVolumeDb(handle: int, db: float) -> void:
	if not handles.has(handle):
		return
	KillSfxFade(handle)
	if spatial.has(handle):
		(spatial[handle] as Dictionary)["baseDb"] = db
		UpdateSpatialVolume(handle)
		return
	# 取句柄对应的播放器
	var _player := PlayerOfHandle(handle)
	if _player != null:
		_player.volume_db = db


## 停止指定句柄并释放其槽位与记录
func Stop(handle: int) -> void:
	if not handles.has(handle):
		return
	KillSfxFade(handle)
	spatial.erase(handle)
	# 取句柄记录
	var _info := handles[handle] as Dictionary
	pausedPositions.erase(handle)
	# 取句柄对应的播放器
	var _player := PlayerOf(_info)
	if _player != null:
		ClearSlotCallback(_player)
		_player.stop()
		_player.stream_paused = false
	# 记录所属音效池
	var _pool := int(_info.get("pool", 0))
	# 记录所在槽位
	var _slot := int(_info.get("slot", -1))
	if _pool == 0 and _slot >= 0 and _slot < sfxSlots.size() and sfxSlots[_slot] == handle:
		sfxSlots[_slot] = 0
	elif _pool == 1 and _slot >= 0 and _slot < sfx3dSlots.size() and sfx3dSlots[_slot] == handle:
		sfx3dSlots[_slot] = 0
	ForgetHandle(handle)


## 停止指定音效句柄的外部入口
func StopSfx(handle: int) -> void:
	Stop(handle)


## 音效暂停 == 记住播放位置并停掉播放器(省音频资源), 继续 == 从记下的位置重新起播.
## 不用引擎的 streamPaused -- 部分驱动(无头 Dummy 已实测)在暂停期间回收播放实例,
## 复位 streamPaused 也救不回来, playing 永远回不到 true. 自己记账在所有驱动上行为一致.
func Pause(handle: int) -> void:
	if not handles.has(handle) or pausedPositions.has(handle):
		return
	# 取句柄对应的播放器
	var _player := PlayerOfHandle(handle)
	if _player == null:
		return
	pausedPositions[handle] = _player.get_playback_position()
	_player.stop()


## 从暂停位置继续播放指定句柄
func Resume(handle: int) -> void:
	zonePausedHandles.erase(handle)
	if not pausedPositions.has(handle):
		return
	# 取出并清除暂停位置
	var _position := float(pausedPositions[handle])
	pausedPositions.erase(handle)
	# 取句柄对应的播放器
	var _player := PlayerOfHandle(handle)
	if _player == null:
		return
	_player.play()
	_player.seek(_position)


## 判断句柄当前是否处于暂停态
func IsHandlePaused(handle: int) -> bool:
	return handles.has(handle) and pausedPositions.has(handle)


## 判断句柄当前是否处于播放态
func IsHandlePlaying(handle: int) -> bool:
	if not handles.has(handle) or pausedPositions.has(handle):
		return false
	return true


## 停止全部平面与 3D 音效并清空状态
func StopAllSfx() -> void:
	# 逐个停止平面音效槽并复位
	for _i in range(sfxPlayers.size()):
		ClearSlotCallback(sfxPlayers[_i])
		sfxPlayers[_i].stop()
		sfxPlayers[_i].stream_paused = false
		sfxSlots[_i] = 0
	# 逐个停止 3D 音效槽并复位
	for _i in range(sfx3dPlayers.size()):
		ClearSlotCallback(sfx3dPlayers[_i])
		sfx3dPlayers[_i].stop()
		sfx3dPlayers[_i].stream_paused = false
		sfx3dSlots[_i] = 0
	# 清理所有音效淡出补间
	for _handle in sfxFadeTweens.keys():
		KillSfxFade(int(_handle))
	handles.clear()
	channels.clear()
	slotCallbacks.clear()
	pausedPositions.clear()
	zonePausedHandles.clear()


## 统计当前正在播放且未暂停的音效数量
func SfxPlayingCount() -> int:
	# 累计正在播放的音效数
	var _count := 0
	# 统计平面音效槽
	for _i in range(sfxSlots.size()):
		if int(sfxSlots[_i]) != 0 and not pausedPositions.has(int(sfxSlots[_i])):
			_count += 1
	# 统计 3D 音效槽
	for _i in range(sfx3dSlots.size()):
		if int(sfx3dSlots[_i]) != 0 and not pausedPositions.has(int(sfx3dSlots[_i])):
			_count += 1
	return _count


## 登记新句柄并绑定槽位, 通道与完成回调
func RegisterHandle(pool: int, slot: int, options: Dictionary) -> int:
	# 分配新的句柄编号
	var _handle := nextHandle
	nextHandle += 1
	handles[_handle] = {"pool": pool, "slot": slot, "zone": ZoneOf(options)}
	if pool == 0:
		sfxSlots[slot] = _handle
	else:
		sfx3dSlots[slot] = _handle
	# 读取可选通道名
	var _channel := str(options.get("channel", ""))
	if not _channel.is_empty():
		channels[_channel] = _handle
	# 读取可选完成回调
	var _onFinished: Variant = options.get("onFinished", null)
	# 取句柄对应的播放器
	var _player := PlayerOf(handles[_handle] as Dictionary)
	if _player != null:
		ClearSlotCallback(_player)
		if _onFinished is Callable:
			_player.connect("finished", _onFinished as Callable, CONNECT_ONE_SHOT)
			slotCallbacks[_player] = _onFinished
	return _handle


## 同一播放器换声音前, 先摘掉上一条声音挂的回调 -- 否则上一条被打断,
## 它的 onFinished 会赖在播放器上, 被下一条声音播完时误触发.
func ClearSlotCallback(player: Node) -> void:
	# 取该播放器上一次挂的回调
	var _previous: Variant = slotCallbacks.get(player, null)
	if _previous is Callable and player.is_connected("finished", _previous as Callable):
		player.disconnect("finished", _previous as Callable)
	slotCallbacks.erase(player)


## 打断并停止指定通道上的旧音效
func InterruptChannel(channel: String) -> void:
	if channel.is_empty() or not channels.has(channel):
		return
	Stop(int(channels[channel]))


## 取一个空槽; 全忙就抢句柄最小(最早)的那条. pool -- 0 平面, 1 3D.
## 暂停中的槽算"占用" -- 它在等着继续, 不能被后来的音效顶掉.
func FreeSlot(pool: int) -> int:
	# 按池选择对应的槽位数组
	var _slots: Array[int] = sfxSlots if pool == 0 else sfx3dSlots
	# 先找空闲槽位
	for _i in range(_slots.size()):
		if not SlotIsActive(pool, _i):
			return _i
	# 准备记录最早句柄所在槽位
	var _oldestSlot := 0
	# 准备记录最早的句柄编号
	var _oldestHandle := 0
	# 没有空槽时遍历找出最早句柄
	for _i in range(_slots.size()):
		# 当前槽位占用的句柄
		var _handle := int(_slots[_i])
		if _oldestHandle == 0 or _handle < _oldestHandle:
			_oldestHandle = _handle
			_oldestSlot = _i
	if _oldestHandle != 0:
		Stop(_oldestHandle)
	return _oldestSlot


## 判断槽位是否被任何句柄占用
func SlotIsActive(pool: int, slot: int) -> bool:
	## 有活句柄就算占用(含暂停中的); 句柄为 0 才算空槽. 不看引擎回读.
	return int(sfxSlots[slot]) != 0 if pool == 0 else int(sfx3dSlots[slot]) != 0


## 音效自然播完时清理对应槽位与句柄
func OnSfxFinished(player: Node, pool: int) -> void:
	slotCallbacks.erase(player)
	# 按池选择对应的槽位数组
	var _slots: Array[int] = sfxSlots if pool == 0 else sfx3dSlots
	# 在所有槽位中查找该播放器
	for _i in range(_slots.size()):
		# 先按平面池取槽位播放器
		var _playerAt: Node = sfxPlayers[_i]
		if pool != 0:
			_playerAt = sfx3dPlayers[_i]
		if _playerAt == player:
			if _slots[_i] != 0:
				ForgetHandle(_slots[_i])
				_slots[_i] = 0
			return


## 删除句柄记录并清理关联的暂停与通道状态
func ForgetHandle(handle: int) -> void:
	handles.erase(handle)
	zonePausedHandles.erase(handle)
	# 删除所有指向该句柄的通道映射
	for _channel in channels.keys():
		if int(channels[_channel]) == handle:
			channels.erase(_channel)


## 按句柄记录取出对应的播放器节点
func PlayerOf(info: Dictionary) -> Node:
	# 记录所属音效池
	var _pool := int(info.get("pool", 0))
	# 记录所在槽位
	var _slot := int(info.get("slot", -1))
	if _pool == 0:
		return sfxPlayers[_slot] if _slot >= 0 and _slot < sfxPlayers.size() else null
	return sfx3dPlayers[_slot] if _slot >= 0 and _slot < sfx3dPlayers.size() else null


## 按句柄取出对应的播放器节点
func PlayerOfHandle(handle: int) -> Node:
	if not handles.has(handle):
		return null
	return PlayerOf(handles[handle] as Dictionary)


## 把衰减模型名解析为引擎枚举值
func AttenuationModel(name: String) -> int:
	# 原样优先匹配驼峰写法, 全小写写法兜底
	var _model := name.strip_edges() if name.strip_edges() in ["inverseSquare", "logarithmic"] else name.to_lower()
	match _model:
		"inverseSquare", "square", "inversesquare":
			return AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		"logarithmic", "log":
			return AudioStreamPlayer3D.ATTENUATION_LOGARITHMIC
		"none", "disabled", "flat":
			return AudioStreamPlayer3D.ATTENUATION_DISABLED
	return AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE


# ---------------------------------------------------------------- 音乐

func PlayMusic(key: String, options: Dictionary = {}) -> bool:
	# 是否强制从头重播
	var _restart := bool(options.get("restart", false))
	## 暂停中算同一首 -- 别因为再调一次 PlayMusic 把歌从头放一遍.
	if not _restart and key == musicId and (IsMusicPlaying() or IsMusicPaused()):
		return true
	# 取音乐流, 失败时返回否
	var _stream := GetStream(key, bool(options.get("loop", true)))
	if _stream == null:
		return false
	# 淡入时长, 秒
	var _fadeIn := maxf(0.0, float(options.get("fadeIn", 0.4)))
	# 目标音量 dB
	var _targetDb := float(options.get("volumeDb", 0.0))
	# 旧的音乐播放器
	var _old := musicPlayer
	# 与旧播放器交替的另一台播放器
	var _next := musicB if _old == musicA else musicA
	if _next == null:
		return false
	## 上一条 StopMusic 的淡出补间可能还挂在这台播放器上, 先摘掉, 否则它会把新歌掐掉.
	KillFade(_next)
	if _old != null and musicActive:
		if _fadeIn <= 0.0:
			_old.stop()
		else:
			FadePlayer(_old, _old.volume_db, SILENT_DB, _fadeIn, true)
	# 配置交替播放器并起播新音乐
	_next.stop()
	_next.stream = _stream
	_next.bus = BUS_MUSIC
	_next.pitch_scale = 1.0
	_next.volume_db = _targetDb if _fadeIn <= 0.0 else SILENT_DB
	_next.play()
	if _fadeIn > 0.0:
		FadePlayer(_next, SILENT_DB, _targetDb, _fadeIn, false)
	# 记录音乐状态与域归属
	musicPlayer = _next
	musicId = key
	musicPausedPosition = -1.0
	musicActive = true
	musicZone = ZoneOf(options)
	musicFadeOut = maxf(0.0, float(options.get("fadeOut", 0.4)))
	return true


## 按淡出时长停止当前音乐
func StopMusic(fade: float = -1.0) -> void:
	# 计算实际淡出时长
	var _out := musicFadeOut if fade < 0.0 else maxf(0.0, fade)
	HaltMusic(_out, false)


## 停掉当前音乐但不决定快照去留 -- 域冻结时先记快照再调它(keepSnapshot == true),
## 正常停播/销毁则把本域快照一并作废(false), 避免下次进域"复活"旧歌.
func HaltMusic(fade: float, keepSnapshot: bool) -> void:
	# 记录停播前所属的域
	var _zone := musicZone
	# 记录停播前的播放器
	var _player := musicPlayer
	musicPlayer = null
	musicId = ""
	musicPausedPosition = -1.0
	musicActive = false
	musicZone = &""
	# 按需作废本域快照并处理旧播放器
	if not keepSnapshot and _zone != &"":
		zoneMusic.erase(_zone)
	if _player == null:
		return
	if fade <= 0.0:
		_player.stop()
		return
	FadePlayer(_player, _player.volume_db, SILENT_DB, fade, true)


## 音乐暂停 == 记住位置并停播; 继续 == 从记下的位置重新起播(理由同音效 pause).
func PauseMusic() -> void:
	if musicPlayer == null or musicPausedPosition >= 0.0 or not musicActive:
		return
	musicPausedPosition = musicPlayer.get_playback_position()
	musicPlayer.stop()


## 从暂停位置继续播放当前音乐
func ResumeMusic() -> void:
	if musicPlayer == null or musicPausedPosition < 0.0:
		return
	# 取出并清除音乐暂停位置
	var _position := musicPausedPosition
	musicPausedPosition = -1.0
	musicActive = true
	musicPlayer.play()
	musicPlayer.seek(_position)


## 判断当前音乐是否处于暂停态
func IsMusicPaused() -> bool:
	return musicPlayer != null and musicActive and musicPausedPosition >= 0.0


## 返回当前播放的音乐键名, 没播放时返回空串
func MusicId() -> String:
	return musicId if musicActive else ""


## 判断当前音乐是否正在播放且未暂停
func IsMusicPlaying() -> bool:
	return musicPlayer != null and musicActive and musicPausedPosition < 0.0


## 每条播放器各自一条补间 -- 新旧音乐交叉淡入淡出时不会误杀对方.
func FadePlayer(player: AudioStreamPlayer, fromDb: float, toDb: float, seconds: float, thenStop: bool) -> void:
	KillFade(player)
	# 创建淡入淡出补间
	var _tween := host.create_tween()
	fadeTweens[player] = _tween
	player.volume_db = fromDb
	_tween.tween_property(player, "volume_db", toDb, seconds)
	if thenStop:
		_tween.tween_callback(player.stop)


## 终止并移除指定播放器的音乐淡入淡出补间
func KillFade(player: AudioStreamPlayer) -> void:
	# 取旧的淡入淡出补间
	var _previous: Variant = fadeTweens.get(player, null)
	if _previous is Tween and (_previous as Tween).is_valid():
		(_previous as Tween).kill()
	fadeTweens.erase(player)


# ---------------------------------------------------------------- 语音(单通道, 新的一条顶掉旧的)

func PlayVoice(key: String, options: Dictionary = {}) -> bool:
	# 取语音流, 失败时返回否
	var _stream := GetStream(key, bool(options.get("loop", false)))
	if _stream == null or voicePlayer == null:
		return false
	voicePlayer.stop()
	voicePlayer.stream = _stream
	voicePlayer.bus = BUS_VOICE
	voicePlayer.volume_db = float(options.get("volumeDb", 0.0))
	voicePlayer.pitch_scale = maxf(0.01, float(options.get("pitch", 1.0)))
	# 重置语音暂停位置并记录归属与播放状态
	voicePausedPosition = -1.0
	voiceActive = true
	voiceZone = ZoneOf(options)
	voicePlayer.play()
	return true


## 语音暂停 -- 同音乐, 记位置重播.
func PauseVoice() -> void:
	if voicePlayer == null or voicePausedPosition >= 0.0 or not voiceActive:
		return
	voicePausedPosition = voicePlayer.get_playback_position()
	voicePlayer.stop()


## 从暂停位置继续播放语音
func ResumeVoice() -> void:
	if voicePlayer == null or voicePausedPosition < 0.0:
		return
	# 取出并清除语音暂停位置
	var _position := voicePausedPosition
	voicePausedPosition = -1.0
	voiceActive = true
	voicePlayer.play()
	voicePlayer.seek(_position)


## 判断语音是否正在播放且未暂停
func IsVoicePlaying() -> bool:
	return voicePlayer != null and voiceActive and voicePausedPosition < 0.0


## 停止语音并清空语音状态
func StopVoice() -> void:
	voicePausedPosition = -1.0
	voiceActive = false
	voiceZone = &""
	if voicePlayer != null:
		voicePlayer.stop()


# ---------------------------------------------------------------- 视频

## 返回全屏覆盖层(CanvasLayer); 失败返回 null.
## options -- loop / skippable(点击或 Esc 跳过)/ layer / volumeDb / onFinished 为 Callable
func PlayVideo(key: String, options: Dictionary = {}) -> Variant:
	# 解析视频文件路径
	var _path := ResolveVideoPath(key)
	if _path.is_empty():
		push_warning("AudioService: 找不到视频 " + key)
		return null
	# 按平台创建视频流
	var _stream := MakeVideoStream(_path)
	if _stream == null:
		push_warning("AudioService: 该平台播不了这个视频（桌面只认 .ogv，mp4 需抖音运行时）: " + _path)
		return null
	StopVideo()
	# 创建全屏视频覆盖层
	var _layer := CanvasLayer.new()
	_layer.name = "AudioVideoOverlay"
	_layer.layer = int(options.get("layer", 120))
	# 创建视频播放器节点
	var _player := VideoStreamPlayer.new()
	_player.name = "Video"
	_player.stream = _stream
	_player.expand = true
	_player.bus = BUS_VIDEO
	_player.volume_db = float(options.get("volumeDb", 0.0))
	_layer.add_child(_player)
	# 把视频铺满覆盖层并挂到宿主节点
	_player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(_layer)
	videoLayer = _layer
	videoPlayer = _player
	videoId = key
	# 读取可选完成回调
	var _onFinished: Variant = options.get("onFinished", null)
	_player.finished.connect(OnVideoFinished.bind(_onFinished))
	if bool(options.get("skippable", false)):
		_player.guiInput.connect(OnVideoGuiInput)
	_player.play()
	return _layer


## 暂停当前视频
func PauseVideo() -> void:
	if videoPlayer != null and is_instance_valid(videoPlayer):
		videoPlayer.paused = true


## 继续播放当前视频
func ResumeVideo() -> void:
	if videoPlayer != null and is_instance_valid(videoPlayer):
		videoPlayer.paused = false


## 判断当前视频是否暂停
func IsVideoPaused() -> bool:
	return videoPlayer != null and is_instance_valid(videoPlayer) and videoPlayer.paused


## 停止并销毁当前视频与覆盖层
func StopVideo() -> void:
	if videoPlayer != null and is_instance_valid(videoPlayer):
		videoPlayer.stop()
	if videoLayer != null and is_instance_valid(videoLayer):
		videoLayer.queue_free()
	videoPlayer = null
	videoLayer = null
	videoId = ""


## 判断当前视频是否正在播放
func IsVideoPlaying() -> bool:
	return videoPlayer != null and is_instance_valid(videoPlayer) and videoPlayer.isPlaying()


## 返回当前视频键名
func CurrentVideoId() -> String:
	return videoId


## 视频播放结束时清理并回调调用方
func OnVideoFinished(onFinished: Variant) -> void:
	# 先记下结束的视频键名
	var _finishedId := videoId
	StopVideo()
	if onFinished is Callable:
		(onFinished as Callable).call(_finishedId)


## 可跳过视频的点击与 Esc 输入处理
func OnVideoGuiInput(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		StopVideo()
	elif event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		StopVideo()


## 把视频键解析为可播放路径, 失败返回空串
func ResolveVideoPath(key: String) -> String:
	if key.begins_with("http://") or key.begins_with("https://"):
		return key
	# 先试原键再试各扩展名候选
	for _candidate in [key] + VideoCandidates(key):
		# 当前候选路径
		var _path := str(_candidate)
		if _path.begins_with("res://") or _path.begins_with("user://"):
			if ResourceLoader.exists(_path) or FileAccess.file_exists(_path):
				return _path
	return ""


## 生成视频候选路径列表
func VideoCandidates(key: String) -> Array:
	# 存放候选路径的结果数组
	var _out: Array = []
	if not key.get_extension().is_empty():
		# 带扩展名时只按各根目录拼接
		for _root in SearchRoots():
			_out.append(str(_root) + key)
		return _out
	# 不带扩展名时按各根目录遍历
	for _root in SearchRoots():
		# 逐个视频扩展名拼接候选
		for _ext in VIDEO_EXTS:
			_out.append(str(_root) + key + str(_ext))
	return _out


## 按扩展名与平台能力创建视频流
func MakeVideoStream(path: String) -> VideoStream:
	# 小写路径用于判断扩展名
	var _lower := path.to_lower()
	if _lower.ends_with(".ogv"):
		if ResourceLoader.exists(path):
			# 尝试以资源方式加载
			var _resource: Variant = load(path)
			if _resource is VideoStream:
				return _resource as VideoStream
		# 资源加载失败时直接构造 Theora 流
		var _theora := VideoStreamTheora.new()
		_theora.set_file(path)
		return _theora
	## mp4 / 远程地址 -- 只有抖音运行时带 TTVideoStream 原生类, 走 tt 的门面.
	if ClassDB.class_exists("TTVideoStream"):
		# 查找抖音运行时的 tt 门面节点
		var _ttNode: Node = null
		if host != null and host.is_inside_tree():
			_ttNode = host.get_node_or_null("/root/tt")
		if _ttNode != null and _ttNode.has_method("create_video_stream"):
			# 调用原生方法创建视频流
			var _stream: Variant = _ttNode.call("create_video_stream", path)
			if _stream is VideoStream:
				return _stream as VideoStream
	if ResourceLoader.exists(path):
		# 最后尝试按资源加载
		var _resource: Variant = load(path)
		if _resource is VideoStream:
			return _resource as VideoStream
	return null


# ---------------------------------------------------------------- 音量 / 静音

func SetVolume(kind: String, value: float) -> void:
	# 解析并查找目标总线索引
	var _bus := BusIndex(NormalizeKind(kind))
	if _bus < 0:
		return
	# 把音量限制在线性 0 到 1
	var _linear := clampf(value, 0.0, 1.0)
	AudioServer.set_bus_volume_db(_bus, linear_to_db(_linear) if _linear > 0.0 else SILENT_DB)


## 读取指定总线类型的线性音量
func GetVolume(kind: String) -> float:
	# 解析并查找目标总线索引
	var _bus := BusIndex(NormalizeKind(kind))
	if _bus < 0:
		return 0.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(_bus)), 0.0, 1.0)


## 设置指定总线类型的静音状态
func SetMute(kind: String, muted: bool) -> void:
	# 解析并查找目标总线索引
	var _bus := BusIndex(NormalizeKind(kind))
	if _bus < 0:
		return
	AudioServer.set_bus_mute(_bus, muted)


## 判断指定总线类型是否静音
func IsMuted(kind: String) -> bool:
	# 解析并查找目标总线索引
	var _bus := BusIndex(NormalizeKind(kind))
	return _bus >= 0 and AudioServer.is_bus_mute(_bus)


## 切换指定总线类型的静音状态并返回新状态
func ToggleMute(kind: String) -> bool:
	# 计算切换后的静音状态
	var _next := not IsMuted(kind)
	SetMute(kind, _next)
	return _next


## 一把暂停 / 继续 -- 音效, 音乐, 语音, 视频全算(游戏暂停, 看广告, 切后台时用).
## 音效按句柄逐个暂停(保住各自的播放位置); 音乐/语音/视频用引擎暂停.
func PauseAll() -> void:
	# 逐个暂停所有活跃音效句柄
	for _handle in handles.keys():
		Pause(int(_handle))
	if musicPlayer != null and IsMusicPlaying():
		PauseMusic()
	if voicePlayer != null and IsVoicePlaying():
		PauseVoice()
	if videoPlayer != null and is_instance_valid(videoPlayer) and videoPlayer.isPlaying():
		videoPlayer.paused = true


## 继续所有被暂停的音效, 音乐, 语音与视频
func ResumeAll() -> void:
	# 逐个继续被暂停的音效句柄
	for _handle in pausedPositions.keys():
		Resume(int(_handle))
	ResumeMusic()
	ResumeVoice()
	if videoPlayer != null and is_instance_valid(videoPlayer):
		videoPlayer.paused = false


## 把总线类型别名统一为标准总线名
func NormalizeKind(kind: String) -> String:
	match kind.to_lower():
		"master", "all":
			return BUS_MASTER
		"music", "bgm":
			return BUS_MUSIC
		# 其余总线别名逐项映射到标准名
		"sfx", "se", "sound", "effect":
			return BUS_SFX
		"voice", "dialog":
			return BUS_VOICE
		"video", "movie":
			return BUS_VIDEO
	return kind


## 按总线名查找总线索引, 不存在返回负一
func BusIndex(busName: String) -> int:
	# 遍历当前所有总线匹配名称
	for _i in range(AudioServer.bus_count):
		if AudioServer.get_bus_name(_i) == busName:
			return _i
	return -1


# ---------------------------------------------------------------- 资源

func GetStream(key: String, loop: bool) -> AudioStream:
	# 解析音频文件路径
	var _path := ResolveAudioPath(key)
	if _path.is_empty():
		push_warning("AudioService: 找不到音频 " + key)
		return null
	# 路径加循环标记作为缓存键
	var _cacheKey := _path + ("|loop" if loop else "|once")
	if streamCache.has(_cacheKey):
		return streamCache[_cacheKey] as AudioStream
	# 加载音频流
	var _stream := LoadStream(_path)
	if _stream == null:
		push_warning("AudioService: 音频格式加载失败 " + _path)
		return null
	ApplyLoop(_stream, loop)
	streamCache[_cacheKey] = _stream
	return _stream


## 把音频键解析为可播放路径, 失败返回空串
func ResolveAudioPath(key: String) -> String:
	if key.is_empty():
		return ""
	if key.begins_with("res://") or key.begins_with("user://"):
		return key if (ResourceLoader.exists(key) or FileAccess.file_exists(key)) else ""
	# 逐个尝试候选路径
	for _candidate in AudioCandidates(key):
		# 当前候选路径
		var _path := str(_candidate)
		if ResourceLoader.exists(_path) or FileAccess.file_exists(_path):
			return _path
	return ""


## 生成音频候选路径列表
func AudioCandidates(key: String) -> Array:
	# 存放候选路径的结果数组
	var _out: Array = []
	# 判断键里是否已带扩展名
	var _hasExt := not key.get_extension().is_empty()
	# 按查找根目录逐个拼接
	for _rootValue in SearchRoots():
		# 当前根目录字符串
		var _root := str(_rootValue)
		if _hasExt:
			_out.append(_root + key)
			continue
		# 逐个音频扩展名拼接候选
		for _extValue in AUDIO_EXTS:
			_out.append(_root + key + str(_extValue))
	return _out


## 热更目录排最前 -- 音频被排除出包后从 user 目录的 content/<版本>/audio/ 取, 取不到再回退包内.
func SearchRoots() -> Array:
	# 取热更音频根目录
	var _remote := RemoteAudioRoot()
	if _remote.is_empty():
		return SEARCH_ROOTS
	return [_remote] + SEARCH_ROOTS


## 取热更音频根目录, 不可用时返回空串
func RemoteAudioRoot() -> String:
	if host == null or not is_instance_valid(host) or not host.has_method("Assets"):
		return ""
	# 通过宿主取资源网关
	var _gateway: AssetGateway = host.call("Assets")
	if _gateway == null:
		return ""
	# 取网关注册的远程资源根
	var _root := _gateway.RemoteRoot()
	if _root.is_empty():
		return ""
	return _root.path_join("audio") + "/"


## 按扩展名从资源或文件加载音频流
func LoadStream(path: String) -> AudioStream:
	if ResourceLoader.exists(path):
		# 尝试以资源方式加载
		var _resource: Variant = load(path)
		if _resource is AudioStream:
			return _resource as AudioStream
	if not FileAccess.file_exists(path):
		return null
	# 文件存在时按扩展名分别加载
	match path.get_extension().to_lower():
		"ogg":
			return AudioStreamOggVorbis.load_from_file(path) as AudioStream
		"mp3":
			return AudioStreamMP3.load_from_file(path) as AudioStream
		"wav":
			return AudioStreamWAV.load_from_file(path) as AudioStream
	return null


## 按流类型设置是否循环播放
func ApplyLoop(stream: AudioStream, loop: bool) -> void:
	if stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = loop
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = loop


# ---------------------------------------------------------------- 音频域(场景音频会话)

## 当前前台域; 没有域时返回 global(登录/选人这些无域页面).
func CurrentZone() -> StringName:
	return zoneStack.back() if not zoneStack.is_empty() else ZONE_GLOBAL


## 进入一个域 -- 把上一个前台域冻结(音乐记位置停播, 循环音效暂停, 语音暂停),
## 再把本域上次的快照恢复出来. 栈里已有同名域会先摘掉再压顶(重进按新进处理).
## 场景边界各调一次即可; 稳态不调.
func EnterZone(id: StringName) -> void:
	# 统一后的目标域
	var _zone := NormalizeZone(id)
	if _zone == ZONE_GLOBAL:
		return
	if not zoneStack.is_empty() and zoneStack.back() == _zone:
		return
	# 记录切换前的前台域
	var _previous := CurrentZone()
	zoneStack.erase(_zone)
	if _previous != ZONE_GLOBAL:
		FreezeZone(_previous)
	zoneStack.append(_zone)
	ThawZone(_zone)


## 退出并销毁一个域(战斗打完, 场景卸载) -- 属于它的音乐/音效/语音全部停掉,
## 快照作废; 它若在前台, 恢复下面那一域到原位.
func DisposeZone(id: StringName) -> void:
	# 统一后的目标域
	var _zone := NormalizeZone(id)
	if _zone == ZONE_GLOBAL:
		return
	# 记录该域是否位于栈顶
	var _wasTop: bool = not zoneStack.is_empty() and zoneStack.back() == _zone
	zoneStack.erase(_zone)
	DisposeZoneMedia(_zone)
	if _wasTop:
		ThawZone(CurrentZone())


## 场景整体退出(世界退树) -- 所有域一起销毁, global 声音不受影响.
func ResetZones() -> void:
	while not zoneStack.is_empty():
		# 逐个取出栈顶域
		var _zone: StringName = zoneStack.back()
		zoneStack.pop_back()
		DisposeZoneMedia(_zone)
	zoneMusic.clear()
	zonePausedHandles.clear()


## 把域值统一为标准域标签, 空值按 global 处理
func NormalizeZone(value: Variant) -> StringName:
	# 把输入转成字符串名
	var _zone := StringName(str(value))
	return ZONE_GLOBAL if String(_zone).is_empty() else _zone


## 播放时定域 -- options.zone 显式指定(含 "global"), 否则跟当前前台域.
func ZoneOf(options: Dictionary) -> StringName:
	# 读取选项里的域字段
	var _raw: Variant = options.get("zone", null)
	if _raw == null or str(_raw).is_empty():
		return CurrentZone()
	return NormalizeZone(StringName(str(_raw)))


## 冻结一域 -- 媒体全部停下并记好位置, 回来时 ThawZone 还原.
func FreezeZone(zone: StringName) -> void:
	if zone == ZONE_GLOBAL:
		return
	if musicZone == zone and musicActive:
		# 先取已记录的暂停位置
		var _pos := musicPausedPosition
		if _pos < 0.0 and musicPlayer != null:
			_pos = musicPlayer.get_playback_position()
		zoneMusic[zone] = {"id": musicId, "_pos": maxf(_pos, 0.0)}
		HaltMusic(0.2, true)
	# 复制句柄列表后逐个检查
	for _handle in handles.keys().duplicate():
		# 取句柄记录
		var _info: Dictionary = handles.get(_handle, {})
		if _info.is_empty() or NormalizeZone(_info.get("zone", ZONE_GLOBAL)) != zone:
			continue
		if IsHandlePlaying(int(_handle)):
			Pause(int(_handle))
			zonePausedHandles[int(_handle)] = zone
	if voiceZone == zone and IsVoicePlaying():
		PauseVoice()


## 恢复一域 -- 先把该域冻结时的音乐按原位置接上, 再把自动暂停的音效/语音继续.
func ThawZone(zone: StringName) -> void:
	if zone == ZONE_GLOBAL:
		return
	# 取该域冻结时的音乐快照
	var _snapshot: Variant = zoneMusic.get(zone, null)
	if _snapshot is Dictionary:
		# 把快照整理为字典引用
		var _entry := _snapshot as Dictionary
		# 读取快照里的曲目键名
		var _track := str(_entry.get("id", ""))
		# 读取快照里的播放位置
		var _pos := float(_entry.get("_pos", 0.0))
		zoneMusic.erase(zone)
		if not _track.is_empty() and PlayMusic(_track, {"fadeIn": 0.35, "zone": zone}):
			if musicPlayer != null and _pos > 0.05:
				musicPlayer.seek(_pos)
	# 复制自动暂停表后逐个恢复
	for _handle in zonePausedHandles.keys().duplicate():
		if NormalizeZone(zonePausedHandles[_handle]) != zone:
			continue
		zonePausedHandles.erase(_handle)
		Resume(int(_handle))
	if voiceZone == zone and voicePausedPosition >= 0.0:
		ResumeVoice()


## 销毁一域的全部媒体(前台或冻结中都算), 并让它的快照作废.
func DisposeZoneMedia(zone: StringName) -> void:
	zoneMusic.erase(zone)
	if musicZone == zone:
		HaltMusic(0.3, false)
	if voiceZone == zone:
		StopVoice()
	# 复制句柄列表后逐个销毁
	for _handle in handles.keys().duplicate():
		# 取句柄记录
		var _info: Dictionary = handles.get(_handle, {})
		if _info.is_empty() or NormalizeZone(_info.get("zone", ZONE_GLOBAL)) != zone:
			continue
		Stop(int(_handle))
	# 清理该域的自动暂停记录
	for _handle in zonePausedHandles.keys().duplicate():
		if NormalizeZone(zonePausedHandles[_handle]) == zone:
			zonePausedHandles.erase(_handle)


# ---------------------------------------------------------------- 装配

func EnsureBuses() -> void:
	if busesReady:
		return
	# 逐个确保业务总线存在
	for _busName in BUS_NAMES:
		if BusIndex(str(_busName)) >= 0:
			continue
		AudioServer.add_bus()
		# 新总线创建后的索引
		var _idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(_idx, str(_busName))
		AudioServer.set_bus_send(_idx, BUS_MASTER)
	busesReady = true


## 创建音效池, 音乐与语音播放器
func CreatePlayers() -> void:
	# 创建默认数量的平面音效播放器
	for _i in range(DEFAULT_SFX_VOICES):
		# 当前新建的平面播放器
		var _player := AudioStreamPlayer.new()
		_player.name = "SFX_%d" % _i
		_player.bus = BUS_SFX
		host.add_child(_player)
		_player.finished.connect(OnSfxFinished.bind(_player, 0))
		sfxPlayers.append(_player)
		sfxSlots.append(0)
	# 创建默认数量的 3D 音效播放器
	for _i in range(DEFAULT_SFX3D_VOICES):
		# 当前新建的 3D 播放器
		var _player3d := AudioStreamPlayer3D.new()
		_player3d.name = "SFX3D_%d" % _i
		_player3d.bus = BUS_SFX
		_player3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		_player3d.unit_size = DEFAULT_3D_UNIT_SIZE
		_player3d.max_distance = DEFAULT_3D_MAX_DISTANCE
		_player3d.panning_strength = DEFAULT_PAN
		HostAdd3d(_player3d)
		# 绑定完成回调并加入 3D 音效池
		_player3d.finished.connect(OnSfxFinished.bind(_player3d, 1))
		sfx3dPlayers.append(_player3d)
		sfx3dSlots.append(0)
	musicA = AudioStreamPlayer.new()
	musicA.name = "MusicA"
	musicA.bus = BUS_MUSIC
	host.add_child(musicA)
	# 创建两台交替使用的音乐播放器
	musicB = AudioStreamPlayer.new()
	musicB.name = "MusicB"
	musicB.bus = BUS_MUSIC
	host.add_child(musicB)
	voicePlayer = AudioStreamPlayer.new()
	voicePlayer.name = "Voice"
	voicePlayer.bus = BUS_VOICE
	host.add_child(voicePlayer)


## 3D 播放器与听者都挂在这个模块节点下; AudioServer 不要求存在 3D 世界或 Camera3D.
func HostAdd3d(node: Node3D) -> void:
	host.add_child(node)
