extends "res://game/editors/editor_base.gd"
## 局内操作在副本中预演。历史页面只读取封存的对象、挂载及回执。
signal applied
const Live = preload("res://simulation/evolution/live.gd")
const Changes = preload("res://simulation/evolution/changes.gd")
const KINDS = {"country":"国家","tile":"地块","species":"种族","cohort":"地区族群"}
const ACTIONS = {"产生":"新增对象","消亡":"移除对象","建立":"建立关系","断开":"断开关系","法则":"新增种族或国家关系"}
var world
var calendar
var hosts
var view
var year
var site
var nation
var history_mode
var draft = []
var title
var message
var action_col
var instructions
var fields = {}
var mode = OptionButton.new()
var origin = OptionButton.new()
var definition = OptionButton.new()
var target = OptionButton.new()
var species = OptionButton.new()
var input = LineEdit.new()
const Report = preload("genesis_report.gd")
var inspect = OptionButton.new()
var frame_state
var recent
var overview
var network
var audit
var result
var confirm
var preview_button


func _ready():
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var bg = PanelContainer.new()
	bg.add_theme_stylebox_override("panel",UI.surface(Color("041a24"),18,0,Color.TRANSPARENT))
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var main = _box(bg,false,12)
	var row = _box(main,true)
	title = _label(row,"",25,UI.WHITE)
	_action(row,"返回地图",hide)
	var body = _box(main,true,12)
	body.size_flags_vertical = FILL
	action_col = _column(body,1.0)
	_label(action_col,"局内操作",19,UI.WHITE)
	_field(action_col,mode)
	for op in ACTIONS: _item(mode,op,ACTIONS[op])
	mode.item_selected.connect(_form)
	for picker in [origin,definition,target,species,input]:
		fields[picker] = _label(action_col,"",15)
		_field(action_col,picker)
		if picker is OptionButton: picker.item_selected.connect(_changed.bind(picker))
		else: picker.text_changed.connect(func(_s):_invalidate())
	instructions = _label(action_col,"",15,UI.DIM)
	instructions.clip_text = false
	instructions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.rule(action_col)
	preview_button = _action(action_col,"预览变更",_preview)
	confirm = _action(action_col,"确认应用",_commit,"play")
	UI.button(confirm,true)
	var center = _column(body,1.12)
	_label(center,"独立对象与关系",19,UI.WHITE)
	_field(center,inspect)
	inspect.item_selected.connect(_inspect)
	network = _text_area(center)
	var right = _column(body,1.15)
	_label(right,"操作记录",19,UI.WHITE)
	audit = _text_area(right)
	UI.rule(right)
	_label(right,"变更与效果",19,UI.WHITE)
	result = _text_area(right)
	message = _label(main,"",16,UI.MINT)
	visibility_changed.connect(func():
		if not visible:
			world = null
			draft = [])


func _text_area(parent):
	var box = RichTextLabel.new()
	box.size_flags_vertical = FILL
	box.custom_minimum_size.y = 140
	box.selection_enabled = true
	box.add_theme_color_override("default_color",UI.TEXT)
	box.add_theme_constant_override("line_separation",5)
	UI.scroll(box.get_v_scroll_bar())
	parent.add_child(box)
	return box


func _item(picker,key,label,chosen=false):
	var i = picker.item_count
	picker.add_item(label)
	picker.set_item_metadata(i,key)
	picker.set_item_tooltip(i,label)
	if chosen: picker.select(i)


func _value(picker):
	return picker.get_item_metadata(picker.selected) if picker.selected>=0 else null


func _caption(ref):
	if ref[0]=="site": return ref[1]
	if ref[0]=="cohort":
		var pair = ref[1].split("/")
		return pair[0].uri_decode()+" · "+_caption(["species",pair[1].uri_decode()])
	return hosts[ref[0]].get(ref[1],ref[1])


func _edge(edge):
	return "%s → %s  ·  %s" % [_caption(edge[1]),_caption(edge[2]),edge[0]]


func _subject(o):
	if o.op in Changes.Intervention.OPS: return o.target.left(18)+"　"+o.definition.left(12)
	if o.op in ["产生","消亡"]: return _caption(o.target)
	return _edge(o.target)


func _log(entries):
	for entry in entries:
		for o in entry.orders:
			if o.op not in Changes.STRUCTURE: continue
			audit.push_color(UI.MINT)
			audit.add_text("%s  %s\n" % [calendar.date(entry.year),ACTIONS[o.op]])
			audit.pop()
			audit.add_text(_subject(o)+"\n")
		for event in entry.events:
			if event.implicit: audit.add_text("连带断开  "+_edge(event.target)+"\n")


func open(w,past,selected,focus):
	world = w
	calendar = preload("res://game/history/world_calendar.gd").from_creation(w.creation)
	while mode.item_count>ACTIONS.size(): mode.remove_item(mode.item_count-1)
	if w.world_setup.has("genesis"):
		for op in Changes.Intervention.OPS: _item(mode,op,op)
	if mode.selected<0: mode.select(0)
	hosts = Live.registry(w.geography,w.races)
	site = selected
	nation = focus
	history_mode = past>=0 or not w.owners
	var frame = w.history[past]
	year = maxi(1,frame.round) if history_mode else w.turn
	var base = Changes.initial(w)
	if history_mode:
		view = frame.get("evolution",{"groups":base.groups,"bindings":base.bindings,
			"graph":Changes.opening_graph(w.evolution_plan),"entries":[]})
	else:
		view = Changes.snapshot(Changes.current(world))
	var label = calendar.date(frame.round)+"  ·  只读" if history_mode else calendar.date(year)+"  ·  结算前"
	title.text = "关系管理    /    "+label
	action_col.get_parent().get_parent().visible = not history_mode
	network.clear()
	audit.clear()
	for ref in view.graph.objects: network.add_text("●  "+_caption(ref)+"\n")
	for edge in view.graph.links:
		var inactive = edge[1][0]=="site" and edge[2][0]!="site" and not view.groups[base.traits[edge[0]].group]
		network.add_text(_edge(edge)+("  ·  停用" if inactive else "")+"\n")
	inspect.visible = w.world_setup.has("genesis")
	inspect.clear()
	frame_state = {}
	recent = {}
	if inspect.visible:
		var state = frame.get("genesis",{}) if history_mode else w.genesis.snapshot()
		_show_program(state,frame.get("annual",{}).get("genesis",{}))
		overview = network.get_parsed_text()
		if inspect.selected>0: _inspect(inspect.selected)
	if not network.get_parsed_text(): network.add_text("暂无独立对象。可以新增农会等对象，再建立关系。")
	var report = frame.get("annual",{}).get("evolution",{})
	_log(report.get("changes",[]))
	for e in frame.get("annual",{}).get("foundation",{}).get("structure",[]):
		audit.add_text("%s  %s\n%s\n" % [calendar.date(e.tick),"、".join(e.sources),Changes.Foundation.Design.describe(e,hosts)])
	_log(view.entries)
	if view.entries: audit.scroll_to_line(audit.get_line_count()-1)
	if not audit.get_parsed_text(): audit.add_text("本期暂无变更记录。")
	if history_mode:
		result.clear()
		for tid in report.get("sites",{}):
			result.add_text(tid+"\n"+"\n".join(Live.describe(report,tid))+"\n")
		for refusal in report.get("refused",[]):
			if not report.sites.has(refusal.to) and not report.sites.has(refusal.from):
				result.add_text("%s → %s · %d 人未获准迁入\n" % [refusal.from,refusal.to,refusal.count])
		if not result.get_parsed_text(): result.add_text(report.get("error","") if report.get("error") else "本期没有生产修正。")
		_info("历史记录只读。要从这年改变后续演化，请先从地图建立分支。")
	else:
		_form(mode.selected)
	move_to_front()
	show()


func _show_program(state,report):
	var objects = state.get("objects",{})
	var pack = world.world_setup.genesis
	frame_state = state
	recent = report
	_item(inspect,"","全部关系")
	for key in objects:
		var h = objects[key]
		_item(inspect,key,Report.title_for(key,h),key=="tile/"+site)
		if h.kind=="relation":
			network.add_text(h.from.left(12)+" → "+h.edge+" → "+h.to.left(12)+"\n")
		elif h.kind=="entity" or h.traits:
			var names = []
			for id in h.traits: names.append(pack.traits[id].get("name",id.left(8)))
			network.add_text("●  "+key.left(18)+"  "+"、".join(names)+"\n")
	for change in report.get("interventions",[])+state.get("interventions",[]):
		var order = change.order
		var host = state.objects.get(order.target,{})
		var subject = Report.title_for(order.target,host) if host else order.target.left(18)
		var definition_data = pack.traits.get(order.definition,pack.templates.get(order.definition,{}))
		if order.definition: subject += "　"+definition_data.get("name",order.definition.left(8))
		audit.add_text("%s　%s　%s\n"%[calendar.date(change.year),order.op,subject])


func _inspect(i):
	network.clear()
	if i==0:
		network.add_text(overview)
		return
	var id = inspect.get_item_metadata(i)
	var lines = Report.inspect(world.world_setup.genesis,frame_state,recent,id)
	if not history_mode and recent: lines.insert(0,"当前属性　·　收支取上次年末结算")
	network.add_text("\n".join(lines))


func _program_form(op):
	var k = world.genesis
	_show_field(target,"持有者" if op!="建立连线" else "终点")
	for id in k.objects:
		var h = k.objects[id]
		if op=="移除实例" and h.kind not in ["entity","relation"]: continue
		var label = id.left(22)
		if h.kind=="relation": label = h.edge+" · "+id.left(8)
		elif hosts.has(h.kind): label = hosts[h.kind].get(id.get_slice("/",1),label)
		_item(target,id,label,id=="tile/"+site)
		if op=="建立连线": _item(origin,id,label)
	if not target.item_count: return _empty("没有可用实例。")
	if op=="建立连线": _show_field(origin,"起点")
	if op in ["放置实体","建立连线"]:
		_show_field(definition,"模板")
		for id in k.pack.templates:
			var d = k.pack.templates[id]
			if d.kind==("entity" if op=="放置实体" else "relation"): _item(definition,id,d.get("name","模板")+" · "+id.left(8))
	elif op!="移除实例":
		_show_field(definition,"特性")
		for id in k.pack.traits:
			var d = k.pack.traits[id]
			_item(definition,id,d.get("name","特性")+" · "+id.left(8))
	if op!="移除实例" and not definition.item_count: return _empty("请在世界草稿中加入定义。")
	instructions.text = "操作会触发对应规律。卸载保留现有属性，移除实例会断开关联。"


func _info(text,error=false):
	message.text = text
	message.tooltip_text = text
	message.add_theme_color_override("font_color",UI.MARGIN_NOTE if error else UI.MINT)


func _invalidate():
	draft = []
	confirm.disabled = true
	result.clear()
	result.add_text("预览会检查关系和受影响的地区。确认后在本年结算时生效。")
	_info("操作会随存档与历史分支保留。已结算的年份保持原样。")


func _show_field(picker,label):
	fields[picker].text = label
	fields[picker].show()
	picker.show()


func _form(_i):
	_invalidate()
	for picker in fields:
		fields[picker].hide()
		picker.hide()
		picker.clear()
	input.max_length = 80
	preview_button.disabled = false
	var op = _value(mode)
	if op in Changes.Intervention.OPS: return _program_form(op)
	match op:
		"法则":
			_show_field(definition,"有向关系")
			for pair in Changes.types_for(world): _item(definition,pair,pair[0]+" · "+KINDS[pair[1]])
			if not definition.item_count: return _empty("请先在新局法则中定义关系。")
			_targets()
		"建立":
			_show_field(origin,"起点")
			for ref in view.graph.objects: _item(origin,ref,ref[1])
			if not origin.item_count: return _empty("请先新增一个独立对象。")
			_show_field(definition,"关系类型")
			var catalog = Changes.initial(world).traits
			for id in catalog:
				var kind = catalog[id].kind
				_item(definition,id,id+"  ·  "+KINDS[kind]+("标记" if catalog[id].get("marker",false) else ""))
			_item(definition,null,"对象之间的联络")
			_targets()
		"产生":
			_show_field(input,"对象名称")
			input.placeholder_text = "例如 北部农会"
			instructions.text = "新增独立对象后，可与地区、国家或种族建立服务关系，也可与其他对象建立联络。"
		"消亡":
			_show_field(target,"要移除的独立对象")
			for ref in view.graph.objects: _item(target,ref,ref[1])
			if not target.item_count: return _empty("本局还没有独立对象。")
			instructions.text = "移除时自动断开所有相关关系。重新使用原名不会恢复旧关系。"
		"断开":
			_show_field(target,"要断开的关系")
			for edge in view.graph.links: _item(target,edge,_edge(edge))
			if not target.item_count: return _empty("还没有建立关系。")
			instructions.text = "断开后，这条关系的效果随之结束，保留两端对象。"


func _empty(text):
	preview_button.disabled = true
	instructions.text = text


func _changed(_i,picker):
	_invalidate()
	if _value(mode) not in Changes.Intervention.OPS and (picker==definition or picker==origin): _targets()


func _targets():
	preview_button.disabled = false
	for picker in [target,species,input]:
		picker.clear()
		picker.hide()
		fields[picker].hide()
	var id = _value(definition)
	if _value(mode)=="法则":
		_show_field(origin,"起点 A")
		_show_field(target,"终点 B")
		var table = hosts[id[1]]
		var prior = _value(origin) if origin.item_count else null
		origin.clear()
		for key in table:
			if id[1]=="country" and not Changes.country_present(world,key): continue
			_item(origin,key,table[key],key==prior)
		for key in table:
			if id[1]=="country" and not Changes.country_present(world,key): continue
			if key!=_value(origin): _item(target,key,table[key])
		if not target.item_count: return _empty("需要两个已建国且仍在场的国家。")
		instructions.text = "沿此关系的规律读取 B 的数值，作用于 A。种族关系只在两族共居的地区生效。"
		return
	if id==null:
		_show_field(target,"联络终点")
		for ref in view.graph.objects:
			if ref!=_value(origin): _item(target,ref,ref[1])
		_show_field(input,"联络名称")
		input.placeholder_text = "联络"
		instructions.text = "联络只登记方向与名称。如需影响生产或迁移，请选择相应的服务关系。"
		if not target.item_count: _empty("需要至少两个独立对象。")
		return
	var item = Changes.initial(world).traits[id]
	var kind = item.kind
	_show_field(target,"地块" if kind=="cohort" else KINDS[kind])
	var table = hosts.tile if kind=="cohort" else hosts[kind]
	for key in table:
		if kind=="country" and not Changes.country_present(world,key): continue
		_item(target,key,table[key],key==site if kind in ["tile","cohort"] else key==nation)
	if kind=="cohort":
		_show_field(species,"当地种族")
		for key in hosts.species: _item(species,key,hosts.species[key],world.local_state.tiles[_value(target)].people.has(key))
	instructions.text = item.group+("  ·  已启用" if view.groups.get(item.group,true) else "  ·  已停用")+"\n"+ "、".join(item.rules.keys())
	instructions.text += "\n效果仅在关系存续期间生效。"


func _order():
	var op = _value(mode)
	if op in Changes.Intervention.OPS:
		return {"op":op,"origin":_value(origin) if origin.item_count else "","target":_value(target),"definition":_value(definition) if definition.item_count else ""}
	var used = Changes.current(world).used
	var serial = used.size()+1
	while used.has("局内/%d/%d" % [year,serial]): serial += 1
	var o = {"source":"局内/%d/%d" % [year,serial],"op":op}
	var id = _value(target)
	match op:
		"法则":
			var pair = _value(definition)
			o.op = "建立"
			o.target = [pair[0],[pair[1],_value(origin)],[pair[1],id]]
		"建立":
			var key = _value(definition)
			if key==null:
				var name_text = input.text.strip_edges()
				o.target = [name_text if name_text else "联络",_value(origin),id]
				return o
			var kind = Changes.initial(world).traits[key].kind
			if kind=="cohort": id = Live.District.cohort_id(id,_value(species))
			o.target = [key,_value(origin),[kind,id]]
		"产生": o.target = ["site",input.text.strip_edges()]
		_: o.target = id
	return o


func _preview():
	if history_mode or preview_button.disabled: return
	_invalidate()
	var order = _order()
	var trial = world.preview_evolution([order])
	result.clear()
	if not trial.ok:
		result.add_text(trial.error)
		_info("未通过检查，当前世界保持原样。",true)
		return
	if order.op in Changes.Intervention.OPS:
		result.add_text(order.op+"　"+_subject(order)+"\n对象数变动 %+d　触发 %d 项申请"%[trial.delta,trial.changes])
		draft = [order]
		confirm.disabled = false
		_info("检查通过，当前世界尚未修改。")
		return
	result.push_color(UI.MINT)
	result.add_text(ACTIONS[order.op]+"  ·  "+_subject(order)+"\n")
	result.pop()
	for event in trial.view.entries.back().events:
		if event.implicit: result.add_text("连带断开  "+_edge(event.target)+"\n")
	var effects = world.surface_cycle.effects if world.surface_cycle else {}
	var old = Live.stage(world.local_state,world.evolution_plan,effects).report
	var count = 0
	for tid in trial.report.sites.merged(old.sites):
		if trial.report.sites.get(tid,[])==old.sites.get(tid,[]): continue
		count += 1
		var lines = Live.describe(trial.report,tid)
		result.add_text(tid+"  ·  变更后\n"+("\n".join(lines) if lines else "无生产修正")+"\n")
	if not count: result.add_text("当前生产修正不变。迁入条件在出现申请时判断。\n")
	if trial.has("civil"):
		var f = trial.civil
		result.add_text("按当前行动试算　需粮 %d　出生 %d　死亡 %d\n" % [f.need,f.births,f.deaths])
		for cid in f.values["国家"]:
			for key in f.values["国家"][cid]:
				result.add_text("%s　%s %s\n" % [_caption(["country",cid]),key,f.values["国家"][cid][key]])
		if f.falls: result.add_text("预计解体　"+"、".join(f.falls)+"\n")
		for e in f.structure: result.add_text(Changes.Foundation.Design.describe(e,hosts)+"\n")
		for issue in f.errors: result.add_text(issue+"\n")
	draft = [order]
	confirm.disabled = false
	_info("检查通过   ·   %d 处生产修正变化   ·   尚未提交" % count)


func _commit():
	if not draft or history_mode or world.turn!=year: return
	var applied_order = draft.front()
	var response = world.apply_evolution(draft)
	if not response.ok:
		_info(response.error,true)
		return
	applied.emit()
	open(world,-1,site,nation)
	_info("已应用   ·   "+ACTIONS.get(applied_order.op,applied_order.op)+"  "+_subject(applied_order))
