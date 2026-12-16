extends UIView

# 分离物品, 从当前堆叠分出指定数量到同背包空格 .
# 只负责数量选择与调用数据服务, 结果由打开方经回调刷新 .

# 角色头像 .
const HERO_PORTRAIT := preload("res://Assets/Scripts/UI/HeroPortrait.gd")

# 物品名 .
@onready var itemNameLabel: Label = %ItemName
# 图标 .
@onready var icon: TextureRect = %ItemIcon
# 数量 .
@onready var qtyValue: Label = %QtyValue
# 减按钮 .
@onready var minusButton: Button = %MinusButton
# 加按钮 .
@onready var plusButton: Button = %PlusButton
# 提示行 .
@onready var hintLabel: Label = %Hint
# 取消按钮 .
@onready var cancelButton: Button = %CancelButton
# 确定按钮 .
@onready var confirmButton: Button = %ConfirmButton

# 物品 uid .
var uid := ""
# 背包序号 .
var bag := -1
# 可分上限 .
var maxQty := 1
# 当前数量 .
var qty := 1


# 读参数并接按钮 .
func OnOpen() -> void:
	uid = str(Args.get("uid", ""))
	bag = int(Args.get("bag", -1))
	maxQty = maxi(1, int(Args.get("maxQty", 1)))
	qty = 1
	# 取数据服务 .
	var _data = DataMgr.Instance
	# 按 uid 查当前物品堆叠 .
	var _stack: Dictionary = _data.StackByUid(uid)
	if _stack.is_empty():
		itemNameLabel.text = "物件不存在"
		hintLabel.text = "它可能已经被移动或消耗。"
		confirmButton.disabled = true
	else:
		# 取物品定义填名称与图标 .
		var _def: Dictionary = _data.Item(str(_stack.get("defId", "")))
		itemNameLabel.text = "%s ×%d" % [str(_def.get("name", "")), int(_stack.get("qty", 1))]
		icon.texture = HERO_PORTRAIT.ItemTexture(Kernel.Assets, _data, _def)
	minusButton.pressed.connect(ChangeQty.bind(-1))
	plusButton.pressed.connect(ChangeQty.bind(1))
	cancelButton.pressed.connect(Close)
	confirmButton.pressed.connect(OnConfirm)
	Refresh()


# 改数量 .
func ChangeQty(delta: int) -> void:
	qty = clampi(qty + delta, 1, maxQty)
	hintLabel.text = ""
	Refresh()


# 刷新数量与按钮可用态 .
func Refresh() -> void:
	qtyValue.text = str(qty)
	minusButton.disabled = qty <= 1
	plusButton.disabled = qty >= maxQty


# 确认分离并回调 .
func OnConfirm() -> void:
	# 调用数据服务分离堆叠 .
	var _result: Dictionary = DataMgr.Instance.SplitStack(uid, qty, bag)
	if not bool(_result.get("ok", false)):
		hintLabel.text = str(_result.get("message", "分离失败"))
		return
	# 取成功后的回调 .
	var _callback: Variant = Args.get("onDone")
	if _callback is Callable and (_callback as Callable).is_valid():
		_callback.call(_result)
	Close()


# 返回键关闭 .
func OnBack() -> bool:
	Close()
	return true
