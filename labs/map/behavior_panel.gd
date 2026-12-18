extends Control
## 地图实验场侧栏。图上选区只读，按「放置」才会从开局重算。
const Scenario = preload("res://labs/civilization/originium/scenario.gd")
var host
var terrain = {}
var model
var origin = ""
var focus = ""
var picker = OptionButton.new()
var amount = SpinBox.new()
var stats
var summary
var clock_label
var buttons = []
var titles = {}
var pack
var entity = {}
var overlay = preload("res://map/entity_layer.gd").new()
var toolbar = Control.new()
var toggle = CheckButton.new()
var layer = OptionButton.new()
var legend
var scale_note
const COLORS = {"density":Color("f6d6a1"),"activity":Color("ff9254"),
	"contact":Color("ffcc85"),"energy":Color("88e0d1")}


func build(parent):
	host = parent
	var canvas = host.chart.root_map
	canvas.add_child(overlay)
	canvas.move_child(overlay,host.chart.annotation.get_index())
	host._put(host,toolbar,702,14,420,40)
	toggle.text = "实体图层"
	toggle.button_pressed = true
	toggle.toggled.connect(func(_on): _paint_layer())
	host._put(toolbar,toggle,0,0,127,40)
	layer.add_theme_stylebox_override("normal",host._box(host.PANEL,host.STROKE))
	layer.item_selected.connect(func(_index): _paint_layer())
	host._put(toolbar,layer,132,0,175,40)
	legend = host._label(toolbar,"",314,0,106,40,14,host.IVORY)
	for entry in host.chart.entity_countries:
		picker.add_item(entry.country.name)
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.add_theme_stylebox_override("normal",host._box(host.NIGHT,host.STROKE))
	picker.item_selected.connect(_choose)
	host._put(self,picker,0,0,145,32)
	clock_label = host._label(self,"",154,0,106,32,17,host.GOLD)
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stats = host._label(self,"",0,34,260,25,14,host.MUTED)
	amount.max_value = 1000000
	amount.suffix = "份"
	amount.update_on_text_changed = true
	amount.tooltip_text = "默认使用国家开局规则。独立试验可手动调整初始数量。"
	host._put(self,amount,0,63,115,33)
	buttons.append(host._button(self,"放置并重开",124,63,136,33,_place))
	for i in 3:
		var n = [1,10,30][i]
		buttons.append(host._button(self,"+%d 天" % n,i*89,102,82,33,advance.bind(n)))
	summary = host._label(self,"",0,139,262,46,14,host.MUTED)
	summary.add_theme_constant_override("line_spacing",2)
	scale_note = host._label(self,"",0,185,260,24,14,host.MUTED)


func locked(value):
	value = value or not picker.item_count
	for b in buttons: b.disabled = value
	picker.disabled = value
	amount.editable = not value and (not pack or pack.has("deposit"))


func clear():
	overlay.clear()
	model = null
	terrain.clear()
	titles.clear()
	focus = ""


func install(map):
	if not picker.item_count:
		locked(true)
		inspect(0)
		return
	if not model:
		var w = Scenario.world(map)
		if not w:
			host.details.text = "当前地图无法创建试验。"
			locked(true)
			return
		terrain = Scenario.board(w)
		overlay.install(w.geography)
		for cid in w.order: titles[cid] = w.nations[cid].name
		origin = w.capital_site("tuomatou")
		_choose(picker.selected)
	else:
		_refresh()


func _choose(index):
	pack = host.chart.entity_countries[index]
	entity = Scenario.Trial.Behavior.entity_trait(pack)
	amount.editable = pack.has("deposit")
	layer.clear()
	if pack.has("deposit"): _option("density",pack.deposit.name+"密度")
	if entity: _option("activity",entity.name+"强度")
	if pack.has("contact"): _option("contact","接触范围")
	if pack.has("birth"): _option("energy","孕育能量")
	var a = pack.stats
	stats.text = "人口 %d　科技 %d　统治 %d　文化 %d" % [a.pop,a.tech,a.rule,a.culture]
	stats.tooltip_text = pack.profile.description
	focus = ""
	inspect(host.chart.selected)
	_place()


func _place():
	if not focus: return
	origin = focus
	var result = Scenario.begin(pack,terrain,origin,amount.value,host.chart.world.key)
	if not result.ok:
		host.details.text = result.error
		return
	model = result.trial
	_refresh()


func advance(days):
	if not model: return
	for i in days: model.advance()
	_refresh()


func _refresh():
	var total = model.totals()
	if pack.get("deposit",{}).get("population"):
		stats.text = "人口 %d　科技 %d　统治 %d　文化 %d" % [total.units,pack.stats.tech,pack.stats.rule,pack.stats.culture]
	clock_label.text = "第 %d 天" % model.day
	var info = []
	if entity: info.append(entity.name+"强度 %d" % total.active)
	if pack.has("birth"): info.append("累计孕育 %d" % model.births.size())
	if pack.has("deposit") and not pack.has("birth"): info.append(pack.deposit.name+" %d 份" % total.units)
	var effects = []
	if pack.has("contact"): effects.append("待转化 %d" % total.pending)
	if pack.has("archive"): effects.append("收纳 %d" % total.inside)
	if entity and entity.entity.destroy: effects.append("损毁 %d" % model.losses.size())
	summary.text = "   ".join(info)+"\n"+"   ".join(effects)
	summary.tooltip_text = "五国开局副本，独立于演示疆域。\n初始地点 %s，现有居民 %d。\n点击陆地查阅，取消选中回到初始地点。" % [origin,total.living]
	if model.births:
		summary.tooltip_text += "\n上次孕育在第 %d 天，地点为%s。" % [model.births.back().day,model.births.back().place]
	_paint_layer()


func inspect(id):
	if not terrain:
		host.heading.text = "种族行为"
		host.details.text = "正在准备开局副本…" if picker.item_count else "内置阵容中没有具备实体特性的国家。"
		return
	var t = host.chart.world.regions[id].name if id else origin
	if focus != t:
		focus = t
		amount.value = Scenario.Trial.Behavior.starting_units(pack,terrain[t].area)
	if not model: return
	var s = model.sites[t]
	var pop = s.people.values().reduce(func(a,b): return a+int(b),0)
	var who = titles.get(s.owner,s.terrain)
	host.heading.text = "%s · %s" % [t,who]
	var local = "第 %d 天转化" % s.due if s.due else "无待转化"
	var lines = []
	if pack.has("deposit"):
		lines.append("%s %d  ·  密度 %.1f%%" % [pack.deposit.name,s.units,model.density(s)/10.0])
	if pack.has("birth"):
		lines.append("门槛 %d%%  ·  能量 %.1f / %d" % [pack.birth.min_percent,s.energy/1000.0,pack.birth.cost])
	if entity:
		var exposure = ("已接触" if s.exposed else "未接触") if pack.has("contact") else ""
		lines.append("%s强度 %d    %s" % [entity.name,model.strength(s),exposure])
	lines.append("居民 %d  ·  建筑 %d" % [pop,s.buildings.size()]+("  ·  "+local if pack.has("contact") else ""))
	for key in s.get("attributes",{}): lines.append(key+"　"+str(s.attributes[key]))
	lines.append("点选陆地后按「放置并重开」")
	host.details.text = "\n".join(lines)


func show_controls(enabled):
	toolbar.visible = enabled and picker.item_count > 0
	if not enabled: overlay.hide()


func _option(key,title):
	layer.add_item(title)
	layer.set_item_metadata(layer.item_count-1,key)


func _paint_layer():
	layer.disabled = not toggle.button_pressed
	legend.visible = toggle.button_pressed
	if not visible or not model or not toggle.button_pressed:
		overlay.hide()
		scale_note.text = "实体图层已关闭"
		scale_note.add_theme_color_override("font_color",host.MUTED)
		if model: inspect(host.chart.selected)
		return
	var key = layer.get_item_metadata(layer.selected)
	var values = {}
	var peak = 1
	for t in model.sites:
		var s = model.sites[t]
		match key:
			"density":
				if s.units: values[t] = maxf(0.001,model.density(s)/1000.0)
			"contact":
				if s.exposed: values[t] = 1.0
			"energy":
				if s.energy: values[t] = s.energy/(1000.0*pack.birth.cost)
			"activity":
				if s.activity:
					values[t] = model.strength(s)
					peak = maxi(peak,values[t])
	if key == "activity":
		for t in values: values[t] /= float(peak)
	# 仅源石密度使用黑晶覆盖，其余图层继续按通用图例着色。
	var brush = pack.get("deposit",{}).get("brush","")
	var crystal = key == "density" and brush == "crystal"
	var accent = Color("bfc3cb") if crystal else COLORS[key]
	legend.text = "●  %d 区" % values.size()
	legend.add_theme_color_override("font_color",accent.lightened(0.38))
	scale_note.text = {"density":"底色越深，地区密度越高",
		"energy":"青色越浓，越接近孕育门槛",
		"contact":"斜线标出已接触地区，含邻区",
		"activity":"橙色越浓，活动强度越高"}[key] if values else "当前图层没有匹配地区"
	if crystal and values: scale_note.text = "黑晶越密，%s密度越高" % pack.deposit.name
	scale_note.add_theme_color_override("font_color",accent.lightened(0.45))
	overlay.present(values,accent,key,brush)
	inspect(host.chart.selected)
