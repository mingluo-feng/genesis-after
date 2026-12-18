extends VBoxContainer
## 只编辑触发条件和请求。试算列出命中年份，实际目标由当年的地块关系确定。
const Types = preload("res://simulation/tiles/tile_types.gd")
const Effects = Types.Impacts
const UI = preload("res://game/ui/observer_style.gd")
var studio
var rows = []
var list
var summary


func build(editor):
	studio = editor
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",12)
	_text(self,"年末先结算属性，再按当时的关系统一提交。地表升降累积，降雨修正和禁行只影响下一年。")
	list = studio._section(self,"世界作用","＋ 添加作用",add,188)
	_text(self,"地表升降用千分制，海平面为 0。跨过海平面会改变水陆，陡坡可阻断通行。降雨单位为毫米。")
	_text(self,"邻地按共边确定，下游按河道确定。属性增减只作用于拥有同名属性的目标。橙线表示不通。")
	UI.rule(self)
	summary = studio.menu._text(self,"",16,UI.MINT)
	summary.custom_minimum_size.y = 76
	summary.max_lines_visible = 4
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _text(parent,caption):
	var label = studio.menu._text(parent,caption,16,UI.DIM)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func load_rows(data):
	for r in rows:
		list.remove_child(r.row)
		r.row.queue_free()
	rows.clear()
	for r in data: add(r)
	summary.text = ""


func add(data={}):
	if rows.size()>=Effects.LIMIT:
		studio.notice.text = "每种地块最多 8 项世界作用。"
		return
	var box = studio.host._box(list,true,false,4)
	var row = studio.host._box(box,false,false,10)
	var r = {"row":box,"enabled":CheckBox.new()}
	row.add_child(r.enabled)
	r.enabled.button_pressed = data.get("enabled",true)
	r.enabled.toggled.connect(studio._changed)
	studio.menu._text(row,"每",16,UI.DIM)
	r.every = studio._number(row,data.get("every",1),1,999)
	studio.menu._text(row,"年　若",16,UI.DIM)
	r.when = studio._choice(row,studio._keys()+Types.conditions(),data.get("when",""),179)
	r.sign = studio._choice(row,Types.Model.SIGNS,data.get("sign",">="),78)
	r.threshold = studio._number(row,data.get("threshold",50))
	row.add_spacer(false)
	UI.action(row,"移除",func(): rows.erase(r); box.queue_free(); studio._changed(),68,16)
	row = studio.host._box(box,false,false,10)
	studio.menu._text(row,"　　作用于",16,UI.DIM)
	r.target = studio._choice(row,Effects.TARGETS,data.get("target","本地"),145)
	r.op = studio._choice(row,Effects.ACTIONS,data.get("op","抬升地表"),166)
	r.field = studio._choice(row,studio._keys(),data.get("field",""),150)
	r.amount = studio._number(row,data.get("amount",50),1,1000)
	r.unit = studio.menu._text(row,"",16,UI.DIM)
	r.op.item_selected.connect(func(_i): _units(r))
	_units(r)
	UI.rule(box)
	rows.append(r)
	if not studio.loading:
		studio._changed()
		studio._reveal_rule.call_deferred(box)


func _units(r):
	r.field.visible = r.op.text in ["增加属性","减少属性"]
	r.amount.visible = r.op.text!="禁止通行"
	r.unit.text = "封闭目标所有通路" if not r.amount.visible else ("毫米" if "降雨" in r.op.text else "点")


func uses(i):
	return rows.any(func(r):return (r.when.selected==i and r.when.text not in Types.conditions()) or (r.field.visible and r.field.selected==i))


func rename_fields(removed):
	var fields = studio._keys()
	for r in rows:
		var target = r.field.selected
		r.field.clear()
		for key in fields: r.field.add_item(key if key else "待命名")
		if fields: r.field.select(clampi(target-int(removed>=0 and target>removed),0,fields.size()-1))
		var idx = r.when.selected
		var env = Types.conditions().find(r.when.text)
		r.when.clear()
		for key in fields+Types.conditions(): r.when.add_item(key if key else "待命名")
		r.when.select(fields.size()+env if env>=0 else idx-int(removed>=0 and idx>removed))


func draft():
	var result = []
	for r in rows:
		result.append({"enabled":r.enabled.button_pressed,"every":int(r.every.value),"when":r.when.text,
			"sign":r.sign.text,"threshold":int(r.threshold.value),"target":r.target.text,"op":r.op.text,
			"amount":int(r.amount.value) if r.op.text!="禁止通行" else 1})
		if r.field.visible: result.back().field = r.field.text
	return result


func trial(samples,env):
	var lines = []
	for r in draft():
		var hits = []
		for year in range(1,11):
			if Effects.matches(r,year,samples[year],env): hits.append(str(year))
		var text = "未触发"
		if hits:
			var consecutive = hits.size()>2 and int(hits.back())-int(hits.front())==hits.size()-1
			text = "第 "+(hits.front()+"～"+hits.back() if consecutive else "、".join(hits))+" 年"
		lines.append("%s · %s　%s" % [r.target,r.op+r.get("field",""),text if r.enabled else "已停用"])
	summary.text = "固定样地的触发年份，实际结果取决于地图上的关系和环境变化。\n"+"　　".join(lines)
	summary.tooltip_text = summary.text
