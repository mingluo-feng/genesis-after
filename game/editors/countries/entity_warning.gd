extends ConfirmationDialog
## 只拦截主动添加。确认前不写入特性或影响所选种族。
var pending = Callable()


func _ready():
	preload("res://game/ui/observer_style.gd").dialog(self,22)
	get_ok_button().custom_minimum_size = Vector2(115,40)
	get_cancel_button().custom_minimum_size = Vector2(115,40)


func _init():
	title = "添加实体特性"
	ok_button_text = "确认添加"
	cancel_button_text = "取消"
	exclusive = true
	confirmed.connect(_accept)
	canceled.connect(func(): pending = Callable())


func ask(skill,callback):
	if visible: return
	var title_text = "「"+skill.name+"」" if skill else "自定义实体特性"
	var impact = "实体会按设定在地区中活动，可能影响当地居民和建筑。"
	if skill and skill.entity.destroy:
		impact = "活动会摧毁沿途的"+"和".join(skill.entity.destroy.map(func(k): return "聚落" if k == "settlement" else "设施"))+"，包括己方建筑。"
	elif skill:
		impact = "实体会在地区中活动，按设定留下遗留物。"
	dialog_text = "确定要添加%s吗？\n\n%s\n所有实体共用一个图层。关闭图层后，实体仍会继续演化。" % [title_text,impact]
	pending = callback
	popup_centered()
	get_cancel_button().grab_focus()


func _accept():
	var action = pending
	pending = Callable()
	if action.is_valid(): action.call()
