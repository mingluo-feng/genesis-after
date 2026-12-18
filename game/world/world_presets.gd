extends RefCounted
## 母图只提供空间。当前世界的方案与工坊独立作品分别保存。
const Library = preload("res://game/world/workshop_library.gd")
const UI = preload("res://game/ui/observer_style.gd")
var panel
var choices = {}
var first_world_map = 0
var dialog = ConfirmationDialog.new()
var name_field = LineEdit.new()
var saving
var trial_report = AcceptDialog.new()


func build(settings):
	panel = settings
	panel.add_child(dialog)
	panel.host.ObserverStyle.dialog(dialog,18)
	panel.host.ObserverStyle.button(dialog.get_cancel_button(),false)
	dialog.add_child(name_field)
	name_field.max_length = 24
	name_field.placeholder_text = "输入新名称，最多 24 字"
	name_field.custom_minimum_size = Vector2(360,44)
	dialog.ok_button_text = "另存"
	dialog.cancel_button_text = "取消"
	dialog.register_text_enter(name_field)
	dialog.confirmed.connect(_save)
	panel.add_child(trial_report)
	panel.host.ObserverStyle.dialog(trial_report,20)
	trial_report.title = "试跑三年"
	trial_report.ok_button_text = "返回配置"


func map_picker(parent,title):
	var box = OptionButton.new()
	parent.add_child(box)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size.y = 48
	box.fit_to_longest_item = false
	box.clip_text = true
	box.add_theme_font_size_override("font_size",19)
	UI.picker(box)
	box.add_theme_icon_override("arrow",UI.Icons.icon("down",11,"#93e8cf"))
	box.add_theme_constant_override("arrow_margin",12)
	box.accessibility_name = title
	# 标题也属于下拉按钮的点击范围，长方案名只截断当前值。
	var label = panel.menu._text(box,title,17,UI.DIM)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	label.offset_left = 16
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for state in ["normal","hover","pressed","focus"]:
		var style = UI.surface(Color("102d37"),12,7,UI.LINE if state=="normal" else panel.menu.MINT)
		style.content_margin_left = 36+label.get_minimum_size().x
		box.add_theme_stylebox_override(state,style)
	var popup = box.get_popup()
	popup.add_theme_font_size_override("font_size",18)
	popup.add_theme_color_override("font_color",UI.TEXT)
	popup.add_theme_color_override("font_hover_color",UI.MINT)
	popup.add_theme_constant_override("h_separation",12)
	popup.add_theme_icon_override("radio_checked",UI.Icons.icon("knob",6,"#93e8cf"))
	popup.add_theme_icon_override("radio_unchecked",UI.Icons.icon("knob",6,"#092632"))
	popup.max_size.y = 420
	box.item_selected.connect(_choose)
	choices.get_or_add("map",[]).append(box)
	return box


func refresh():
	if panel.entry=="play": return
	var bases = Library.list_entries("space")
	for box in choices.map:
		box.clear()
		for key in panel.maps.regional.presets: box.add_item(key)
		for title in bases:
			if not bases[title].has("fixed_map"): continue
			box.add_item("母图 · "+title)
			box.set_item_metadata(box.item_count-1,bases[title])
		first_world_map = box.item_count
		for title in panel.collection.get("map",{}):
			box.add_item(title)
			box.set_item_metadata(box.item_count-1,panel.collection.map[title])
		box.add_item("自定义")
		box.set_item_disabled(box.item_count-1,true)


func sync():
	if not choices or panel.entry=="play": return
	var plan = panel._draft()
	var first = choices.map[0]
	var index = first.item_count-1
	var data = Library.extract("map",plan,{})
	if not plan.has("terrain_edits") and not plan.has("attributes") and not plan.has("generator") and not plan.has("naming"):
		for i in panel.maps.regional.presets.size():
			var p = panel._preset_plan(i)
			if panel._spec(p,p.key)==panel._spec(plan,plan.key): index=i
	# JSON 读回的数字类型可以不同。
	var normalized = null
	for i in first.item_count-1:
		var saved = first.get_item_metadata(i)
		if saved==null: continue
		if normalized==null: normalized = JSON.parse_string(JSON.stringify(data,"",false,true))
		if saved==normalized:
			index=i
			break
	for box in choices.map:
		box.select(index)
		box.allow_reselect = false
		box.tooltip_text = box.get_item_text(index)


func load_group_map(title):
	var picker = choices.map[0]
	for i in range(first_world_map,picker.item_count-1):
		if picker.get_item_text(i)==title: return _choose(i)
	return false


func _choose(index):
	if panel.entry=="play": return false
	var saved = choices.map[0].get_item_metadata(index)
	var plan = panel.frozen_draft()
	if saved!=null:
		if index<first_world_map:
			if saved.keys().any(func(key):return key not in ["fixed_map","key","sea","hills","regions"]):
				panel.hint.text = "母图含非空间数据。"
				return false
			saved = saved.merged({"mask":plan.mask,"strength":plan.strength})
			saved = JSON.parse_string(JSON.stringify(saved))
		var issue = Library.problem("map",saved,panel)
		if not issue and saved.get("relief",{}).has("partition"):
			issue = _partition_problem(saved)
		if issue:
			panel.hint.text = issue
			sync()
			return false
		saved = saved.duplicate(true)
	if plan.get("generator",{}).has("groups"):
		plan.erase("generator")
		plan.regions = panel.defaults.regions
	if saved!=null:
		var issue = panel.WorldTiles.conflict(panel.world_tiles,saved.get("generator",{}))
		if issue:
			panel.hint.text = issue
			sync()
			return false
		if saved.get("generator",{}).has("groups"): plan.erase("map_pending")
	plan.erase("fixed_map")
	plan.erase("view_layers")
	plan.erase("relief")
	plan.erase("naming")
	plan.erase("terrain_edits")
	plan.erase("attributes")
	if index>=first_world_map: plan.erase("generator")
	plan.merge(panel._preset_plan(index) if saved==null else saved,true)
	panel._fill(plan)
	return true


func _partition_problem(saved):
	var candidate = panel._build_data(panel._spec(saved,saved.key))
	if candidate.shape_error: return candidate.shape_error
	if saved.has("generator"):
		var layout = panel.tile_editor.Generator.generate(candidate,saved.generator)
		if layout.has("error"): return layout.error
		return candidate.with_distribution(layout).shape_error
	return ""


func world_problem(saved):
	var issue = world_definition_problem(saved)
	if issue: return issue
	if saved.get("relief",{}).has("partition"): return _partition_problem(saved)
	return ""


# 安装期间先检查定义。收集种族与地块并完成转换后，再对最终版本实际划分一次地图。
func world_definition_problem(saved):
	var map = null
	if saved.get("tile_laws") is Dictionary and saved.tile_laws.get("native_layout",false):
		var spec = {}
		for key in Library.MAP:
			if saved.has(key): spec[key] = saved[key]
		var error = Library.problem("map",spec,panel)
		if error: return error
		map = panel._build_data(panel._spec(saved,saved.key),saved.get("terrain_edits",{}))
		if map.shape_error: return map.shape_error
	var issue = Library.problem("world",saved,panel,map)
	if issue: return issue
	if saved.has("bundled") and not saved.bundled.has_all(saved.roster):
		return "参演名单中有国家未收录在本世界。"
	return ""


func world_plan(plan):
	plan.speed = 1
	plan.pause = 0
	plan.player = ""
	plan.manual = false
	if plan.has("capitals"): plan.capital_map = panel._spec(plan,plan.key)
	if plan.has("origins"): plan.origin_map = panel._spec(plan,plan.key)
	return plan


func ask(kind):
	if panel.entry=="play" or kind not in ["world","map","base"]: return
	saving = kind
	dialog.title = {"base":"保存母图","map":"收录地图到本世界","world":"保存世界"}[kind]
	if kind=="world": dialog.title = "保存世界" if panel.entry=="create" else "另存为新世界"
	dialog.ok_button_text = "保存"
	name_field.clear()
	if kind=="world" and panel.profile.data:
		name_field.text = panel.profile.data.name
		name_field.select_all()
	dialog.popup_centered()
	name_field.grab_focus()


func update_world():
	var plan = panel.frozen_draft()
	var missing = preload("works.gd").check_targets(plan,panel)
	if missing:
		panel.hint.text = missing
		return
	var title = panel.menu.worlds.selected
	var current = Library.list_entries("world")
	if current.get(title)!=panel.menu.worlds.worlds.get(title):
		panel.hint.text = "磁盘世界已变更，请另存副本或重新打开。"
		return
	var name = title if panel.return_library else plan.get("profile",{}).get("name",title)
	var issue = Library.save("world",name,Library.extract("world",plan,panel.participants(plan)),panel.world_id,title)
	if issue:
		panel.hint.text = issue
		return
	panel.menu.worlds.selected = name
	panel._close_settings()


func _save():
	if panel.entry=="play": return
	var title = name_field.text.strip_edges()
	var plan = panel.frozen_draft()
	if saving=="map" and (title=="自定义" or title in panel.maps.regional.presets or title.begins_with("母图 · ")):
		panel.hint.text = "请使用与内置预设不同的名称"
		return
	if saving=="world":
		var missing = preload("works.gd").check_targets(plan,panel)
		if missing:
			panel.hint.text = missing
			return
		plan.get_or_add("profile",{"description":""}).name = title
		var problem = Library.Profile.problem(plan.profile)
		if problem:
			panel.hint.text = problem
			return
	var issue = ""
	match saving:
		"world":
			issue = Library.save("world",title,Library.extract("world",plan,panel.participants(plan)))
		"base":
			if not panel.map_ready:
				panel.hint.text = "请等待母图生成。"
				return
			var space = {"fixed_map":panel.sample.space_copy()}
			for key in ["key","sea","hills","regions"]: space[key] = plan[key]
			issue = Library.save("space",title,space)
		"map":
			issue = Library.store_local(panel.collection,"map",title,Library.extract("map",plan,{}))
		_: return
	if issue:
		panel.hint.text = issue
		return
	panel.key_field.text = plan.key
	refresh()
	if saving=="world":
		panel.profile.load_profile(plan.profile)
		panel.menu.worlds.selected = title
		var ids = {}
		Library.list_entries("world",ids)
		panel.world_id = ids[title]
		if panel.entry in ["create","edit"]:
			panel._close_settings()
			return
	sync()
	panel.hint.text = ("已保存「%s」" if saving in ["world","base"] else "已收录「%s」，请保存世界以保留方案。") % title


func trial():
	if panel.trial_button.disabled: return
	var plan = panel.frozen_draft()
	var sim = panel.prepare_world(plan)
	if not sim:
		panel.hint.text = "无法试跑，请检查名单与规则"
		return
	var lines = ["%s　·　%d 国　·　%d 区" % [plan.key,sim.order.size(),sim.capacity],""]
	for i in 4:
		if i:
			var turn = sim.turn
			sim.step()
			if sim.turn==turn:
				lines.append("演化已停止")
				break
		var count = sim.Regional.Population.census(sim.local_state).world.total
		var food = 0
		for nation in sim.nations.values(): food+=nation.food
		var row = "%s　　 人口 %d　　 粮食 %d" % ["初始" if not i else "第 %d 年" % i,count,food]
		if sim.wonders: row += "　实体 %d" % sim.wonders.living.size()
		lines.append(row)
	lines.append("\n独立试跑已结束。正式开局从世界起始年开始。")
	trial_report.dialog_text = "\n".join(lines)
	trial_report.popup_centered(Vector2i(470,305))
