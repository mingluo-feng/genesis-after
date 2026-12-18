extends RefCounted
const Diagram = preload("distribution_diagram.gd")
const Audit = preload("res://map/generation_audit.gd")
const Plan = preload("res://map/group_plan.gd")
const Library = preload("workshop_library.gd")
const UI = preload("res://game/ui/observer_style.gd")
const VIEWS = ["地表","分组","区域","面积","邻接"]
var view
var ed
var panel
var sheet
var fullscreen
var full_button
var tabs
var buttons = []
var report
var archive
var map_modes
var diagram = Diagram.new()
var comparison
var selected_tab = 0
var current
var ready = false
var failed = false
var modes = []


func build(result,left,right,header):
	view = result
	ed = view.editor
	panel = view.panel
	sheet = right.get_parent()
	tabs = ed.host._box(left,false,false,2)
	left.move_child(tabs,view.tools.get_parent().get_index())
	for title in ["检查","地块编辑","记录","视图与标注"]:
		var b = ed._button(tabs,title,_tab.bind(buttons.size()),0,16)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.append(b)
	report = ed._scroll(left)
	archive = ed._scroll(left)
	full_button = ed._button(header,"全屏",toggle_full,64,16)
	diagram.size_flags_vertical = Control.SIZE_EXPAND_FILL
	diagram.clip_contents = true
	right.add_child(diagram)
	diagram.picked.connect(_select)
	comparison = ed.host._box(right,false,true,10)
	map_modes = ed.host._box(right,false,false,1)
	for title in VIEWS:
		var b = ed._button(map_modes,title,_mode.bind(modes.size()),0,16)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		modes.append(b)
	right.move_child(view.caption,-1)


func toggle_full():
	if fullscreen:
		sheet.reparent(ed.body,false)
		fullscreen.queue_free()
		fullscreen = null
		full_button.text = "全屏"
	else:
		fullscreen = ColorRect.new()
		fullscreen.color = Color("081821")
		ed.add_child(fullscreen)
		fullscreen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sheet.reparent(fullscreen,false)
		sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		full_button.text = "退出全屏"
		panel.tile_editor.dropdown.move_to_front()


func _select(id):
	if not ready: return
	var name = panel.sample.regions[id].name
	_mode(0)
	panel._capital_chosen(name)
	panel.preview.center(name)
	view._hover(name)


func _tab(i):
	if ready and i in [1,3] and not view.canvas.visible: _mode(0)
	selected_tab = i
	for j in buttons.size(): UI.button(buttons[j],i==j,true)
	view.tools.get_parent().visible = i==1 and ready
	view.appearance.get_parent().visible = i==3 and ready
	report.get_parent().visible = i==0 and current!=null
	archive.get_parent().visible = i==2
	if i==2: _archive()


func _mode(i):
	comparison.hide()
	if not current: return
	if not ready and i==0: i=1
	for j in modes.size(): UI.button(modes[j],i==j,true)
	view.canvas.visible = i==0
	view.bar.visible = i==0
	view.title.text = "地图预览" if ready else "试排未通过 · 不可应用"
	diagram.visible = i!=0
	diagram.focused = []
	diagram.targets = []
	if i==0:
		view._hover("")
		return
	diagram.mode = VIEWS[i]
	diagram.install(current.plan,current.space,current.slots)
	view.caption.text = ["","按生成分组着色","按空间区域着色","面积从小到大，颜色由蓝到黄","白点表示地块中心，连线表示共边"][i]


func _highlight(entry):
	_mode(1)
	diagram.focused = entry.misses if entry.misses else entry.sources
	diagram.targets = entry.get("targets",[])
	diagram.refresh()
	view.caption.text = entry.name+"  ·  "+(entry.reason if entry.reason else "全部达标")+"    橙色为"+("未达标地块" if entry.misses else "作用对象")+("，绿色为目标" if diagram.targets else "")


func _line(label,value,tint=UI.TEXT):
	var row = ed.host._box(report)
	ed._label(row,label,16,UI.DIM)
	row.add_spacer(false)
	ed._label(row,value,16,tint)


func _checks():
	ed._clear(report)
	var audit = current.audit
	var c = audit.checks
	var draft = current.plan
	_line("地块数量","%d / %d" % [audit.count,draft.total])
	_line("实际面积","%s / %s %s" % [String.num(audit.area,3),String.num(draft.area,3),draft.unit])
	_line("空间区域","%d / %d" % [audit.zones,draft.get("layout",{}).get("zones",[0]).size()])
	_line("强制规律","%d / %d" % [c.passed,c.hard],UI.MINT if c.passed==c.hard else Color("ffbf78"))
	_line("偏好加权均分","%.1f / 100" % c.score if c.score>=0 else "未设置")
	var shape = ed._button(report,"形状参考分     %.1f     ·     低于 60 分 %d 块" % [audit.shape,audit.misses.size()],
		_highlight.bind({"name":"形状参考","reason":"包围框长宽比与紧凑度","misses":audit.misses,"sources":[]}),0,15)
	shape.disabled = audit.misses.is_empty()
	shape.tooltip_text = "包围框长宽比相似度占 65%，实测紧凑度与期望值的接近程度占 35%。仅供参考。"
	UI.rule(report)
	if not c.rows:
		ed._hint(report,("沿用现有分区。添加规律并生成后会重新划界。" if Plan.Drawing.active(draft,current.key) else "采用初始排列。可在第三步添加分布规律。"))
	for row in c.rows:
		var b = ed._button(report,"%s  %s     %.1f" % ["强制" if row.hard else "偏好",row.name,row.score],_highlight.bind(row),0,16)
		b.clip_text = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_color_override("font_color",UI.MINT if not row.reason else Color("ffbf78"))
		b.tooltip_text = "在地图上定位 · "+(row.reason if row.reason else "全部达标")
		if row.reason: ed._hint(report,row.reason)
	ed._button(report,"调整分布规律",ed._page.bind(2),0,16)


func _measure(space):
	if current and is_same(current.space,space): return
	var plan = ed.draft.duplicate(true)
	var slots = Plan.instances(plan,panel.world_tiles,ed.seed_text).slots
	var audit = Audit.inspect(plan,space,slots)
	current = {"plan":plan,"key":ed.seed_text,"audit":audit,"space":space,"slots":slots}
	_checks()
	if not ready: return
	var snap = Library.extract("map",panel.frozen_draft(),{}).duplicate(true)
	for other in ed.records:
		if other.key==ed.seed_text and other.plan==ed.draft and other.space.ids==space.ids:
			current = other
			return
	var image = Diagram.image(space,slots,"分组")
	image.resize(160,100,Image.INTERPOLATE_BILINEAR)
	ed.sequence+=1
	current.thumb = ImageTexture.create_from_image(image)
	current.number = ed.sequence
	current.snapshot = snap
	ed.records.push_front(current)
	if ed.records.size()>8: ed.records.pop_back()


func refresh(is_ready,is_failed):
	ready = is_ready
	failed = is_failed
	var space = panel.sample.partition_space if ready else {}
	if failed and panel.base_sample and panel.base_sample.partition_space.has("checks"):
		space = panel.base_sample.partition_space
	if space: _measure(space)
	else: current = null
	tabs.visible = current!=null or not ed.records.is_empty()
	buttons[0].disabled = not current
	buttons[1].disabled = not ready
	buttons[3].disabled = not ready
	buttons[2].disabled = ed.records.is_empty()
	full_button.visible = current!=null
	map_modes.visible = current!=null
	modes[0].disabled = not ready
	diagram.hide()
	comparison.hide()
	if current:
		view.overview.get_parent().hide()
		if failed: view.note.text = "生成未通过。请调整规律或种子后重新生成。"
		view.review.hide()
		view.caption.show()
		_mode(0)
		if failed:
			for row in current.audit.checks.rows:
				if row.reason and row.hard:
					_highlight(row)
					break
		_tab(selected_tab if ready else 0)
	else:
		_tab(2 if ed.records else 0)
		if ed.records: view.overview.get_parent().hide()


func _summary(rec):
	var score = rec.audit.checks.score
	return "%d 块 · %d 区 · %s" % [rec.audit.count,rec.audit.zones,"偏好 %.1f" % score if score>=0 else "无偏好"]


func _archive():
	ed._clear(archive)
	ed._hint(archive,"本次最多保留 8 张。收藏后可从世界内容库打开。")
	for rec in ed.records:
		UI.rule(archive)
		var row = ed.host._box(archive)
		var pic = TextureRect.new()
		pic.texture = rec.thumb
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.custom_minimum_size = Vector2(94,60)
		row.add_child(pic)
		var box = ed.host._box(row,true,true,2)
		var label = ed._label(box,"第 %d 次 · %s" % [rec.number,rec.key],16,UI.MINT if is_same(rec,current) else UI.TEXT)
		label.clip_text = true
		label.tooltip_text = rec.key
		ed._label(box,_summary(rec),15,UI.DIM).clip_text = true
		row = ed.host._box(archive)
		ed._button(row,"对比" if current and not is_same(rec,current) else "回看",_compare.bind(rec),74,15).disabled = panel.generating.is_started()
		ed._button(row,"恢复",_restore.bind(rec),74,15).disabled = panel.generating.is_started()
		ed._button(row,"已收藏" if rec.has("favorite") else "收藏",_favorite.bind(rec),80,15).disabled = rec.has("favorite")


func _compare(rec):
	var pair = current!=null and not is_same(current,rec)
	view.review.hide()
	view.canvas.hide()
	view.bar.hide()
	diagram.hide()
	comparison.show()
	ed._clear(comparison)
	view.title.text = "分组对比" if pair else "生成记录"
	for item in [current,rec] if pair else [rec]:
		var col = ed.host._box(comparison,true,true)
		ed._label(col,"当前结果" if is_same(item,current) else "第 %d 次" % item.number,18,UI.MINT)
		var diagram_view = Diagram.new()
		diagram_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(diagram_view)
		diagram_view.install(item.plan,item.space,item.slots)
		ed._label(col,item.key,16).clip_text = true
		ed._label(col,_summary(item),16,UI.DIM)
		if not current: ed._button(col,"返回生成清单",ed._update,0,16)
	view.caption.text = "对比不会改变当前地图。点击下方视图可退出对比。"


func _restore(rec):
	if panel.generating.is_started(): return
	var issue = panel.WorldTiles.conflict(panel.world_tiles,rec.snapshot.generator)
	if issue:
		ed.message.text = issue
		return
	var plan = panel.frozen_draft()
	for key in Library.MAP: plan.erase(key)
	plan.erase("map_pending")
	plan.merge(rec.snapshot.duplicate(true),true)
	ed.draft = rec.plan.duplicate(true)
	ed.seed_text = rec.key
	ed.selected = ed.draft.rows[0]
	ed.collapsed.clear()
	panel._fill(plan)
	ed._page(3)


func _favorite(rec):
	var title = ("地图 %d · %s" % [rec.number,rec.key]).left(24)
	var issue = Library.store_local(panel.collection,"map",title,rec.snapshot)
	if issue:
		ed.message.text = issue
		return
	rec.favorite = title
	panel.presets.refresh()
	panel.presets.sync()
	ed.message.text = "已收藏「%s」，保存世界后保留。" % title
	_archive()
