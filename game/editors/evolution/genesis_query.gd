extends VBoxContainer
## 查找、筛选和选取只生成规则数据，不访问对局。
const Pack = preload("res://simulation/genesis/package.gd")
const KINDS = ["世界","地块","国家","种族","实体","关系"]
const OPS = [">",">=","==","!=","<=","<"]
var path = LineEdit.new()
var exact = OptionButton.new()
var kind = OptionButton.new()
var feature = OptionButton.new()
var limit = SpinBox.new()
var distance = SpinBox.new()
var order = OptionButton.new()
var reverse = CheckBox.new()
var check = OptionButton.new()
var compare = OptionButton.new()
var condition = LineEdit.new()
var purpose = OptionButton.new()
var tests = {}
var receipt = []
var data
var issue = ""

func build(menu):
	add_theme_constant_override("separation",8)
	var row = menu.host._box(self,false,false,10)
	path.placeholder_text = "追加关系路径，按 → 分隔"
	path.tooltip_text = "例如 所在地区→邻接地区→居民种族。自定义关系填关系名，反向加 ^。"
	path.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(path)
	for box in [exact,kind,feature]:
		row.add_child(box)
		box.fit_to_longest_item = false
		box.custom_minimum_size.x = 147
	kind.add_item("全部类别")
	for label in KINDS: kind.add_item(label)
	row = menu.host._box(self,false,false,10)
	for box in [purpose,check,compare,condition]: row.add_child(box)
	purpose.add_item("筛选候选")
	purpose.add_item("规律条件")
	check.fit_to_longest_item = false
	check.custom_minimum_size.x = 256
	for item in OPS: compare.add_item(item)
	condition.placeholder_text = "比较值"
	condition.size_flags_horizontal = SIZE_EXPAND_FILL
	row = menu.host._box(self,false,false,10)
	row.add_child(order)
	order.fit_to_longest_item = false
	order.custom_minimum_size.x = 200
	row.add_child(reverse)
	reverse.text = "降序"
	for box in [limit,distance]:
		menu._text(row,"取前" if box==limit else "距离上限",16,menu.WHITE)
		box.max_value = 999999
		box.custom_minimum_size.x = 108
		box.tooltip_text = "0 表示不限"
		row.add_child(box)

func reset(p,hosts,world=null):
	data = p
	tests.clear()
	receipt = []
	path.clear()
	condition.clear()
	distance.value = 0
	limit.value = 0
	reverse.button_pressed = false
	kind.select(0)
	purpose.select(0)
	compare.select(0)
	exact.clear()
	exact.add_item("从自身出发")
	for i in hosts.item_count:
		var id = hosts.get_item_metadata(i)
		exact.add_item(hosts.get_item_text(i))
		exact.set_item_metadata(exact.item_count-1,id)
	if world and world.map_ready:
		var seen = {}
		for cell in world.sample.cells.values():
			if not cell.has("group_id") or seen.has(cell.group_id): continue
			seen[cell.group_id] = true
			exact.add_item("分组 · "+cell.group_name)
			exact.set_item_metadata(exact.item_count-1,"group/"+cell.group_id)
	feature.clear()
	feature.add_item("不限特性")
	for id in p.traits:
		feature.add_item(p.traits[id].get("name","特性")+" · "+id.left(6))
	order.clear()
	for name_text in ["全部","随机","最近"]: order.add_item(name_text)
	check.clear()
	check.add_item("不设条件")
	for id in p.defs:
		var label = p.defs[id].name+" · "+id.left(6)
		order.add_item("按 "+label)
		check.add_item(label)
		check.set_item_metadata(check.item_count-1,["read",id])
	for key in Pack.FACTS:
		check.add_item(Pack.FACTS[key])
		check.set_item_metadata(check.item_count-1,["fact",key])

func write(rule,scope,labels):
	issue = ""
	var q = {}
	if exact.selected>0: q.id = exact.get_selected_metadata()
	var steps = []
	if scope!="self": steps.append("*" if scope=="all" else scope)
	for segment in path.text.replace("->","→").split("→",false):
		var step = segment.strip_edges()
		if not step: continue
		steps.append(labels.find_key(step) if step in labels.values() else step)
	if steps: q.path = steps
	if kind.selected>0: q.kind = Pack.KINDS[kind.selected-1]
	if feature.selected>0: q.trait = data.traits.keys()[feature.selected-1]
	if distance.value>0: q.distance = int(distance.value)
	if limit.value>0: q.limit = int(limit.value)
	if order.selected>0:
		q.order = ["all","random","nearest"][order.selected] if order.selected<3 else data.defs.keys()[order.selected-3]
		q.desc = reverse.button_pressed
	if not capture(): return
	if tests.has("when"): rule.when = tests.when
	if tests.has("where"): q.where = tests.where
	if receipt and not q.has("id") and not steps: q.receipt = receipt.duplicate()
	if q: rule.select = q


func capture():
	issue = ""
	if check.selected>0:
		var left = check.get_selected_metadata()
		var type = data.defs[left[1]].type if left[0]=="read" else ("text" if left[1]=="owner" else "real")
		var v = condition.text if type is Array or type=="text" else JSON.parse_string(condition.text)
		if not Pack.A.accepts(type,v):
			issue = "比较值与属性类型不符"
			return
		var operator = OPS[compare.selected]
		if type not in Pack.A.NUMBER and operator not in ["==","!="]:
			issue = "非数值请使用相等或不等比较。"
			return
		var test = [operator,left,v]
		tests["where" if purpose.selected==0 else "when"] = test
		check.select(0)
		condition.clear()
	return true


func restore(r,scope,labels):
	var q = r.get("select",{})
	if q.has("receipt"): receipt = q.receipt.duplicate()
	if r.has("when"): tests["when"] = r.when
	if q.has("where"): tests["where"] = q.where
	if q.has("id"):
		for i in range(1,exact.item_count):
			if exact.get_item_metadata(i)==q.id: exact.select(i)
		if exact.selected==0:
			exact.add_item(q.id)
			exact.set_item_metadata(exact.item_count-1,q.id)
			exact.select(exact.item_count-1)
	var steps = q.get("path",[]).duplicate()
	if steps and (steps[0]=="*" or steps[0] in labels.keys().slice(2)):
		var first = steps.pop_front()
		scope.select(1 if first=="*" else labels.keys().find(first))
	path.text = " → ".join(steps)
	kind.select(1+Pack.KINDS.find(q.get("kind","")))
	feature.select(1+data.traits.keys().find(q.get("trait","")))
	limit.value = q.get("limit",0)
	distance.value = q.get("distance",0)
	reverse.button_pressed = q.get("desc",false)
	order.select((["all","random","nearest"]+data.defs.keys()).find(q.get("order","all")))
