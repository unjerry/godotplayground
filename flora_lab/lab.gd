@tool
## F6 独立实验。规则存在 Rules 资源里，按键只负责调用 Model。
extends ColorRect

const Rules = preload("rules.gd")
const Genome = preload("genome.gd")
const Model = preload("lab_model.gd")
const Board = preload("board.gd")
@export var rules: Rules
@onready var desk: Board = $Desk
@onready var targets := [$Desk/Fold, $Desk/Lift, $Desk/Stability, $Desk/Resonance]
@onready var machines := [$Desk/Bag, $Desk/Coater, $Desk/Instrument]
var model: Model

func _ready() -> void:
	if not rules:
		rules = Rules.new()
	model = Model.new(rules)
	desk.model = model
	if Engine.is_editor_hint():
		# 编辑器只预览，避免把运行时的按钮状态和样式写回场景。
		desk.note = "选中 FloraLab，在 Rules 调整参数。按 F6 用新参数开始实验。"
		desk.queue_redraw()
		return
	resized.connect(_layout)
	_layout()
	for i in targets.size():
		targets[i].pressed.connect(_target.bind(i))
	for i in machines.size():
		machines[i].pressed.connect(_build.bind(i))
		desk.style(machines[i], true)
	for button in [$Desk/Restore, $Desk/KeepA, $Desk/KeepB, $Desk/Trial]:
		desk.style(button, false)
	$Desk/KeepA.pressed.connect(_keep.bind(0))
	$Desk/KeepB.pressed.connect(_keep.bind(1))
	$Desk/Restore.pressed.connect(_restore)
	$Desk/Action.pressed.connect(_action)
	$Desk/Trial.pressed.connect(_trial)
	_update("先采收晶果，再从右侧选一件设备。每株可先留种一次，留种会替换选中的亲本。")

func _layout() -> void:
	var ratio := minf(size.x / desk.size.x, size.y / desk.size.y)
	desk.scale = Vector2.ONE * ratio
	desk.position = (size - desk.size * ratio) * 0.5

func _process(delta: float) -> void:
	if not model or model.phase != Model.Phase.GROWING:
		return
	model.advance(delta)
	desk.queue_redraw()
	if model.phase == Model.Phase.RIPE:
		_update("晶果已成熟。比较右侧的预测值，喜欢这株的性状可以在采收前留种。")

func _action() -> void:
	match model.phase:
		Model.Phase.RIPE:
			model.harvest()
			_update("已收获 1 份晶果。每份只够制造一件设备，已有更强的模块会保留。")
		Model.Phase.HARVESTED:
			model.discard()
			_update("本份晶果已弃用，可以重新杂交。")
		Model.Phase.SPENT:
			model.sow()
			_update("已从两个亲本各抽取一个数值。生长中的植株不受后续调节影响。")

func _build(index: int) -> void:
	if model.build(index):
		_update(["背包已升级。容量越大，能容纳的矿箱越多。试装时还会检查总负重。",
			"镀膜机已升级。每箱有效负重下降，体积保持不变。试装看看能多运几箱。",
			"共鸣仪已安装。点击左下方的性状，下一次杂交更容易继承双方各自的较大值。"][index])

func _target(index: int) -> void:
	model.target = index
	_update("下一株优先遗传「%s」。每个亲本各自抽取，其余三组仍然等概率。" % Genome.NAMES[index])

func _keep(slot: int) -> void:
	if model.keep(slot):
		_update("已将 #%03d 的种子留作亲本 %s，仍可采收它的晶果。" % [model.plant.id, "AB"[slot]])

func _restore() -> void:
	model.parents = Genome.founders()
	_update("已恢复折叠南瓜和浮空蒲公英。当前样本和已制造的设备不变。")

func _trial() -> void:
	var n := model.trial()
	var limits := model.limits()
	var tip := "任务完成！可以继续培育，挑战更大的单次运量。"
	if n < rules.goal:
		if limits.x == limits.y:
			tip = "两项都受限，分别升级背包与镀膜机。"
		else:
			tip = "优先提高折叠，扩充背包。" if limits.x < limits.y else "优先提高浮力，减轻矿箱。"
	_update("试装 %d 箱，占 %.1f L，有效负重 %.2f kg。%s" % [n, n * rules.crate_litres, n * model.weight(), tip])

func _update(note: String) -> void:
	desk.note = note
	var can_keep := model.phase == Model.Phase.RIPE and not model.cutting_taken
	$Desk/KeepA.disabled = not can_keep
	$Desk/KeepB.disabled = not can_keep
	$Desk/Action.disabled = model.phase == Model.Phase.GROWING
	$Desk/Action.text = ["生长中", "采收晶果", "弃用晶果", "杂交播种"][model.phase]
	for i in targets.size():
		targets[i].disabled = model.sources.z == 0
		desk.style(targets[i], model.sources.z != 0 and model.target == i)
	for i in machines.size():
		var button: Button = machines[i]
		button.disabled = not model.can_build(i)
		button.text = "升级" if model.sources[i] else "制造"
		if model.phase == Model.Phase.HARVESTED and button.disabled:
			button.text = "无提升"
	desk.style($Desk/Action, model.phase != Model.Phase.HARVESTED)
	desk.queue_redraw()
