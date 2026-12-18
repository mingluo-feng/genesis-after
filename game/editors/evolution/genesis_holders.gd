extends ConfirmationDialog
## 只修改作品副本。持有者引用共享定义，放置时复制模板初值。
const Pack = preload("res://simulation/genesis/package.gd")
const UI = preload("res://game/ui/observer_style.gd")
const Query = preload("genesis_query.gd")
var shelf
var p
var units = OptionButton.new()
var unit_name = LineEdit.new()
var ticks = SpinBox.new()
var attr = OptionButton.new()
var initial = LineEdit.new()
var trait_id = OptionButton.new()
var allowed = OptionButton.new()
var styles = OptionButton.new()
var replacement = OptionButton.new()
var writing
var rule = OptionButton.new()
var template = OptionButton.new()
var target = OptionButton.new()
var edge = LineEdit.new()
var hint = Label.new()
var placement
var bind
var links
var values
var status = Label.new()
var library = OptionButton.new()
var reference
var policy = preload("res://game/world/automatic_editor.gd").new()
var policy_key = ""
var costs
var demand = SpinBox.new()
var damage = SpinBox.new()

func build(owner_shelf):
	shelf = owner_shelf
	var menu = shelf.menu
	title = "时间、持有者与定义"
	UI.dialog(self,18)
	ok_button_text = "应用"
	cancel_button_text = "取消"
	dialog_hide_on_ok = false
	confirmed.connect(_commit)
	var body = VBoxContainer.new()
	add_child(body)
	body.add_theme_constant_override("separation",18)
	body.add_child(status)
	var row = menu.host._box(body,false,false,12)
	for node in [units,unit_name,ticks]: row.add_child(node)
	unit_name.placeholder_text = "单位名称"
	unit_name.custom_minimum_size.x = 142
	ticks.min_value = 1
	ticks.max_value = 999999999
	ticks.custom_minimum_size.x = 162
	menu._text(row,"最小刻度",16,menu.WHITE)
	menu.plain_button(row,"写入换算",_time,16,menu.MINT)
	menu.plain_button(row,"年月日时",_calendar,16)
	units.item_selected.connect(_read_time)
	UI.rule(body)
	reference = menu.host._box(body,false,false,12)
	reference.add_child(library)
	library.custom_minimum_size.x = 395
	library.fit_to_longest_item = false
	menu.plain_button(reference,"引用属性",_reference,16,menu.MINT)
	values = menu.host._box(body,false,false,12)
	values.add_child(attr)
	values.add_child(initial)
	initial.placeholder_text = "持有者初值"
	initial.custom_minimum_size.x = 160
	menu.plain_button(values,"设置初值",_set_value.bind(true),16,menu.MINT)
	menu.plain_button(values,"恢复按需取值",_set_value.bind(false),16)
	attr.item_selected.connect(_read_value)
	costs = menu.host._box(body,false,false,12)
	menu._text(costs,"每地每年需",16,menu.WHITE)
	demand.min_value = 1
	demand.max_value = 1000000
	costs.add_child(demand)
	menu._text(costs,"不足时死亡率增加（‰）",16,menu.WHITE)
	damage.max_value = 1000
	damage.value = 100
	costs.add_child(damage)
	menu.plain_button(costs,"生成生存规律",_needs,16,menu.MINT)
	row = menu.host._box(body,false,false,12)
	row.add_child(trait_id)
	row.add_child(allowed)
	allowed.add_item("通用")
	for label in Query.KINDS: allowed.add_item("限"+label)
	menu.plain_button(row,"设置范围",_restrict,16)
	bind = menu.host._box(row,false,false,12)
	menu.plain_button(bind,"装配",_mount.bind(true),16,menu.MINT)
	menu.plain_button(bind,"卸载",_mount.bind(false),16)
	trait_id.item_selected.connect(_read_trait)
	row = menu.host._box(body,false,false,12)
	row.add_child(rule)
	menu.plain_button(row,"启用或停用",_switch,16)
	menu.plain_button(row,"加入所选特性",_share.bind(true),16,menu.MINT)
	menu.plain_button(row,"从特性移除",_share.bind(false),16)
	writing = menu.host._box(body,false,false,12)
	writing.add_child(styles)
	styles.custom_minimum_size.x = 318
	styles.fit_to_longest_item = false
	menu.plain_button(writing,"引用到所选特性",_style,16,menu.MINT)
	menu.plain_button(writing,"自动偏好",_policy,16,menu.MINT)
	add_child(policy)
	policy.applied.connect(_policy_saved)
	row = menu.host._box(body,false,false,12)
	row.add_child(replacement)
	replacement.custom_minimum_size.x = 215
	replacement.fit_to_longest_item = false
	menu.plain_button(row,"替换所选规律中的属性",_replace_rule,16,menu.MINT)
	menu.plain_button(row,"基于原属性新建",_version,16)
	placement = menu.host._box(body,false,false,12)
	placement.add_child(template)
	menu.plain_button(placement,"放置到所选对象",_place,16,menu.MINT)
	links = menu.host._box(body,false,false,12)
	links.add_child(edge)
	edge.placeholder_text = "关系名称"
	edge.custom_minimum_size.x = 148
	menu._text(links,"→",18,menu.WHITE)
	links.add_child(target)
	menu.plain_button(links,"建立关系",_connect_pair,16,menu.MINT)
	menu.plain_button(links,"另存关系模板",_relation,16)
	for box in [units,attr,trait_id,rule,template,target]:
		box.fit_to_longest_item = false
		box.custom_minimum_size.x = 205
	body.add_child(hint)
	hint.clip_text = true
	hint.custom_minimum_size.x = 765

func open(data):
	p = data
	var host = shelf.hosts
	library.clear()
	if shelf.panel: _definitions("当前世界",shelf.panel.genesis_pack)
	for kind in shelf.L.DEFINITION_SOURCES:
		var books = shelf.L.list_entries(kind)
		for label in books:
			_definitions(label,books[label].get("genesis",books[label]))
	reference.visible = library.item_count>0
	var individual = shelf.editing and not shelf.back_kind and not host.get_selected_metadata().begins_with("type/")
	writing.visible = shelf.kind=="trait_pack"
	styles.clear()
	styles.add_item("不引用文风")
	for kind in ["pen","accent","voice"]:
		var works = shelf.L.list_entries(kind)
		for label in works:
			if shelf.Works.issue(kind,works[label],shelf.menu.settings): continue
			styles.add_item(shelf.Works.CATEGORIES["文风库"][kind]+" · "+label)
			styles.set_item_metadata(styles.item_count-1,{"kind":kind,"name":label,"data":works[label]})
	placement.visible = individual
	links.visible = individual
	bind.visible = shelf.editing or shelf.kind=="entity"
	for control in values.get_children(): control.visible = control==attr or bind.visible
	target.clear()
	for i in host.item_count:
		var id = host.get_item_metadata(i)
		if id.begins_with("type/"): continue
		target.add_item(host.get_item_text(i))
		target.set_item_metadata(target.item_count-1,id)
	status.text = "作品定义"
	if shelf.editing: status.text = shelf.heading.text if shelf.back_kind else "持有者　"+host.get_item_text(host.selected)
	costs.visible = shelf.editing and shelf.holder(p).kind=="species"
	edge.clear()
	hint.text = "每个单位填写所含的最小刻度数。当前最小刻度为 1。"
	refresh()
	popup_centered(Vector2i(845,595))

func refresh():
	for box in [units,attr,trait_id,rule,template]:
		var previous = box.selected
		box.clear()
		var table = {units:p.units,attr:p.defs,trait_id:p.traits,rule:p.rules,template:p.templates}[box]
		for key in table:
			if box==template and table[key].kind!="entity": continue
			var label
			if box==units: label = ("年" if key=="year" else key)+" × "+str(int(table[key]))
			else:
				var title_text = table[key].get("name","")
				if not title_text: title_text = {attr:"属性",trait_id:"特性",rule:"规律",template:"模板"}[box]
				label = title_text+" · "+key.left(8)
				if box==trait_id and bind.visible and key in shelf.holder(p).get("traits",[]): label = "✓ "+label
				if box==rule and not table[key].get("enabled",true): label = "停用 "+label
			box.add_item(label)
			box.set_item_metadata(box.item_count-1,key)
		if previous>=0 and previous<box.item_count: box.select(previous)
	replacement.clear()
	for id in p.defs:
		replacement.add_item(p.defs[id].name+" · "+id.left(8))
		replacement.set_item_metadata(replacement.item_count-1,id)
	_read_time(units.selected)
	_read_value(attr.selected)
	_read_trait(trait_id.selected)

func _version():
	if attr.selected<0: return
	var d = p.defs[attr.get_selected_metadata()]
	_commit()
	if visible: return
	shelf.field.text = d.name
	var index = 4 if d.type is Array else ["int","real","bool","text"].find(d.type)
	shelf.type.select(index)
	shelf.type.item_selected.emit(index)
	shelf.base.text = "无" if d.base==null else str(d.base)
	if index==4: shelf.delta.text = "、".join(d.type)
	shelf.note.text = "修改属性后点「加入属性」生成独立定义。原定义与引用保留。"


func _replace_rule():
	if attr.selected<0 or rule.selected<0 or replacement.selected<0: return
	var old = attr.get_selected_metadata()
	var key = replacement.get_selected_metadata()
	if old==key:
		hint.text = "在上方选择原属性，在本行选择替换属性。"
		return
	var rid = rule.get_selected_metadata()
	var before = p.rules[rid].duplicate(true)
	Pack.replace_rule_attribute(p.rules[rid],old,key)
	var issue = Pack.problem(p)
	if issue:
		p.rules[rid] = before
		hint.text = issue
		return
	hint.text = "已更新所选规律。其他规律与持有者初值保留。" if p.rules[rid]!=before else "这条规律没有引用原属性。"


func _read_time(_i):
	var k = units.get_selected_metadata()
	unit_name.text = "年" if k=="year" else k
	ticks.value = p.units[k]

func _time():
	var key = unit_name.text.strip_edges()
	if key=="年": key = "year"
	if not key: return
	p.units[key] = int(ticks.value)
	refresh()
	hint.text = "已写入 "+key

func _calendar():
	p.units.merge({"year":8640,"月":720,"日":24,"时":1},true)
	refresh()
	hint.text = "一年 12 月，每月 30 日，每日 24 时。"

func _read_value(i):
	initial.clear()
	if i<0 or not bind.visible: return
	var v = shelf.holder(p).get("initial",{}).get(attr.get_selected_metadata())
	if v!=null: initial.text = v if v is String else JSON.stringify(v)

func _set_value(on):
	if attr.selected<0: return
	var id = attr.get_selected_metadata()
	var table = shelf.holder(p).get_or_add("initial",{})
	if on:
		var t = p.defs[id].type
		var v = initial.text if t is Array or t=="text" else JSON.parse_string(initial.text)
		if not Pack.A.accepts(t,v):
			hint.text = "请核对数值类型，布尔值填写 true 或 false。"
			return
		table[id] = v
	else: table.erase(id)
	_read_value(attr.selected)
	hint.text = "已更新持有者初值。"

func _read_trait(i):
	if i<0: return
	var kinds = p.traits[trait_id.get_selected_metadata()].get("kinds",[])
	allowed.select(1+Pack.KINDS.find(kinds[0]) if kinds.size()==1 else 0)

func _style():
	if trait_id.selected<0: return
	var t = p.traits[trait_id.get_selected_metadata()]
	if styles.selected==0:
		t.erase("style")
		hint.text = "已移除文风引用。"
		return
	t.style = styles.get_selected_metadata().duplicate(true)
	t.kinds = ["species" if t.style.kind=="accent" else "country"]
	_read_trait(trait_id.selected)
	hint.text = "已引用「"+t.style.name+"」。导入时写入对应持有者的文风。"

func _policy():
	policy_key = ""
	var mounted = p.objects.get("world",{}).get("traits",[])
	var inactive = []
	for id in p.traits:
		if not p.traits[id].has("auto_policy"): continue
		if id in mounted:
			if not policy_key: policy_key = id
		else: inactive.append(id)
	if not policy_key and inactive: policy_key = inactive[0]
	hint.text = ("已装配 · " if policy_key in mounted else "未装配 · ")+policy_key+"　闲置定义　"+"、".join(inactive)
	var data = shelf.panel.auto_policy if shelf.panel else {}
	if policy_key: data = p.traits[policy_key].auto_policy
	policy.edit(data)
	policy.title = "自动偏好 · "+("正在生效" if policy_key in mounted else "未装配，沿用世界基础值")+"　"+policy_key


func _policy_saved(data):
	var settings = data if data else policy.Auto.defaults()
	if policy_key: p.traits[policy_key].auto_policy = settings
	else:
		shelf.add_feature(p,{"name":"自动演化偏好","kinds":["world"],"auto_policy":settings})
		policy_key = p.traits.keys().back()
	refresh()
	trait_id.select(p.traits.keys().find(policy_key))
	_read_trait(trait_id.selected)
	hint.text = "已保存为世界特性。卸载后恢复该世界的基础偏好。"


func _restrict():
	if trait_id.selected<0: return
	p.traits[trait_id.get_selected_metadata()].kinds = [] if not allowed.selected else [Pack.KINDS[allowed.selected-1]]
	hint.text = "已设置适用范围。"

func _mount(on):
	if trait_id.selected<0: return
	var id = trait_id.get_selected_metadata()
	var h = shelf.holder(p)
	var ids = h.get_or_add("traits",[])
	if on:
		if id in ids:
			hint.text = "该对象已拥有此特性"
			return
		if not Pack.permits(p.traits[id],h.kind):
			hint.text = "特性不适用"
			return
		ids.append(id)
	else: ids.erase(id)
	refresh()
	hint.text = "已更新装配。持有者初值保留。"

func _switch():
	if rule.selected<0: return
	var r = p.rules[rule.get_selected_metadata()]
	r.enabled = not r.get("enabled",true)
	refresh()

func _share(on):
	if rule.selected<0 or trait_id.selected<0: return
	var ids = p.traits[trait_id.get_selected_metadata()].get_or_add("rules",[])
	var id = rule.get_selected_metadata()
	if on and id not in ids: ids.append(id)
	if not on: ids.erase(id)
	hint.text = "该特性共有 %d 条规律。"%ids.size()

func _place():
	if template.selected<0:
		hint.text = "请先从通用实体库导入实体定义。"
		return
	var id = Pack.A.uuid()
	var key = template.get_selected_metadata()
	p.objects[id] = p.templates[key].duplicate(true)
	p.objects[id].template = key
	shelf.holder(p)
	p.objects[Pack.A.uuid()] = {"kind":"relation","edge":"location","from":id,"to":shelf.hosts.get_selected_metadata()}
	hint.text = "已放置 "+id.left(8)+"。应用后可选取该实例。"

func _connect_pair():
	if not edge.text.strip_edges() or target.selected<0: return
	var other = target.get_selected_metadata()
	shelf.holder(p)
	shelf.holder(p,other)
	p.objects[Pack.A.uuid()] = {"kind":"relation","edge":edge.text.strip_edges(),"from":shelf.hosts.get_selected_metadata(),"to":other}
	hint.text = "已建立关系。"

func _relation():
	var key = edge.text.strip_edges()
	if not key: return
	p.templates[Pack.A.uuid()] = {"kind":"relation","name":key,"edge":key,"from":"self","to":"target"}
	hint.text = "已生成从自身到目标的关系模板，可在组合动作中创建。"

func _commit():
	var issue = Pack.problem(p)
	if issue:
		hint.text = issue
		return
	shelf._present(shelf.title.text,p)
	shelf.note.text = "已应用到作品草稿。"
	hide()


func _definitions(label,data):
	if not data is Dictionary or not data.get("defs") is Dictionary: return
	for id in data.defs:
		if p.defs.has(id) or not Pack.A.valid_id(id) or not Pack.A.valid(data.defs[id]): continue
		library.add_item(label+" · "+data.defs[id].name+" · "+id.left(8))
		library.set_item_metadata(library.item_count-1,[id,data.defs[id]])

func _reference():
	if library.selected<0: return
	var pair = library.get_selected_metadata()
	if p.defs.has(pair[0]):
		hint.text = "已引用该定义。"
		return
	p.defs[pair[0]] = pair[1].duplicate(true)
	shelf.add_feature(p,{"name":pair[1].name,"attrs":[pair[0]]})
	refresh()
	attr.select(attr.item_count-1)
	_read_value(attr.selected)
	hint.text = "已引用定义，未复制来源库存。"

func _needs():
	if attr.selected<0: return
	var id = attr.get_selected_metadata()
	var d = p.defs[id]
	if d.type not in Pack.A.NUMBER:
		hint.text = "请选择数值属性。"
		return
	var take = Pack.A.uuid()
	var test = Pack.A.uuid()
	var key = Pack.A.uuid()
	p.rules[take] = {"name":"消耗"+d.name,"select":{"path":["location"],"kind":"tile"},
		"when":["==",["read",id],["read",id]],"actions":[{"op":"consume","id":key,"attr":id,"expr":int(demand.value)}]}
	p.rules[test] = {"name":d.name+"不足","stage":2,"select":{"receipt":[take,key]},
		"when":["<",["actual",take,key],int(demand.value)],"actions":[{"op":"request","port":"mortality","expr":int(damage.value)}]}
	shelf.add_feature(p,{"name":d.name+"需求","kinds":["species"],"rules":[take,test],"attrs":[id]})
	refresh()
	hint.text = "已加入所在地消耗和实耗检查。无表示不适用。"
