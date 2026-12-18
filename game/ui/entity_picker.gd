extends VBoxContainer
## 地图和视图编辑器共用同一组筛选，选项用稳定编号绑定。
const UI = preload("observer_style.gd")
const TITLES = {"distribution":"当前分布","activity":"本年活动","deposits":"遗留物"}
signal changed(subject)
signal leave
var types = OptionButton.new()
var buttons = {}
var summary
var legend
var options = {}
var current = ""
var mode = ""


func build(host):
	add_theme_constant_override("separation",6)
	var head = host._box(self)
	head.add_child(types)
	types.size_flags_horizontal = SIZE_EXPAND_FILL
	types.fit_to_longest_item = false
	types.clip_text = true
	types.get_popup().max_size.y = 370
	UI.picker(types)
	types.item_selected.connect(_select)
	UI.action(head,"退出",leave.emit,54,15).tooltip_text = "退出实体观察"
	var bar = host._box(self,false,false,3)
	for key in TITLES:
		var b = UI.action(bar,TITLES[key],_switch.bind(key),0,16)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 32
		buttons[key] = b
	summary = host._label(self,"",15)
	legend = host._label(self,"",14,"text_dim")
	for label in [summary,legend]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func sync(layer):
	if options!=layer.choices or current!=layer.target or types.item_count==0:
		options = layer.choices.duplicate()
		current = layer.target
		types.clear()
		for id in options:
			types.add_item(options[id])
			types.set_item_metadata(types.item_count-1,id)
		types.disabled = not options
		if not options.has(current):
			types.add_item("请选择实体" if options else "没有可选实体")
			types.set_item_disabled(types.item_count-1,true)
			types.select(types.item_count-1)
		else: types.select(options.keys().find(current))
		types.tooltip_text = types.text
	if mode!=layer.mode:
		mode = layer.mode
		for key in buttons: UI.button(buttons[key],key==mode,true)
	for key in buttons: buttons[key].disabled = not options.has(current)
	var wonder = current.begins_with("wonder/")
	buttons.deposits.visible = not wonder
	summary.text = layer.summary
	legend.visible = not layer.marks.is_empty()
	if mode=="activity":
		legend.text = "箭头  迁移方向     青环  诞生     红叉  消亡" if wonder else "箭头  经过方向     青环  诞生     红叉  消散"
		if not layer.edges and not wonder: legend.text = "金点  作用位置     青环  诞生     红叉  消散"
		if layer.dense:
			legend.text = "青点仍在场，金点仅有记录。点选看进出。" if not layer.pinned else "只看此处的进出方向。再点一次恢复全图。"
	elif wonder: legend.text = "图案表示当前位置，角标为同地数量"
	elif mode=="deposits": legend.text = "金色菱形越大，遗留物越多"
	else: legend.text = "青点  活动强度     金色菱形  遗留物"


func _select(i):
	var id = types.get_item_metadata(i)
	if not id: return
	var next = "distribution" if mode=="deposits" and id.begins_with("wonder/") else mode
	changed.emit({"target":id,"mode":next})


func _switch(key):
	if options.has(current): changed.emit({"target":current,"mode":key})
