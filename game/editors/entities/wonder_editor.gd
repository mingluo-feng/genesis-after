extends "res://game/editors/editor_base.gd"
## 工坊和开局共用一份独立草稿。作品仅打包基底，部署随世界保存。
const Library = preload("res://game/world/workshop_library.gd")
const Bridge = preload("res://simulation/entities/wonder_bridge.gd")
const W = Bridge.Wonders
const Layer = preload("res://map/wonder_layer.gd")
const Log = preload("res://game/ui/wonder_history.gd")
const LIMIT = 2*1024*1024
var draft
var key = ""
var instance = ""
var section = "基底"
var field = ""
var done
var collection = {}
var sources = OptionButton.new()
var defs = ItemList.new()
var seeds = ItemList.new()
var tabs = []
var form
var status
var chart = preload("res://map/chart.gd").new()
var trial
var timeline = []
var year_picker = OptionButton.new()
var environment = {"地块读数":0,"降雨":0,"人口":0}
var log_box = RichTextLabel.new()
var date
var apply_button
var file = FileDialog.new()
var pad
var stroke = []
var original
var discard = ConfirmationDialog.new()


var combinations = preload("res://game/editors/evolution/template_traits.gd").new()


func _ready():
	combinations.mount(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg = PanelContainer.new()
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel",UI.surface(Color("041a24"),26,0,Color.TRANSPARENT))
	var page = _box(bg,false,16)
	var head = _box(page,true,12)
	_action(head,"返回",leave,"back")
	add_child(discard)
	discard.dialog_text = "放弃本次编辑？已收录到世界草稿的方案会保留。"
	discard.ok_button_text = "放弃编辑"
	discard.cancel_button_text = "继续编辑"
	discard.confirmed.connect(hide)
	_label(head,"实体编辑器",29,UI.WHITE)
	_action(head,"特性组合",_combinations)
	_action(head,"从文件添加",_dialog.bind(false))
	_action(head,"导出实体",_dialog.bind(true))
	_action(head,"收录到本世界",_save)
	apply_button = _action(head,"应用到世界",_apply,"forward")
	var body = _box(page,true,16)
	body.size_flags_vertical = FILL
	var left = _column(body,.79)
	_label(left,"添加基底",20,UI.MINT)
	_field(left,sources)
	var tools = _box(left,true)
	_action(tools,"添加副本",_load_source)
	_action(tools,"空白新建",_insert.bind("wonder",W.body()))
	UI.rule(left)
	_label(left,"当前基底",19,UI.WHITE)
	_list(left,defs)
	defs.item_selected.connect(func(i): _pick(defs.get_item_metadata(i)))
	var buttons = _box(left,true)
	_action(buttons,"复制",_copy)
	_action(buttons,"删除",_delete)
	_label(left,"开局实例",19,UI.WHITE)
	_list(left,seeds)
	seeds.item_selected.connect(func(i): _pick_seed(seeds.get_item_metadata(i)))
	var buttons2 = _box(left,true)
	_action(buttons2,"移除实例",_remove_seed)
	_action(buttons2,"清空布置",_clear_seeds)
	var middle = _column(body,1.08)
	var row = _box(middle,true,5)
	for group in ["基底","属性","特性","规律","实例"]:
		tabs.append(_action(row,group,_show_form.bind(group)))
	form = _box(middle,false,8)
	var right = _column(body,1.43)
	var bar = _box(right,true)
	date = _label(bar,"独立试验",20,UI.WHITE)
	_action(bar,"复位",_reset)
	_action(bar,"一年",_advance.bind(1))
	_action(bar,"十年",_advance.bind(10))
	chart.setup_preview = true
	right.add_child(chart)
	chart.custom_minimum_size.y = 300
	chart.picked.connect(_place)
	_label(right,"点地图放置当前基底，滚轮缩放，拖动平移。",16,UI.MINT)
	var controls = _box(right,true)
	_field(controls,year_picker)
	year_picker.item_selected.connect(func(i): _present(timeline[i]))
	var adjust = _action(controls,"试验环境",func(): _show_form("环境"))
	adjust.tooltip_text = "设置各区共用的降雨、地块读数和人口。仅本次试验有效。"
	log_box.custom_minimum_size.y = 180
	log_box.size_flags_vertical = FILL
	UI.reading(log_box,16)
	right.add_child(log_box)
	status = _label(page,"",17,UI.MINT)
	add_child(file)
	file.access = FileDialog.ACCESS_FILESYSTEM
	file.filters = PackedStringArray(["*.wonder ; 实体作品"])
	file.file_selected.connect(_transfer)


func open(data,map,callback):
	done = callback
	for attr in environment: environment[attr] = 0
	draft = data.duplicate(true) if data else W.blank()
	chart.install(map)
	chart.reset()
	show()
	_sources()
	_pick(draft.definitions.keys().front() if draft.definitions else "")
	original = draft.duplicate(true)
	_note("实体可以独立演化。基底、外观与实例位置都随世界保存。")


func leave():
	if draft==original: hide()
	else: discard.popup_centered()


func _sources():
	sources.clear()
	var examples = W.examples()
	for id in examples:
		sources.add_item("示例 · "+examples[id].name)
		sources.set_item_metadata(sources.item_count-1,[id,examples[id]])
	var works = collection.get("wonder",{})
	for title in works:
		var data = works[title]
		if W.problem(data) or data.definitions.size()!=1: continue
		var id = data.definitions.keys()[0]
		sources.add_item("本世界 · "+title)
		sources.set_item_metadata(sources.item_count-1,[id,data.definitions[id]])


func _note(message,bad=false):
	status.text = message
	status.tooltip_text = message
	status.add_theme_color_override("font_color",Color("ffa688") if bad else UI.MINT)


func _load_source():
	var data = sources.get_selected_metadata()
	_insert(data[0],data[1])


func _insert(id,d):
	if draft.definitions.size()>=32:
		_note("基底已满。",true)
		return
	var new_key = id
	var i = 1
	while draft.definitions.has(new_key):
		i += 1
		new_key = id.left(20)+"_"+str(i)
	draft.definitions[new_key] = d.duplicate(true)
	_pick(new_key)
	_note("已添加 "+new_key+"。点地图放置实例。")


func _pick(id):
	key = id
	instance = ""
	_refresh_lists()
	_show_form("基底")
	_reset()


func _pick_seed(id):
	instance = id
	key = draft.seeds[id].entity
	_refresh_lists()
	_show_form("实例")
	_reset()


func _refresh_lists():
	defs.clear()
	for id in draft.definitions:
		var i = defs.add_item(draft.definitions[id].name+" · "+id)
		defs.set_item_metadata(i,id)
		if key==id: defs.select(i)
	seeds.clear()
	for id in draft.seeds:
		var s = draft.seeds[id]
		var i = seeds.add_item("%s　%s · %s" % [id,draft.definitions[s.entity].name,chart.world.place_name(s.region)])
		seeds.set_item_metadata(i,id)
		if instance==id: seeds.select(i)


func _copy():
	if key: _insert(key,draft.definitions[key])


func _delete():
	if not key: return
	if draft.seeds.values().any(func(s):return s.entity==key):
		_note("请先移除使用该基底的实例。",true)
		return
	draft.definitions.erase(key)
	_pick(draft.definitions.keys().front() if draft.definitions else "")


func _place(index):
	if not key or not index: return
	if draft.seeds.size()>=W.LIMIT:
		_note("实例已满。",true)
		return
	instance = W.place(draft,key,chart.world.regions[index].name)
	_refresh_lists()
	if section=="实例": _show_form("实例")
	_reset()
	_note("已放置 "+instance+"，在「实例」页调整起点和初值。")


func _remove_seed():
	if not instance: return
	draft.seeds.erase(instance)
	_pick(key)


func _clear_seeds():
	draft.seeds.clear()
	_pick(key)


func _help(words):
	var label = _label(form,words)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.clip_text = false


func _text(title,value,fn):
	_label(form,title)
	var line = LineEdit.new()
	line.text = str(value)
	_field(form,line)
	line.text_changed.connect(func(v):
		fn.call(v)
		_invalidate())
	return line


func _number(title,row,k,fallback,lo,hi):
	_label(form,title)
	var spin = SpinBox.new()
	spin.min_value = lo
	spin.max_value = hi
	spin.value = row.get(k,fallback)
	_field(form,spin)
	spin.value_changed.connect(func(v):
		row[k] = int(v)
		_invalidate())


func _choice(title,options,value,fn,empty="无特性限制"):
	if title: _label(form,title)
	var select = OptionButton.new()
	_field(form,select)
	for k in options: select.add_item(k if k else empty)
	select.select(options.find(value))
	select.item_selected.connect(func(i):
		fn.call(select.get_item_text(i) if options[i] else "")
		_invalidate())


func _toggle(title,value,fn):
	var check = CheckBox.new()
	form.add_child(check)
	check.text = title
	UI.check(check)
	check.button_pressed = value
	check.toggled.connect(func(on):
		fn.call(on)
		_invalidate())


func _show_form(group,pick=""):
	stroke = []
	section = group
	field = pick
	for tab in tabs: UI.button(tab,tab.text==group,true)
	for child in form.get_children():
		form.remove_child(child)
		child.queue_free()
	if not key:
		_help("从左侧添加一个基底，或从空白开始。")
		return
	if group=="环境":
		_label(form,"试验环境",20,UI.MINT)
		_help("各区统一使用以下读数。仅用于独立试验，正式世界读取实际地区数据。")
		for attr in environment: _number("各区"+attr,environment,attr,0,0,1000000000)
		_action(form,"返回基底",_show_form.bind("基底"))
		return
	var d = draft.definitions[key]
	if group=="基底":
		_text("实体名称",d.name,func(v): d.name = v; _refresh_lists()).max_length = 24
		_choice("地图分组",["主层","副层"],d.get("分组","主层"),func(v): d["分组"]=v)
		_choice("地图图案",W.SHAPES,d.shape,func(v): d.shape = v; pad.queue_redraw())
		var picker = ColorPickerButton.new()
		picker.color = Color(d.color)
		picker.edit_alpha = false
		_field(form,picker)
		picker.color_changed.connect(func(c): d.color = c.to_html(false); pad.queue_redraw(); _invalidate())
		_text("地块属性名 · 公式用 A.地块读数 或 B.地块读数",d.get("取值",""),func(v):
			if v.strip_edges(): d["取值"] = v.strip_edges()
			else: d.erase("取值")).max_length = 24
		_choice("灾害影响邻区 · 该属性为正时生效",[""]+d["属性"].keys(),d.get("扩散",""),func(v):
			if v: d["扩散"] = v
			else: d.erase("扩散"),"仅本区")
		_number("图案半径",d,"size",21,10,48)
		pad = Control.new()
		pad.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		form.add_child(pad)
		pad.custom_minimum_size.y = 210
		pad.mouse_default_cursor_shape = CURSOR_CROSS
		pad.draw.connect(_paint.bind(d))
		pad.gui_input.connect(_draw_input.bind(d))
		_action(form,"撤销一笔",func():
			if d.strokes: d.strokes.pop_back()
			pad.queue_redraw()
			_invalidate())
		_help("选「手绘」后在圆内按住左键绘制。编号 "+key+" 随基底保留，改名不会改变引用。")
		return
	if group=="实例":
		if not instance:
			_help("在地图上放置一个实体，或在左侧选择开局实例。")
			return
		var s = draft.seeds[instance]
		_label(form,instance+" · "+d.name,20,UI.MINT)
		_choice("开局地区",chart.world.land.keys(),s.region,func(v): s.region=v; _refresh_lists())
		for k in d["属性"]:
			var attr = d["属性"][k]
			_number("初值 · "+k,s.values,k,attr["初值"],0,attr["上限"])
		_action(form,"恢复基底初值",func(): s.values.clear(); _show_form("实例"); _invalidate())
		return
	var rows = d[group]
	var tools = _box(form,true)
	_action(tools,"新增",_new_field.bind(false))
	_action(tools,"复制",_new_field.bind(true))
	_action(tools,"删除",_remove_field)
	if not rows:
		_help("暂无"+group+"，点新增开始。")
		return
	if field not in rows: field = rows.keys()[0]
	_choice("",rows.keys(),field,func(v): _show_form(group,v))
	var title = _text(group+"名称",field,func(_v): pass)
	title.max_length = 24
	title.focus_exited.connect(_rename.bind(title,group,d))
	var row = rows[field]
	if group=="属性":
		_number("初值",row,"初值",0,0,1000000000)
		_number("上限",row,"上限",100,1,1000000000)
		_help("来源 · "+d.get("归属",{}).get(field,"自身")+"。各实例独立保存本项数值。负数公式扣减，正数公式增加，下限为零。")
	elif group=="特性":
		_toggle("启用关联规律",row,func(on): rows[field]=on)
		for name in d["规律"]:
			if d["规律"][name].get("特性")==field: _action(form,name,_show_form.bind("规律",name))
	else:
		_toggle("启用规律",row.get("启用",true),func(on): row["启用"]=on)
		_choice("所属特性",[""]+d["特性"].keys(),row.get("特性",""),func(v): row["特性"]=v)
		var selected = row["目标"]
		_choice("目标",d["属性"].keys()+W.PORTS,selected,func(v):
			row["目标"]=v
			row.erase("要素")
			row.erase("存量")
			_show_form(group,field))
		if selected==W.DEPOSIT:
			for k in ["要素","存量"]:
				_text("地块特性编号" if k=="要素" else "存量属性",row.get(k,""),_bind_output.bind(row,k)).max_length = 24
		_number("阶段 · 同阶段统一读取期初值",row,"阶段",1,1,6)
		_number("周期（年）",row,"周期",1,1,9999)
		_text("条件 · 大于零时触发",row.get("条件","1"),func(v): row["条件"]=v)
		_text("公式",row["公式"],func(v): row["公式"]=v)
		_help("A.年龄、T.年、A.自定义属性。A 为所在区，邻区评分可读 B.回头 和邻区 B。地区字段有"+"、".join(W.ENV)+"。\n最高正分决定迁移，消亡取正值，其余取整。支持四则、min、max、abs、floor、round。")


func _bind_output(value,row,k):
	row[k] = value.strip_edges()


func _rename(line,group,d):
	var name = line.text.strip_edges()
	if field==name or field not in d[group]: return
	if not W.Base.valid_name(name) or name in d[group] or (group=="属性" and name in W.PORTS+W.ENV+["年龄","near","回头"]):
		line.text = field
		_note("名称重复或无效。",true)
		return
	d[group][name] = d[group][field]
	d[group].erase(field)
	W.Traits.rename(d,group,field,name)
	for rule in d["规律"].values():
		if group=="特性" and rule.get("特性")==field: rule["特性"] = name
		if group=="属性":
			if rule["目标"]==field: rule["目标"] = name
			for k in ["公式","条件"]:
				if rule.has(k): rule[k] = W.Formula.rename(rule[k],field,name)
	if group=="属性":
		if d.get("扩散")==field: d["扩散"] = name
		for s in draft.seeds.values():
			if s.entity==key and field in s.values:
				s.values[name] = s.values[field]
				s.values.erase(field)
	field = name
	for c in form.get_children():
		if c is OptionButton:
			c.set_item_text(c.selected,name)
			break


func _new_field(copy):
	var d = draft.definitions[key]
	var rows = d[section]
	if copy and not field: return
	if rows.size()>=48: return
	var name = field.left(16)+"副本" if copy else "新"+section
	var base = name
	var i = 1
	while name in rows:
		i += 1
		name = base+str(i)
	if copy: rows[name] = rows[field] if section=="特性" else rows[field].duplicate(true)
	elif section=="属性": rows[name] = {"初值":0,"上限":100}
	elif section=="特性": rows[name] = true
	else: rows[name] = {"目标":(d["属性"].keys()+W.PORTS).front(),"公式":"1"}
	_show_form(section,name)
	_invalidate()


func _remove_field():
	if not field: return
	var d = draft.definitions[key]
	for rule in d["规律"].values():
		if section=="特性" and rule.get("特性")==field or section=="属性" and (rule["目标"]==field or W.Formula.rename(rule["公式"]+" "+rule.get("条件",""),field,"")!=rule["公式"]+" "+rule.get("条件","")):
			_note("请先解除规律引用。",true)
			return
	if section=="属性":
		if d.get("扩散")==field: d.erase("扩散")
		for s in draft.seeds.values():
			if s.entity==key: s.values.erase(field)
	W.Traits.rename(d,section,field)
	d[section].erase(field)
	_show_form(section)
	_invalidate()


func _paint(d):
	Layer.paint(pad,d,pad.size*.5,80)
	if stroke.size()>1:
		var points = PackedVector2Array()
		for p in stroke: points.append(pad.size*.5+Vector2(p[0],p[1])*.72)
		pad.draw_polyline(points,Color(d.color),7,true)


func _draw_input(event,d):
	if d.shape!="手绘": return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed: stroke = []
		else:
			if stroke.size()>1 and d.strokes.size()<64: d.strokes.append(stroke)
			stroke = []
			pad.queue_redraw()
			_invalidate()
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT and stroke.size()<256:
		var v = ((event.position-pad.size*.5)/.72).limit_length(100)
		stroke.append([roundi(v.x),roundi(v.y)])
		pad.queue_redraw()


func _invalidate():
	trial = null
	timeline.clear()
	year_picker.clear()
	date.text = "独立试验"
	log_box.text = "编辑后从开局重新试算。点「试验环境」调整各区读数。沉积、损毁和伤亡只列申请，正式年结才扣库存与人口。"
	chart.wonder_layer.definitions = draft.definitions
	chart.wonder_layer.present(chart.world,{"wonders":{"instances":draft.seeds}},true)


func _reset():
	_invalidate()
	var issue = W.problem(draft,chart.world.land)
	if issue:
		_note(issue,true)
		return
	trial = W.new(draft)
	_remember()
	_present(timeline.back())


func _advance(n):
	if not trial: _reset()
	if not trial: return
	var board = Bridge.board(chart.world)
	for site in board.values(): site.merge(environment,true)
	for i in n:
		trial.advance(board)
		_remember()
	_present(timeline.back())
	_note("独立试验从最新年份继续，保留最近 50 年。复位回到开局。各区降雨 %d、地块读数 %d、人口 %d。" % [environment["降雨"],environment["地块读数"],environment["人口"]])


func _remember():
	timeline.append(trial.snapshot())
	year_picker.add_item("回看试验　·　第 %d 年" % trial.year)
	if timeline.size()>50:
		timeline.pop_front()
		year_picker.remove_item(0)
	year_picker.select(timeline.size()-1)


func _present(page):
	chart.wonder_layer.present(chart.world,{"wonders":page},true)
	date.text = "第 %d 年 · %d 个" % [page.year,page.instances.size()]
	var lines = []
	for id in page.instances:
		var s = page.instances[id]
		lines.append("%s　%s · %s　%s" % [id,draft.definitions[s.entity].name,chart.world.place_name(s.region),Log.summary(s)])
	for r in page.audit: lines.append(r.id+"　"+Log.describe(r))
	log_box.text = "\n".join(lines) if lines else "暂无活动实体，点地图放置。"


func _work():
	if not key:
		_note("请先选择基底。",true)
		return {}
	var work = W.blank()
	work.definitions[key] = draft.definitions[key].duplicate(true)
	var issue = W.problem(work)
	if issue:
		_note(issue,true)
		return {}
	return work


func _save():
	var work = _work()
	if not work: return
	var issue = Library.store_local(collection,"wonder",work.definitions[key].name,work)
	_note(issue if issue else "已收录到本世界，请保存世界以保留。",not issue.is_empty())
	_sources()


func _apply():
	var issue = W.problem(draft,chart.world.land)
	if issue:
		_note(issue,true)
		return
	done.call(draft.duplicate(true))
	hide()


func _dialog(save):
	if save and not _work(): return
	file.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	file.current_file = key+".wonder" if save else ""
	file.popup_centered_ratio(.72)


func _transfer(path):
	if file.file_mode==FileDialog.FILE_MODE_SAVE_FILE:
		var work = _work()
		if not work: return
		if not path.to_lower().ends_with(".wonder"): path += ".wonder"
		var out = FileAccess.open(path,FileAccess.WRITE)
		if not out or not out.store_string(JSON.stringify(work,"  ")):
			_note("无法导出文件。",true)
			return
		_note("已导出实体作品。")
		return
	var stream = FileAccess.open(path,FileAccess.READ)
	if not stream or stream.get_length()>LIMIT:
		_note("文件无法读取或超过 2 MiB。",true)
		return
	var data = JSON.parse_string(stream.get_as_text())
	var issue = W.problem(data)
	if issue or data.definitions.size()!=1 or data.seeds:
		_note(issue if issue else "请选择单一基底作品。",true)
		return
	var id = data.definitions.keys()[0]
	_insert(id,data.definitions[id])


func _combinations():
	get_viewport().gui_release_focus()
	if not key:
		_note("请先添加一个基底。",true)
		return
	var data = draft.definitions[key]
	var issue = _composition_problem(data)
	if issue:
		_note(issue,true)
		return
	combinations.edit("wonder",data,_composition_problem,_accept_traits,field if section=="特性" else "")


func _composition_problem(data):
	var issue = W.compile_body(data).get("error","")
	if issue: return issue
	for s in draft.seeds.values():
		if s.entity!=key: continue
		for k in s.values:
			if not data["属性"].has(k): return "开局实例仍指定了初值 · "+k
	return ""


func _accept_traits(data):
	draft.definitions[key] = data
	_show_form("特性")
	_invalidate()
