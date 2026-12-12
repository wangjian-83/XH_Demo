extends Node

## 收线流程探针（面板级，不加载世界，秒级）：
##   A) 打开：未甩杆、收线禁用；
##   B) 甩杆：触发 on_cast、上钩时刻一次算定落在 2~10 秒、收线解锁；
##   C) 未咬钩收线：不上鱼、触发 on_reel、按钮复位；
##   D) 咬钩（on_bite 开）→ 窗口内收线：要么走飞鱼过场后入篓（落篓才 +1）、要么脱钩；
##   E) 咬钩窗口超时：鱼跑（on_bite 关）、进入 ESCAPED、不再二咬；收线复位这竿落空；
##   F) 鱼篓上限：满 20 后不再增加；
##   G) 面板自动 _process 在跑（等待倒计时真实递减）。
## 面板 _process 手动驱动（set_process(false)），时间线完全确定。
## 用法：Godot --headless --path . res://tests/FishReelProbe.tscn

const PANEL_SCENE := "res://Assets/Resources/UI/Fishing/FishingPanel.tscn"

var passCount := 0
var fail := 0
var firstFail := ""
var castN := 0
var reelN := 0
var biteEvents: Array[bool] = []
var finished := false


func _ready() -> void:
	seed(20261202)
	Run.call_deferred()


func Run() -> void:
	var _packed := load(PANEL_SCENE) as PackedScene
	Check(_packed != null, "aSceneLoads")
	if _packed == null:
		Finish()
		return
	var _panel: Control = _packed.instantiate()
	add_child(_panel)
	_panel.call("Open", {
		"spot": [10, 10],
		"onCast": func() -> void: castN += 1,
		"onReel": func() -> void: reelN += 1,
		"onBite": func(on: bool) -> void: biteEvents.append(on),
		"spotScreenPos": func() -> Vector2: return Vector2(320.0, 300.0),
	}, null)
	_panel.set_process(false)
	await get_tree().process_frame
	var _rod: Button = _panel.get_node("BottomBar/RodButton")
	var _reel: Button = _panel.get_node("BottomBar/ReelButton")
	var _status: Label = _panel.find_child("StatusLabel", true, false)
	var _grid: GridContainer = _panel.find_child("BasketGrid", true, false)
	var _bag: GridContainer = _panel.find_child("BagGrid", true, false)
	var _banner: Label = _panel.find_child("Banner", true, false)
	var _bar: ProgressBar = _panel.find_child("WaitBar", true, false)
	Check(_rod != null and _reel != null and _status != null and _grid != null
		and _bag != null and _banner != null and _bar != null, "aNodes")
	if _rod == null or _reel == null or _status == null or _grid == null:
		Finish()
		return
	# A 初始态
	Check(not _rod.disabled, "aRodEnabled")
	Check(_reel.disabled, "aReelDisabled")
	Check(not _bar.visible, "aBarHidden")
	# B 甩杆：上钩时刻一次算定
	_panel.call("OnRodPressed")
	Check(castN == 1, "bCastCalled")
	Check(int(_panel.get("phase")) == 1, "bWaiting")
	var _wait: float = _panel.get("countdown")
	Check(_wait >= 2.0 and _wait <= 10.0, "bBiteTimeOnce", "countdown=%f" % _wait)
	Check(not _reel.disabled, "bReelEnabled")
	Check(_rod.disabled, "bRodDisabled")
	Check(_banner.text.contains("甩杆"), "bBannerCast", _banner.text)
	Check(_bar.visible and _bar.value == 0.0, "bBarShown", "v=%f" % _bar.value)
	# C 未咬钩收线：空收、回站立、可再甩
	_panel.call("OnReelPressed")
	Check(reelN == 1, "cReelCalled")
	Check(int(_panel.get("phase")) == 0, "cIdle")
	Check(_grid.get_child_count() == 0, "cNoFish")
	Check(not _rod.disabled and _reel.disabled, "cButtonsReset")
	Check(_status.text.contains("还没咬钩"), "cStatus", _status.text)
	Check(_banner.text.contains("收线"), "cBannerReel", _banner.text)
	Check(biteEvents.is_empty(), "cNoBiteEvent")
	# D 咬钩后收线
	_panel.call("OnRodPressed")
	ForceBite(_panel)
	Check(int(_panel.get("phase")) == 2, "dBite")
	Check(biteEvents == [true], "dBiteEventOn", str(biteEvents))
	Check(_status.text.contains("咬钩"), "dStatusBite", _status.text)
	Check(_banner.text.contains("上钩"), "dBannerBite", _banner.text)
	Check(not _bar.visible, "dBarHiddenAtBite")
	_panel.call("OnReelPressed")
	Check(reelN == 2, "dReelCalled")
	Check(int(_panel.get("phase")) == 0, "dIdleAfterCatch")
	Check(biteEvents == [true, false], "dBiteEventOff", str(biteEvents))
	var _flying := _status.text.contains("上鱼了")
	if _flying:
		# 飞鱼过场：没落地之前鱼篓不应该 +1
		Check(_grid.get_child_count() == 0, "dNotLandedYet")
		await get_tree().create_timer(0.9).timeout
		Check(_grid.get_child_count() == 1, "dLandedAfterFly", _status.text)
		Check(_bag.get_child_count() == 1, "dBagMatchesBasket")
		Check(_status.text.contains("钓到一条"), "dCatchStatus", _status.text)
		Check(_banner.text.contains("钓到") and _banner.text.contains("鱼篓"),
			"dBannerCatch", _banner.text)
	else:
		Check(_grid.get_child_count() == 0, "dNoFish")
		Check(_status.text.contains("脱钩"), "dMissText", _status.text)
		Check(_banner.text.contains("脱钩"), "dBannerMiss", _banner.text)
	# E 咬钩窗口超时 → 鱼跑（ESCAPED），不再二咬；收线落空复位
	_panel.call("OnRodPressed")
	ForceBite(_panel)
	Check(biteEvents == [true, false, true], "eBiteOnAgain", str(biteEvents))
	_panel.call("_process", 3.0)
	Check(int(_panel.get("phase")) == 3, "eEscaped")
	Check(biteEvents == [true, false, true, false], "eBiteOffEscape", str(biteEvents))
	Check(_status.text.contains("跑了"), "eEscapeText", _status.text)
	Check(_banner.text.contains("跑了"), "eBannerEscape", _banner.text)
	_panel.call("_process", 100.0)
	Check(int(_panel.get("phase")) == 3, "eNoSecondBite")
	_panel.call("OnReelPressed")
	Check(int(_panel.get("phase")) == 0, "eReelFromEscaped")
	Check(_status.text.contains("空了"), "eEmptyText", _status.text)
	Check(not _rod.disabled and _reel.disabled, "eButtonsReset")
	# F 鱼篓上限
	var _full: Array[String] = []
	for _i in range(20):
		_full.append("鲫鱼")
	_panel.set("basket", _full)
	_panel.call("RefreshBasket")
	Check(_grid.get_child_count() == 20, "fGridFull")
	Check(_bag.get_child_count() == 20, "fBagFull")
	_panel.call("OnRodPressed")
	ForceBite(_panel)
	_panel.call("OnReelPressed")
	var _afterCount: int = (_panel.get("basket") as Array).size()
	Check(_afterCount == 20, "fCapHolds", "size=%d" % _afterCount)
	# G 自动 _process 真的在跑（真实游戏里不是只有探针手动喂帧）
	_panel.set_process(true)
	_panel.call("OnRodPressed")
	var _c0: float = _panel.get("countdown")
	await get_tree().create_timer(0.6).timeout
	var _c1: float = _panel.get("countdown")
	Check(_c1 < _c0 - 0.3, "gAutoProcess", "c0=%f c1=%f" % [_c0, _c1])
	Check(_bar.visible and _bar.value > 1.0, "gBarAdvances", "v=%f" % _bar.value)
	_panel.set_process(false)
	_panel.call("OnReelPressed")
	_panel.call("Close")
	Finish()


## 把等待倒计时拨到尽头，驱动一拍 _process 触发咬钩。
func ForceBite(panel: Control) -> void:
	panel.set("countdown", 0.001)
	panel.call("_process", 0.05)


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("PROBE %s FAIL%s" % [label, "" if detail.is_empty() else ": " + detail])


func Finish() -> void:
	if finished:
		return
	finished = true
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
