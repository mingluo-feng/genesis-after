extends Window
## 勾选代表显式覆盖，值与基底相等也保留。取消勾选恢复继承。
const Habitat = preload("res://simulation/tiles/habitat/habitat.gd")
const UI = preload("res://game/ui/observer_style.gd")
enum Page { ENVIRONMENT, NEEDS, RESPONSES, ATTRIBUTES }
signal applied(fields)
signal edited
var tolerances = preload("res://game/editors/species/species_tolerances.gd").new()
var rows = tolerances.rows
var tabs = [Button.new(),Button.new(),Button.new(),Button.new()]
var box
var catalog
var world_draft = {}
var needs = preload("res://game/editors/species/species_rule_page.gd").new()
var reactions = preload("res://game/editors/species/species_rule_page.gd").new()
var attributes = preload("res://game/editors/species/species_attributes.gd").new()
var pages = [tolerances,needs,reactions,attributes]
var warning = Label.new()


func _init():
	visible = false
	title = "种族环境适应"
	transient = true
	exclusive = true
	close_requested.connect(hide)


func _unhandled_input(event):
	if event.is_action_pressed("ui_cancel"):
		set_input_as_handled()
		hide()


func _ready():
	for key in ["embedded_border","embedded_unfocused_border"]:
		var border = get_theme_stylebox(key,"Window").duplicate()
		if border is StyleBoxFlat:
			border.border_color = Color("204453")
			border.bg_color = Color("204453")
			add_theme_stylebox_override(key,border)
	var bg = ColorRect.new()
	bg.color = Color("0a222e")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box = VBoxContainer.new()
	bg.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 30
	box.offset_right = -30
	box.offset_top = 16
	box.offset_bottom = -18
	box.add_theme_constant_override("separation",14)
	var bar = HBoxContainer.new()
	box.add_child(bar)
	var group = ButtonGroup.new()
	for i in tabs.size():
		var tab = tabs[i]
		tab.text = ["生理与环境耐受","生存需求","响应规律","自定义属性"][i]
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size",20)
		tab.toggle_mode = true
		tab.button_group = group
		tab.toggled.connect(_show_page.bind(i))
		bar.add_child(tab)
		var page = pages[i]
		page.size_flags_vertical = Control.SIZE_EXPAND_FILL
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(page)
	tolerances.build()
	tolerances.edited.connect(edited.emit)
	needs.build(false)
	reactions.build(true)
	attributes.build(reactions)
	attributes.edited.connect(func():
		reactions.update_targets(attributes.draft())
		edited.emit())
	reactions.edit_attributes.connect(func():
		if visible: tabs[Page.ATTRIBUTES].button_pressed = true)
	needs.edited.connect(edited.emit)
	reactions.edited.connect(edited.emit)
	edited.connect(func(): warning.text = "")
	warning.modulate = Color("ffb19b")
	box.add_child(warning)
	UI.rule(box)
	var foot = HBoxContainer.new()
	box.add_child(foot)
	foot.add_theme_constant_override("separation",18)
	var reset = UI.action(foot,"全部继承",func(): _load({}))
	reset.tooltip_text = "清空自定义属性、生存需求和响应规律，并恢复环境基底。应用后才会写入草稿。"
	foot.add_spacer(false)
	UI.action(foot,"取消",hide)
	UI.button(UI.action(foot,"应用到草稿",_save),true)


func _show_page(active,index):
	if not active: return
	for i in pages.size():
		pages[i].visible = i==index
		UI.button(tabs[i],i==index,true)


# 同一套控件在工坊嵌入正文，在国家编辑器放入独立草稿窗口。
func mount(inline,body_page,environment,workspace,values):
	for i in pages.size():
		var parent = box
		if inline: parent = [environment,workspace,workspace,body_page][i]
		if pages[i].get_parent()!=parent:
			pages[i].reparent(parent)
			if not inline: box.move_child(pages[i],i+1)
	if inline:
		_load(values)
		tolerances.show()
	else:
		_show_page(true,0)


func edit(values):
	_load(values)
	_show_page(true,0)
	popup_centered_clamped(Vector2i(1210,740),.94)


func _load(values):
	catalog = preload("res://game/editors/species/species_catalog.gd").new(world_draft)
	attributes.load_fields(values.get("attributes",{}))
	needs.load_fields(catalog,values)
	reactions.load_fields(catalog,values)
	warning.text = ""
	tabs[0].button_pressed = true
	tolerances.load_fields(catalog,values,world_draft.get("habitat",{}).get("profiles",{}).get("*",{}))


func refresh_catalog():
	catalog = preload("res://game/editors/species/species_catalog.gd").new(world_draft)
	for page in [needs,reactions,tolerances]: page.refresh_catalog(catalog)


func draft():
	var out = tolerances.draft()
	needs.write_to(out)
	reactions.write_to(out)
	var custom = attributes.draft()
	if custom: out["attributes"] = custom
	return out


func problem():
	var invalid = Habitat.Responses.attribute_problem(attributes.draft())
	if invalid: return {"page":Page.ATTRIBUTES,"text":invalid}
	var error = tolerances.problem()
	if error: return error.merged({"page":Page.ENVIRONMENT})
	for page in [needs,reactions]:
		var issue = page.problem()
		if issue: return {"page":pages.find(page),"text":issue}
	return {}


func _save():
	var issue = problem()
	if issue:
		tabs[issue.page].button_pressed = true
		warning.text = issue.text
		if issue.has("control"): issue.control.grab_focus()
		return
	applied.emit(draft())
	hide()
