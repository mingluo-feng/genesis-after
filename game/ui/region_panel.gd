extends VBoxContainer
## 所有变动只对照当前查看的封页和前一年。地名、共边与族名取本局固定名录。
const Types = preload("res://simulation/tiles/tile_types.gd")
const UI = preload("res://game/ui/observer_style.gd")
const TINTS = {
	"human":"65dec4","merfolk":"70bdf6","dwarf":"efbd76","elf":"add77d",
	"swarm":"ee927c","newt":"c6a0fc","orc":"ed91c0","sign":"f8dd7e"}
var host
var title
var date
var location
var tile_values
var total
var change
var strip = Control.new()
var groups = []
var legend = GridContainer.new()
var overview
var metrics = {}
var details = RichTextLabel.new()
var button
var expanded = false
var logging_button


func _label(parent,text,px,tint=UI.TEXT,stretch=false):
	var label = host._label(parent,text,px,"text",stretch)
	label.add_theme_color_override("font_color",tint)
	return label


func build(screen):
	host = screen
	add_theme_constant_override("separation",12)
	var row = host._box(self)
	title = _label(row,"",26,UI.WHITE,true)
	title.add_theme_font_override("font",host.menu.serif)
	date = _label(row,"",15,UI.MINT)
	host.game_view._action(row,"close","收起地块信息",host.game_view.close,19)
	location = _label(self,"",17,UI.DIM)
	tile_values = _label(self,"",16,UI.MINT)
	tile_values.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tile_values.hide()
	UI.rule(self)
	overview = host._box(self,true,true,12)
	var population = host._box(overview)
	_label(population,"本地人口",18,UI.TEXT)
	total = _label(population,"",25,UI.WHITE,true)
	change = _label(population,"",15,UI.MINT)
	strip.custom_minimum_size.y = 9
	strip.draw.connect(_draw_strip)
	strip.resized.connect(strip.queue_redraw)
	overview.add_child(strip)
	legend.columns = 2
	legend.add_theme_constant_override("h_separation",20)
	legend.add_theme_constant_override("v_separation",7)
	overview.add_child(legend)
	for i in 8:
		var group = host._box(legend,false,false,7)
		group.size_flags_horizontal = SIZE_EXPAND_FILL
		_label(group,"●",14)
		_label(group,"",16,UI.TEXT,true)
		_label(group,"",17,UI.WHITE)
	overview.add_spacer(false)
	UI.rule(overview)
	var grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation",12)
	grid.add_theme_constant_override("v_separation",14)
	overview.add_child(grid)
	for key in ["存粮","物料","地力","当年收粮","开垦","道路"]:
		var col = host._box(grid,true,false,3)
		col.size_flags_horizontal = SIZE_EXPAND_FILL
		_label(col,key,15,UI.DIM)
		metrics[key] = _label(col,"",21,UI.WHITE)
	overview.add_spacer(false)
	details.size_flags_vertical = SIZE_EXPAND_FILL
	UI.reading(details,17)
	details.add_theme_constant_override("line_separation",4)
	add_child(details)
	UI.rule(self)
	logging_button = UI.action(self,"",_logging)
	logging_button.hide()
	button = UI.action(self,"详情",_toggle)
	UI.button(button,true)
	button.add_theme_stylebox_override("normal",UI.surface(Color("123c43"),8,8))


func _logging():
	var w = host.sim
	if host.past!=-1 or w.hand or not w.surface_cycle: return
	host.timer.stop()
	var t = host.selected
	if w.set_logging_ban(t,not w.surface_cycle.logging_bans.has(t)):
		host.dirty = true
		host._refresh()


func open(show_detail=false):
	expanded = show_detail
	refresh()
	host.game_view.reveal(get_parent())
	_reset_scroll()


func _toggle():
	expanded = not expanded
	refresh()
	_reset_scroll()


func _reset_scroll():
	if not details.visible: return
	# 首次展开展示时，容器排版后才会得到最终的滚动范围。
	await get_tree().process_frame
	details.get_v_scroll_bar().value = 0


func _draw_strip():
	if groups.is_empty():
		strip.draw_rect(Rect2(Vector2.ZERO,strip.size),UI.LINE)
		return
	var x = 0.0
	for group in groups:
		var width = strip.size.x*group.share
		strip.draw_rect(Rect2(x,0,width,strip.size.y),group.tint)
		x += width


func _population(tile):
	var n = 0
	for value in tile.people.values(): n += value
	return n


func _owner(frame,t):
	var cid = frame.owners.get(t,"")
	if not cid: return "无主地"
	var c = frame.nations[cid]
	return c.name+(" · 首都" if c.land.front() == t else "")


func refresh():
	var f = host.frame
	var t = host.selected
	var hand = host.console_panel.visible
	title.text = host.map.observed.place_name(t)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.tooltip_text = title.text
	date.text = host.calendar.date(host.sim.turn)+" · 行动中" if hand else host.viewed_year.text
	var facts = Types.inspect(host.sim,f,t,host.map.observed)
	var kind = facts.get("name",host.map.observed.land[t])
	var plants = f.get("surface",{}).get(t,{}).has("trees")
	logging_button.visible = expanded and plants and host.past==-1 and not host.sim.hand
	if logging_button.visible:
		var banned = host.sim.surface_cycle.logging_bans.has(t)
		logging_button.text = "%s起 · %s本区制材" % [host.calendar.date(host.sim.turn),"允许" if banned else "禁止"]
		logging_button.tooltip_text = "持续到再次切换。田地扩张造成的清林另计。"
	if plants or f.get("surface",{}).get(t,{}).has("basin"): kind = facts.current.label
	location.text = kind+"　·　"+_owner(f,t)
	var readings = []
	for key in facts.get("attributes",{}):
		readings.append(key+" "+String.num(facts.attributes[key],2))
	var holder = f.get("genesis",{}).get("objects",{}).get("tile/"+t,{})

	for id in holder.get("values",{}):
		var v = holder.values[id]
		readings.append(GenesisReport.label(host.sim.world_setup.genesis,id)+" "+GenesisReport.value(v))
	tile_values.visible = not readings.is_empty()
	tile_values.text = "　　".join(readings)
	tile_values.tooltip_text = tile_values.text
	for c in f.nations.values():
		if c.get("former_capital") == t: location.text += "　·　"+c.name+"故都"
	location.tooltip_text = location.text
	if facts.has("params"):
		location.tooltip_text += "\n"+Types.Profile.describe(facts.params)
	elif facts.has("foundation"):
		location.tooltip_text += "\n"+Types.Bases.describe(facts.foundation)
	location.clip_text = true
	button.text = "返回概览" if expanded else "详情"
	var tile = f.get("tiles",{}).get(t,{})
	var previous = host.sim.history[f.round if hand else maxi(0,f.round-1)]
	var prior = previous.get("tiles",{}).get(t,{})
	overview.visible = not expanded and not tile.is_empty()
	details.visible = not overview.visible
	if tile:
		var n = _population(tile)
		total.text = "%d 人" % n
		var delta = n-_population(prior)
		change.text = ("本轮" if hand else "本年")+" %+d 人" % delta
		change.add_theme_color_override("font_color",Color("ffad90") if delta < 0 else UI.MINT)
		groups.clear()
		for sid in tile.people:
			var count = tile.people[sid]
			if count > 0:
				groups.append({"name":host.sim.local_state.species[sid].name,"count":count,
					"share":float(count)/n,"tint":Color(TINTS.get(sid,"9cd1c5"))})
		groups.sort_custom(func(a,b): return a.count > b.count)
		if not hand and not f.round:
			change.text = "共 %d 族" % groups.size() if groups else ""
		strip.queue_redraw()
		for i in legend.get_child_count():
			var row = legend.get_child(i)
			row.visible = i < maxi(1,groups.size())
			if not row.visible: continue
			var entry = groups[i] if groups else {"name":"无人定居","count":0,"tint":UI.DIM}
			row.get_child(0).add_theme_color_override("font_color",entry.tint)
			row.get_child(1).text = entry.name
			row.get_child(2).text = str(entry.count) if groups else ""
		var land = tile.land_state
		metrics["存粮"].text = str(int(tile.food))
		metrics["物料"].text = str(tile.materials)
		metrics["地力"].text = "%d / 100" % land.soil
		metrics["当年收粮"].text = str(tile.harvest) if f.round and not hand else "—"
		metrics["开垦"].text = "%d 级" % land.cleared
		metrics["道路"].text = "%d 级" % land.road
	if details.visible:
		_breakdown(f,t,tile,prior,hand,previous,facts)


func _section(heading,lines):
	details.push_color(UI.MINT)
	details.add_text(heading+"\n")
	details.pop()
	details.add_text("\n".join(lines)+"\n\n")


func _feature_details(page,t):
	var lines = []
	var logs = page.get("feature_log",{}).get(t,{})
	for id in logs:
		if logs[id] is String:
			lines.append(logs[id])
			continue
		for rule in logs[id]:
			var e = logs[id][rule]
			if e.has("op"):
				var gain = "，得到 %s %d" % [e.product,e.gain] if e.has("product") else ""
				lines.append("%s × %d　申请消耗 %s %d，实际 %d%s　%s" % [rule,e.count,e.field,e.requested,e.actual,gain,e.reason])
			else:
				lines.append("%s × %d　%s 申请 %+d，实际 %+d　%s" % [rule,e.count,e.field,e.requested,e.actual,e.reason])
	for r in page.get("feature_requests",[]):
		if r.region==t:
			var title = host.sim.world_setup.get("wonders",{}).get("definitions",{}).get(r.entity,{}).get("name",r.entity)
			lines.append("孕育 %s　申请 %d，实际 %d　%s" % [title,r.amount,r.get("actual",0),r.get("reason","未确认")])
	for r in page.get("feature_changes",[])+page.get("feature_receipts",[]):
		if r.region==t:
			var source = host.sim.country_templates.get(r.source,{}).get("name",r.source)
			if r.has("rule"): source += " · "+r.rule
			if r.has("origins"):
				var origins = []
				for origin in r.origins:
					origins.append("%s %d 份" % [host.map.observed.place_name(origin),r.origins[origin]])
				source += "（来自"+"、".join(origins)+"）"
			lines.append("%s · %s　申请 %+d，实际 %+d　%s" % [source,r.field,r.amount,r.actual,r.reason])
	if lines: _section("地块特性与本地规律",lines)


func _law_details(frame,t):
	var pack = host.sim.world_setup.tile_laws
	var page = frame.tile_laws
	var land = host.map.observed.land[t]
	var lines = []
	if page.error: lines.append("已停止 · "+page.error)
	for o in pack.objects:
		var scope = o.get("scope","")
		if scope not in ["@"+t,"全图",land] and not (scope=="陆地" and land!="水域"): continue
		if not page.state.has(o.name): continue
		var facts = []
		for field in pack.fields:
			if field.name==Types.MARKER or field.has("input") or field.name in pack.outputs.values() or not page.state[o.name].has(field.name): continue
			facts.append(field.name.trim_prefix("图_")+" "+String.num(page.state[o.name][field.name],2)+field.unit)
		lines.append(o.name+" · "+o.kind+("　"+"　".join(facts) if facts else ""))
	var active = page.get("processes",{}).get(t,{}).get("触发",{})
	if active: lines.append("过程　"+"、".join(active.keys()))
	if lines: _section("地块法则 · "+pack.name,lines)


func _water_details(f,t,tile,hand):
	var w = host.sim
	var conditions = null if hand else f.get("habitat",{}).get("conditions",{})
	var cid = f.owners.get(t,w.player if hand else host.focus)
	var lines = []
	var deep = f.get("deep",{}).get(t,{})
	if deep:
		if not w.habitat: lines.append("水深 %d　水压 %d" % [deep.depth,deep.water_pressure])
		var names = []
		for sid in w.deep_access(host.map.observed,t): names.append(w.local_state.species[sid].name)
		lines.append("可承受当地水压　"+("、".join(names) if names else "无"))
		lines.append("海面可航行。无法适应的居民进入海底会死亡。")
		var deaths = f.get("annual",{}).get("vitals",{}).get(t,{}).get("deep_deaths",0)
		if deaths: lines.append("本年因深海环境死亡 %d 人" % deaths)
	if f.owners.has(t):
		var p = w.water_terms(cid,tile.people,t,conditions)
		if p.has("environment"): lines.append("当地海况增加负担 %d 点" % p.environment)
		lines.append("%s使撤守风险增加 %d 个百分点，再计入撤守减免与守土技能。" % ["深海" if deep else "近海",p.extraRisk])
		lines.append("国家减免 %d%%　当地居民减免 %+d%%" % [p.policy,p.residents])
	elif f.nations.has(cid):
		var c = f.nations[cid]
		var p = w.voyage(c,t,f.tiles,conditions,host.map.observed)
		if p.origin:
			if deep: lines.append("出发地可下潜定居 %d 人，至少需 4 人。" % p.available)
			if p.has("environment"): lines.append("目标海况增加负担 %d 点" % p.environment)
			lines.append("%s从%s出海" % [c.name,host.map.observed.place_name(p.origin)])
			if w.basis.custom_actions:
				for action in w.basis.templates.values():
					if action.area=="land" or action.type not in ["explore","expand"]: continue
					var route = w.voyage(c,t,f.tiles,conditions,host.map.observed,action)
					var limits = [action.name]
					if action.threshold: limits.append("%s ≥ %d"%[w.basis.fields[action.sea_metric],route.tech])
					if action.type=="expand": limits.append("出发地 ≥ %d 人"%route.sourcePopulation)
					var bill = w.WorldBasis.Templates.cost(action,route)
					for id in bill: limits.append("%s %d"%[w.basis.stores[id].name,bill[id]])
					lines.append("　".join(limits))
			else: lines.append("出海门槛 %d、当地 %d 人，扩张消耗 %d 粮。" % [p.tech,p.sourcePopulation,p.food])
			lines.append("国家减免 %d%%　出发地居民减免 %+d%%" % [p.policy,p.residents])
		else:
			lines.append("需从相邻的本国居民区出海。")
	lines.append("居民减免按各族人数与水域劳动效率计算。")
	var dev = tile.land_state
	lines.append("渔场 %d 级　航路 %d 级　物料 %d" % [dev.cleared,dev.road,tile.materials])
	_section("深海据点" if deep else "近海据点",lines)


func _civil_details(f,t,prior):
	var values = f.get("foundation",{})
	if not values: return
	var report = f.get("annual",{}).get("foundation",{})
	var owner = f.owners.get(t,"")
	if not owner and prior: owner = prior.owners.get(t,"")
	var lines = []
	for key in values["国家"].get(owner,{}):
		lines.append("%s　%s %s" % [f.nations[owner].name,key,values["国家"][owner][key]])
	var species = host.sim.local_state.species
	for sid in values["种族"].get(t,{}):
		for key in values["种族"][t][sid]:
			lines.append("%s　%s %s" % [species[sid].name,key,values["种族"][t][sid][key]])
	for e in report.get("events",[]):
		if e.tile!=t and (e.tile or (e.actor!=owner and not (e.get("op")=="转移" and e.peer==owner))): continue
		var who = species[e.actor].name if e.tile else f.nations[e.actor].name
		if e.peer: who+=" → "+(species[e.peer].name if e.tile else f.nations[e.peer].name)
		var suffix = "%s %+.3f" % [e.target,e.amount]
		if e.has("ref"): suffix = "申请"+e.op+"　"+str(e.target)
		if e.has("action"): who+=" · "+e.action+" 第 %d 步" % e.step
		if e.get("op") in ["转移","转化"]:
			suffix = "申请 %s %.3f　实耗 %.3f　到账 %s %.3f" % [e.src,e.requested,e.actual,e.target,e.gain]
		elif e.has("actual") and e.actual!=e.requested:
			suffix += "　实扣 %.3f" % e.actual
		lines.append("%s %d · %s　%s　%s" % [e.phase,e.stage,who,e.rule,suffix])
	if report.has("structure"):
		var hosts = host.sim.Evolution.registry(host.map.observed,host.sim.races)
		for receipt in report.structure:
			var ref = receipt.target
			if receipt.get("tile","")==t or ref==["country",owner] or ["country",owner] in ref:
				lines.append(host.sim.Foundation.F.Design.describe(receipt,hosts))
	var done = report.get("done",{}).get(owner,{})
	for action in done:
		lines.append("决策执行　%s　%s" % [action,done[action]])
	var sites = report.get("sites",{}).get(t,{})
	var actions = {"explore":"探索","expand":"扩张","retreat":"撤守"}
	for cid in sites:
		for kind in sites[cid]:
			var score = sites[cid][kind]
			lines.append("%s · %s　%s　%s" % [f.nations[cid].name,actions[kind],
				"排除" if score.excluded else "%.2f 分" % score.score,"、".join(score.rules)])
	var migration = report.get("migration",{}).get(t,{})
	for sid in migration:
		var q = migration[sid]
		var routes = []
		for dest in q.destinations: routes.append("%s %d 人" % [host.map.observed.place_name(dest),q.destinations[dest]])
		lines.append("%s　申请迁出 %d　实迁 %d　%s" % [species[sid].name,q.requested,q.moved,"、".join(routes)])
		if q.moved<q.requested:
			if q.eligible<q.requested: lines.append("本地可迁人数 %d" % q.eligible)
			for dest in q.blocked: lines.append(dest+" · "+q.blocked[dest])
			if q.moved<q.eligible and not q.blocked: lines.append("其余邻区没有接收名额")
	for sid in report.get("actual",{}).get(t,{}):
		var n = report.actual[t][sid]
		lines.append("%s　实计出生 %d　死亡 %d（含饥亡 %d）" % [species[sid].name,n["出生"],n["死亡"]+n["饥亡"],n["饥亡"]])
	lines.append_array(report.get("errors",[]))
	_section("种族与国家法则 · "+host.sim.world_setup.civil_laws.name,lines if lines else ["本区无属性或规律记录"])


static func _activity_lines(row,site):
	var facts = []
	if site.get("units",0): facts.append("%s %d 份　覆盖 %.1f%%" % [row.deposit,site.units,site.density/10.0])
	if site.get("dust",0) or site.get("sediment",0):
		facts.append("空中粉尘 %d　水中沉尘 %d"%[site.get("dust",0),site.get("sediment",0)])
	if site.get("pending",{}):
		facts.append("潜伏 %d 人"%site.pending.values().reduce(func(n,v):return n+v,0))
	if site.get("energy",0): facts.append("孕育能量 "+String.num(site.energy/1000.0,3))
	if site.get("strength",0):
		facts.append("%s　强度 %d" % [row.entity,site.strength])
		var days = site.activity.keys()
		days.sort()
		for n in days: facts.append("剩余 %d 天　强度 %d" % [n,site.activity[n]])
	for key in site.get("attributes",{}): facts.append(key+"　"+str(site.attributes[key]))
	if site.get("exposed",false): facts.append("处于接触范围")
	if site.get("due",0)>row.day: facts.append("距转化还剩 %d 天" % (site.due-row.day))
	return facts


const GenesisReport = preload("evolution/genesis_report.gd")

func _breakdown(f,t,tile,prior,hand,previous,observation):
	details.clear()
	var genesis_report = f.get("annual",{}).get("genesis",{})
	if f.has("genesis"):
		var lines = GenesisReport.inspect(host.sim.world_setup.genesis,f.genesis,genesis_report,"tile/"+t)
		if lines.size()>1: _section("演化规律",lines)
	if observation:
		var source = observation.source
		var current = observation.current
		if source.id: location.tooltip_text+="\n开局模板编号　"+source.id
		var title_text = source.name if source.id else "未记录"
		var summary = ["开局模板　"+title_text,"当期地表　"+current.label]
		if current.values.cover!=null:
			summary.append("植被覆盖　%.1f%%" % current.values.cover)
		var journal = host.sim.journal
		var line = journal.line
		while journal.branches.has(line) and f.round<=journal.branches[line].after:
			line = journal.branches[line].parent
		var branch = "本源" if line==journal.world else "分支 "+line.left(8)
		_section("地区 %s · %s · %s" % [t,host.viewed_year.text,branch],summary)
		var s = f.get("surface",{}).get(t,{})
		if s.has("basin"):
			var b = s.basin
			var lines = ["水深 %.1f 毫米　可耕 %d%%" % [b.depth,b.arable],
				"水位 %.1f 毫米　底高 %d 毫米" % [b.level,b.bottom],
				"积水 %d → %d　容量 %d" % [b.start_pool,b.after,b.capacity],
				"水面蒸发 %d　超容滞留 %d" % [b.pool_evap,b.excess],
				"可通航至 "+ "、".join(b.waterways) if b.waterways else "没有可通航的相邻水道",
				"总水量 %d → %d 毫米·格" % [b.opening,b.closing],
				"降雨 %d　蒸发 %d　入渗 %d" % [b.rain,b.evap,b.infiltration],
				"来水 %d　流出 %d　入海 %d　取用 %d" % [b.incoming,b.outgoing,b.sea,b.draw],
				"积水断路，暂停施工" if b.closed else "水深未阻断陆路"]
			if f.get("tile_laws",{}).get("error",""): lines.append(f.tile_laws.error)
			for e in b.requests:
				lines.append("%s　申请 %d，实得 %d（%s）" % [e.to if e.to else "本地取水",e.requested,e.amount,e.reason])
			_section("洼地水账 · 毫米·格",lines)
		if s.has("trees"):
			var last = previous.get("surface",{}).get(t,s)
			var plants = ["林冠 %.1f%% → %.1f%%　草被 %.1f%%" % [last.canopy*.1,s.canopy*.1,s.grass_cover*.1],
				"树量 %d　草量 %d" % [s.trees,s.grass],"现有林木可制 %d 份物料" % s.timber]
			for r in s.get("uptake",[]):
				plants.append("%s　申请 %d，实得 %.1f 毫米·格（%s）" % [r.rule,r.requested,r.actual,r.reason])
			if s.has("logging"):
				var cut = s.logging
				plants.append("生长 %d　枯损 %d　清林 %d" % [cut.growth,cut.loss,cut.clearing])
				plants.append("%s　申请 %d 份，采伐 %d，制成 %d 份" % ["禁伐" if cut.banned else "制材",cut.requested_materials,cut.wood,cut.materials])
			_section("林草演替",plants)
	for cid in f.get("country_base",{}):
		var show_base = f.owners.get(t)==cid
		if not f.nations.has(cid):
			show_base = host.sim.world_setup.get("entity_countries",[]).any(func(e): return e.rules.country.id==cid and e.place==t)
		if show_base:
			var row = f.country_base[cid]
			var info = []
			var base = host.sim.country_templates[cid].country_base
			var active = base["特性"].keys().filter(func(key): return base["特性"][key])
			if active: info.append("特性　"+"、".join(active))
			var summary = host.sim.Packs.Base.describe(row)
			if summary: info.append(summary)
			for e in row.events:
				var detail = "阶段 %d · %s　" % [e.stage,e.rule]
				if e.get("op")=="转化":
					detail += "申请 %s %s，消耗 %s，得到 %s %s" % [e.src,e.requested,e.actual,e.target,e.gain]
				else:
					detail += e.target+" "+("+" if e.amount>0 else "")+String.num(e.amount,4)
					if e.has("actual") and e.actual!=e.requested: detail += "　实际变化 "+str(sign(e.amount)*e.actual)
				info.append(detail)
			if info: _section(host.sim.country_templates[cid].name+" · 国家基底",info)
	if f.has("wonders"):
		var info = []
		var history = host.game_view.wonder_history
		for id in f.wonders.instances:
			var s = f.wonders.instances[id]
			if s.region==t:
				info.append(host.sim.world_setup.wonders.definitions[s.entity].name+" · "+id+"　"+history.summary(s))
		for r in f.wonders.audit:
			if r.region==t or r.get("to")==t: info.append(r.id+"　"+history.describe(r))
		if info: _section("实体观测",info)
	for row in f.get("entity_countries",[]):
		var site = row.sites.get(t,{})
		var facts = []
		if row.has("fell") and row.origin == t: facts.append("人口归零，国家灭亡")
		facts.append_array(_activity_lines(row,site))
		var eco = f.get("annual",{}).get("ecology",{}).get(t,{})
		if eco.get("id")==row.id:
			var rate = eco.occupied
			var level = "%s覆盖 %.1f%%" % [row.deposit,rate/10.0]
			facts.append("%s　当年可耕比例 %.1f%%"%[level,(1000-rate)/10.0])
			if eco.get("displaced",{}).get("actual",0): facts.append("遗留物侵占建筑及道路 %d 处"%eco.displaced.actual)
			for key in eco.losses:
				var unit = "点" if key=="林草" else ("只" if key in [eco.get("animal_field",""),"驼兽"] else "格")
				facts.append("%s损失 %d %s"%[key,eco.losses[key],unit])
			for flow in eco.flows:
				facts.append("%s → %s　实收 %d"%[flow.rule,host.map.observed.place_name(flow.dest),flow.get("actual",0)])
		var events = row.get("entity_log",{}).get(t,{})
		for key in events:
			var event = events[key]
			var note = "%s · 第 %d–%d 日　%s　申请 %d，实际 %d" % [key,event.first,event.last,event.target,event.requested,event.actual]
			if event.has("reason"): note += "（第 %d 日%s）" % [event.conflict_day,event.reason]
			facts.append(note)
		for loss in row.losses:
			if loss.place == t: facts.append("%s摧毁%s" % [row.entity,loss.building])
		for fact in row.conversions:
			if fact.place == t: facts.append("%s转化 %d 人" % [host.sim.local_state.species[fact.species].name,fact.count])
		if facts:
			if row.id in f.nations:
				facts.push_front("全国人口 %d" % f.nations[row.id].pop)
			elif row.has("fell"):
				facts.push_front("无国土　全国人口 %d" % row.pop)
			else:
				facts.push_front("种族　%s　全国人口 %d" % [row.species,row.pop])
			if row.collection: facts.append("%s　全局累计 %d 人" % [row.collection,row.inside])
			_section(row.name,facts)
	if not tile:
		_section("旧版记录",["该存档没有逐区人口与库存数据。"])
		if not expanded:
			_section("地块信息",["地形　"+host.map.observed.land[t],"相邻地区　%d 处" % host.map.observed.near[t].size()])
			return
	else:
		var lines = []
		for group in groups:
			lines.append("%s　%d 人　%.1f%%" % [group.name,group.count,group.share*100])
		_section("本地人口　%d 人" % _population(tile),lines if lines else ["无人定居"])
		if host.sim.foundation_plan: _civil_details(f,t,previous)
		if host.sim.evolution_plan:
			var world = host.sim
			var report = f.get("annual",{}).get("evolution",{})
			var forecast = hand or not f.round
			if forecast:
				var terrain = {}
				if world.surface_cycle: terrain = world.surface_cycle.effects if hand else world.surface_cycle.opening_effects
				var plan = world.evolution_plan if hand else world.opening_evolution
				report = world.Evolution.stage(world.local_state if hand else world.opening_state,plan,terrain).report if plan else {}
			var notices = world.Evolution.describe(report,t)
			if notices: _section("演化特性 · 预计" if forecast else "演化特性 · 已结算",notices)
		if host.sim.habitat:
			var w = host.sim
			var view = w.Habitat.read(f,t)
			if hand or not f.round:
				var weather = w.habitat.current if hand else w.habitat.opening
				var state = w.local_state if hand else w.opening_state
				var fits = w.habitat.ratings(state,t,tile.people,weather,w.surface_cycle.entities,not hand)
				_section("环境适应 · 预计指数",w.Habitat.describe(weather[t],fits,state.species))
			elif view:
				_section("环境适应 · 结算时指数",w.Habitat.describe(view.conditions,view.assessment.get("groups",{}),w.local_state.species))
		if f.round and not hand:
			var v = f.annual.vitals.get(t,{"birth":0,"death":0})
			_section("人口变化",["年初 %d 人　年末 %d 人" % [_population(prior),_population(tile)],
				"出生 %d 人　死亡 %d 人" % [v.birth,v.death]])
			_section("粮食收支",["年初 %d　年末 %d　净变化 %+d" % [prior.food,tile.food,tile.food-prior.food],
				"收粮 %d　耗粮 %d　缺粮 %d" % [tile.harvest,tile.consumed,tile.shortage]])
			if tile.has("rations"):
				var r = tile.rations
				var facts = ["储粮损耗 %d　免口粮 %d 人" % [r.spoilage,r.exempt]]
				if r.hungry:
					facts.append("挨饿 %d 人　口粮缺口 %.1f%%" % [r.hungry,r.gap*.1])
					facts.append("最长连续挨饿 %d 年" % r.streak)
				elif r.recovering:
					facts.append("口粮恢复，仍在休养 %d 人" % r.recovering)
				if r.hungry or r.recovering:
					facts.append("最高营养损伤 %.1f%%　饥荒死亡 %d 人" % [r.damage*.1,v.get("hunger_deaths",0)])
				_section("居民口粮 · 迁移前",facts)
			var flows = []
			for flow in f.annual.transfers:
				if t not in [flow.from,flow.to]: continue
				var incoming = flow.to == t
				var other = host.map.observed.place_name(flow.from if incoming else flow.to)
				if flow.kind == "migration":
					flows.append("%s　%s%s %s %d 人" % [other,"避荒" if flow.get("refugee",false) else "","迁入" if incoming else "迁出",
						host.sim.local_state.species[flow.species].name,flow.count])
				else:
					flows.append("%s　%s" % [other,"调入 %d 粮" % flow.count if incoming else
						"调出 %d 粮，途中损耗 %d" % [flow.count+flow.loss,flow.loss]])
			_section("调粮与迁移",flows if flows else ["本年没有调粮或自动迁移。"])
		else:
			_section("当前库存",["粮食 %d　物料 %d" % [tile.food,tile.materials],"本年尚未结算。" if hand else "尚未开始年度生产。"])
		var dev = tile.land_state
		if host.map.observed.is_water(t):
			_water_details(f,t,tile,hand)
		else:
			_section("土地与工程",["地力 %d / 100　物料 %d" % [dev.soil,tile.materials],
				"开垦 %d 级　道路 %d 级" % [dev.cleared,dev.road]])
		if f.has("tile_laws"):
			_law_details(f,t)
			_feature_details(f.tile_laws,t)
		if f.get("surface",{}).has(t):
			var s = f.surface[t]
			var water = "年降雨 %d 毫米" % s.rain if s.rain >= 0 else "降雨尚未结算"
			var facts = [water,"土壤水 %d 毫米　地表水 %d 毫米" % [s.water,s.pool],
				"植被 %.1f%%　%s %.1f%%" % [s.cover*.1,"田地占比" if f.has("entities") else "田地估计",s.fields*.1]]
			if s.has("percent"):
				var cause = "土壤缺水" if s.drought >= s.flood else "洪涝"
				if s.has("dry_years"):
					facts.append("地下水储量 %d 毫米" % s.groundwater)
					if s.draw: facts.append("地下水补给农田 %d 毫米" % s.draw)
					if s.diverted: facts.append("灌渠引水 %d 毫米" % s.diverted)
					if s.dry_years:
						facts.append("持续缺水第 %d 年" % s.dry_years)
					elif s.damage:
						facts.append("旱后恢复中，残余旱损 %d%%" % s.damage)
						if s.damage >= maxi(s.flood,s.drought): cause = "旱灾遗留影响"
				if s.percent == 100:
					facts.append("本年无旱涝减产")
				else:
					facts.append("旱灾绝收" if s.percent == 0 else "%s，田间减产 %d%%" % [cause,100-s.percent])
					if s.get("field_before",0):
						facts.append("田间可收 %d → %d 粮" % [s.field_before,s.field_after])
					facts.append("本区实际少收 %d 粮" % s.grain_lost if s.grain_lost else "本区实际收粮未减少")
				if s.natural_soil_delta: facts.append("水土变化使地力 %+d" % s.natural_soil_delta)
				if s.unmade: facts.append("植被不足，少制 %d 份物料" % s.unmade)
			if s.cut: facts.append("采集与开垦减少植被 %.1f 个百分点" % (s.cut*.1))
			if s.vacant: facts.append("原聚落已空置 %d 年" % s.vacant)
			_section("地表 · "+host.calendar.date(f.round)+("末" if f.round else ""),facts)
			if f.has("entities"):
				var features = preload("res://simulation/tiles/entities/map_feed.gd").describe(f.entities,t)
				if features: _section("用地与设施",features)
	if tile and host.sim.world_setup.has("action_rules") and f.owners.has(t):
		var p = host.sim.world_setup.action_rules
		var c = f.nations[f.owners[t]]
		var base_ap = c.balance.get("actions",{}).get("base",host.sim.races[c.id].stats.ap)
		var note = "首都提供基础 %d 点，不计入额外地区。" % base_ap
		if p.version == 2:
			var projected = hand and host.sim.player == c.id
			var budget = host.console_panel.projection if projected else c.balance
			var action = budget.get("actions",{})
			if projected and action: note = "预计下年基础行动力 %d 点，首都不计入额外地区。" % action.base
			if c.land.front() != t:
				if action.get("contributions",{}).has(t):
					note = "%s行政贡献 %.2f　首都通达率 %d%%" % [
						"预计" if projected else "上年" if hand else "本区",action.contributions[t]/100.0,action.reach[t]]
				else:
					note = "年末按人口、道路、口粮和首都距离结算。"
			var lines = [note,"全国行政能力每满 1.00，次年增加 1 点，最多增加 2 点。"]
			if budget.has("mobilization"):
				var bill = budget.mobilization
				lines.append("%s从本区抽调 %d 人，用料 %d。" % [
					"预计" if projected else "上年" if hand else "本年",bill.levies.get(t,0),bill.paid.get(t,0)])
			_section("国家行动力",lines)
		else:
			if c.land.front() != t:
				var missing = host.sim.Actions.missing(tile,p)
				if hand:
					var panel = host.console_panel
					if t in panel.projected_sites:
						note = "按当前安排，预计本区年末达标。"
					elif panel.action_gaps.has(t):
						note = "预计未达标　"+"、".join(panel.action_gaps[t])
					else:
						note = "年末按结算后的人口、道路和缺粮情况判定。"
				else:
					note = "本区达标，计入次年额度。" if not missing else "未达标　"+"、".join(missing)
			_section("国家行动力",[note,"非首都地区至少 %d 人、道路 %d 级且当年无缺粮，每 %d 区增加 1 点，最多增加 %d 点。" % [
				p.residents,p.road,p.sitesPerPoint,p.maxBonus]])
	var neighbors = []
	var map = host.map.observed
	if f.get("feedback",{}).has(t):
		var impacts = []
		for row in f.feedback[t]:
			var term = "每 %d 年" % row.every
			if row.until: term += "，至"+host.calendar.date(row.until)
			var target = row.field+(" → "+row.to if row.to else "")
			impacts.append("%s · %s　%s（%s）\n%s %s　申请 %s　实际 %s%s" % [
				row.kind,row.source,row.rule,term,row.op,target,String.num(row.requested,6),
				String.num(row.actual,6),"　"+row.issue if row.issue else ""])
		_section("地块影响",impacts)
	if f.has("terrain"):
		var env = map.cells[t].environment
		var notes = ["%s　海拔 %.1f　水深 %.1f　累计位移 %+d" % [Types.terrain(map,t),env["海拔"],env["水深"],map.shifts.get(t,0)],
			"共边 %d 处　可通行 %d 处" % [map.near[t].size(),map.routes.get(t,map.near[t]).size()]]
		for event in f.terrain.events:
			if t not in event.targets: continue
			var change = event.op if event.op=="禁止通行" else "%s %d" % [event.op,event.amount]
			notes.append("%s · 作用 %d　%s %s　%s %s" % [map.place_name(event.source),event.rule+1,event.when,
				String.num(event.value,2),change,event.field])
		for key in f.terrain.get("changes",{}).get(t,{}):
			notes.append("合计实变　%s %+.2f" % [key.trim_prefix("图_"),f.terrain.changes[t][key]])
		_section("地块演化",notes)
	for other in map.near[t]:
		neighbors.append("%s　%s　%s" % [map.place_name(other),map.land[other],_owner(f,other)]+("　不通" if other not in map.routes.get(t,map.near[t]) else ""))
	_section("相邻地区　%d" % neighbors.size(),neighbors if neighbors else ["无共边地区"])
	# 战报是附加资料，先显示完整的地块数据和邻区。
	if tile and f.round and not hand:
		_local_report(f.round,t,prior,tile)


func _local_report(year,t,prior,tile):
	t = host.map.observed.place_name(t)
	for entries in host.sim.journal.reports[year].values():
		for e in entries:
			if e.kind != "settlement": continue
			var local = e.evidence.inputs.get("local")
			if local and local.sites.has(t):
				var lines = host.C.Regional.place(local,t)
				for v in e.evidence.get("narrators",{}).values():
					if v.place == t:
						var text = host.C.Regional._voice(v,e)
						if text: lines.append("「"+v.name+" · "+v.title+"」"+text)
				_section("本区战报　〔"+host.C.ref_no(e)+"〕",lines)
				return
	# 无主地不借用任何国家的结算编号。
	var names = {}
	for sid in host.sim.local_state.species: names[sid] = host.sim.local_state.species[sid].name
	var people = host.C.Regional.census(prior.people,tile.people,names)
	var land = host.C.Regional.land_text(host.sim.LocalRecord.land_changes(prior.land_state,tile.land_state))
	var rows = []
	if people: rows.append(people)
	if land: rows.append(land)
	if rows: _section("无主地年初至年末",rows)
