extends VBoxContainer
## 国家资料只读所选年快照。换页不改变地图选择、时间或本国。
const UI = preload("res://game/ui/observer_style.gd")
const Industry = preload("res://game/ui/industry_panel.gd")
const Region = preload("res://game/ui/region_panel.gd")
const INK = Color("071f2a")
var host
var cover
var seal
var title
var date
var header
var stats
var tabs = []
var pages = []
var values = {}
var abilities = RichTextLabel.new()
var extras
var work = []
var legend
var allocation_row
var visible_model
var strip
var history_button
var place
var residents
var local_grid
var cached_pack
var identity = []
var page = 0


func build(screen):
	host = screen
	add_theme_constant_override("separation",0)
	var panel = get_parent()
	var style = UI.surface(INK,1,18,Color("63919b99"))
	style.shadow_color = Color("00101966")
	style.shadow_size = 12
	panel.add_theme_stylebox_override("panel",style)
	_header()
	var margin = MarginContainer.new()
	margin.size_flags_vertical = SIZE_EXPAND_FILL
	for side in ["left","right","bottom"]: margin.add_theme_constant_override("margin_"+side,20)
	add_child(margin)
	var body = host._box(margin,true,true,0)
	_totals(body)
	var nav = host._box(body,false,false,0)
	for caption in ["概况","首都","国家故事","能力"]:
		var b = UI.action(nav,caption,select.bind(tabs.size()),0,17)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		tabs.append(b)
	_overview(body)
	_capital(body)
	host.bio = RichTextLabel.new()
	host.bio.size_flags_vertical = SIZE_EXPAND_FILL
	UI.reading(host.bio,17)
	_page_margin(body,host.bio)
	abilities.size_flags_vertical = SIZE_EXPAND_FILL
	UI.reading(abilities,16)
	_page_margin(body,abilities)
	_footer(body)
	select(0)
	visibility_changed.connect(_load_cover)


func _label(parent,caption,px,tint=UI.TEXT,expand=false):
	var l = host._label(parent,caption,px,"text",expand)
	l.add_theme_color_override("font_color",tint)
	if expand: l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l


func _header():
	header = Control.new()
	add_child(header)
	cover = TextureRect.new()
	header.add_child(cover)
	cover.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cover.mouse_filter = MOUSE_FILTER_IGNORE
	# 保留插画右上方的细节，国徽和国名下方渐变至面板底色。
	var shader = Shader.new()
	shader.code = """
shader_type canvas_item;
varying vec2 pos;
uniform vec2 bounds;
void vertex() { pos = VERTEX; }
void fragment() {
	vec2 p = pos / bounds;
	vec2 corner = max(vec2(17.0 - min(pos.x, bounds.x-pos.x),17.0-pos.y),vec2(0.0));
	float shade = (1.0-smoothstep(0.22,1.0,p.y)) * (0.48+0.52*p.x);
	COLOR.a *= shade * (1.0-smoothstep(16.0,17.0,length(corner)));
}"""
	cover.material = ShaderMaterial.new()
	cover.material.shader = shader
	cover.resized.connect(func(): cover.material.set_shader_parameter("bounds",cover.size))
	var close = UI.action(header,"",host.game_view.close,34,17,"close")
	close.custom_minimum_size.y = 34
	close.tooltip_text = "收起国家资料"
	close.add_theme_stylebox_override("normal",UI.surface(Color("031621a8"),5,17,Color("ffffff30")))
	host.game_view._place(close,PRESET_TOP_RIGHT,-46,12,34,34)
	date = _label(header,"",14,UI.WHITE)
	date.add_theme_stylebox_override("normal",UI.surface(Color("031621af"),6,6,Color.TRANSPARENT))
	date.position = Vector2(18,13)
	var row = host._box(header,false,false,13)
	host.game_view._place(row,PRESET_BOTTOM_WIDE,19,-71,-36,64)
	seal = UI.seal(row,60)
	var words = host._box(row,true,true,0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	title = _label(words,"",27,UI.WHITE,true)
	title.add_theme_font_override("font",host.menu.serif)
	host.policy = _label(words,"",15,Color("d2e4e7"),true)
	for l in [title,host.policy]:
		l.add_theme_color_override("font_shadow_color",Color("00131ee0"))
		l.add_theme_constant_override("shadow_outline_size",3)


func _load_cover():
	if not is_visible_in_tree() or not host.focus: return
	var pack = host.sim.races[host.focus]
	if not is_same(pack,cached_pack):
		cached_pack = pack
		cover.texture = host.menu.pack_picture(pack)


func _totals(body):
	stats = host._box(body,false,false,0)
	for key in ["全国人口","领地","行动力"]:
		if key!="全国人口":
			var rule = UI.rule(stats)
			rule.custom_minimum_size.y = 34
			rule.size_flags_vertical = SIZE_SHRINK_CENTER
		var col = host._box(stats,true,false,1)
		col.size_flags_horizontal = SIZE_EXPAND_FILL
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		var label = _label(col,key,14,UI.DIM)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var value = _label(col,"",23,UI.WHITE,true)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		values[key] = value
	host.counts = values["全国人口"]
	host.counts.mouse_filter = MOUSE_FILTER_PASS


func _page_margin(body,child):
	var inset = MarginContainer.new()
	body.add_child(inset)
	inset.size_flags_vertical = SIZE_EXPAND_FILL
	for side in ["top","bottom"]: inset.add_theme_constant_override("margin_"+side,14)
	inset.add_child(child)
	pages.append(inset)


func _grid(parent,keys):
	var grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation",22)
	grid.add_theme_constant_override("v_separation",11)
	parent.add_child(grid)
	for key in keys:
		var cell = host._box(grid,false,false,5)
		cell.size_flags_horizontal = SIZE_EXPAND_FILL
		_label(cell,key,15,UI.DIM)
		var v = _label(cell,"",17,UI.WHITE,true)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.mouse_filter = MOUSE_FILTER_PASS
		values[key] = v
	return grid


func _overview(body):
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.scroll(scroll.get_v_scroll_bar())
	_page_margin(body,scroll)
	var col = host._box(scroll,true,true,13)
	_grid(col,["粮食","矿产","驼兽"])
	var actions = host._box(col,false,false,12)
	_label(actions,"成长点",15,UI.DIM)
	values["成长点"] = _label(actions,"",17,UI.WHITE)
	host.info = _label(actions,"",15,UI.DIM,true)
	host.info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	host.info.mouse_filter = MOUSE_FILTER_PASS
	extras = _label(col,"",16,UI.MINT)
	extras.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_industry(col)
	host.trend.custom_minimum_size.y = 105
	host.trend.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(host.trend)
	var opening = _label(col,"尚无年度记录，推进一年后可查看领土变化",15,UI.DIM)
	opening.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	opening.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	opening.size_flags_vertical = SIZE_EXPAND_FILL
	values["初始"] = opening


func _industry(parent):
	var b = UI.action(parent,"",host._open_sectors,0,16)
	host.sector_button = b
	b.custom_minimum_size.y = 64
	b.add_theme_stylebox_override("normal",UI.surface(Color("10313e"),0,10,UI.LINE))
	var col = host._box(b,true,false,9)
	host.game_view._place(col,PRESET_FULL_RECT,13,10,-26,-20)
	var row = host._box(col,false,false,10)
	_label(row,"产业分配",16,UI.TEXT,true)
	allocation_row = row
	var arrow = UI.seal(row,15)
	arrow.texture = UI.Icons.icon("chevron",15)
	strip = HBoxContainer.new()
	strip.custom_minimum_size.y = 5
	strip.add_theme_constant_override("separation",2)
	col.add_child(strip)
	legend = GridContainer.new()
	legend.columns = 2
	legend.add_theme_constant_override("h_separation",12)
	col.add_child(legend)
	for child in b.find_children("*","Control",true,false): child.mouse_filter = MOUSE_FILTER_IGNORE


func _sectors(model):
	if visible_model==model: return
	visible_model = model
	for label in work:
		label.get_parent().remove_child(label)
		label.queue_free()
	work.clear()
	for bar in strip.get_children():
		strip.remove_child(bar)
		bar.queue_free()
	legend.visible = not model.standard
	var b = host.sector_button
	b.custom_minimum_size.y = 64 if model.standard else 67+ceili(model.ids.size()/2.0)*24
	for i in model.ids.size():
		var tint = Industry.color_for(i)
		var label = _label(allocation_row if model.standard else legend,"",15,tint,not model.standard)
		if model.standard: allocation_row.move_child(label,allocation_row.get_child_count()-2)
		label.mouse_filter = MOUSE_FILTER_IGNORE
		work.append(label)
		var bar = ColorRect.new()
		bar.color = tint
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.mouse_filter = MOUSE_FILTER_IGNORE
		strip.add_child(bar)


func _capital(body):
	var col = VBoxContainer.new()
	col.add_theme_constant_override("separation",14)
	_page_margin(body,col)
	var row = host._box(col,false,false,8)
	var pin = UI.seal(row,20)
	pin.texture = UI.Icons.icon("pin",20,"#56f6d2")
	place = _label(row,"",19,UI.WHITE,true)
	UI.action(row,"地区详情",_open_region,0,15,"chevron").icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	local_grid = _grid(col,["存粮","物料","地力","开垦","道路","收粮"])
	UI.rule(col)
	residents = RichTextLabel.new()
	residents.size_flags_vertical = SIZE_EXPAND_FILL
	UI.reading(residents,16)
	residents.add_theme_constant_override("table_v_separation",7)
	residents.add_theme_constant_override("table_h_separation",34)
	col.add_child(residents)


func _residents(tile,frame,site):
	var total = 0
	for n in tile.people.values(): total += n
	residents.clear()
	residents.push_color(UI.MINT)
	residents.add_text("本地人口　%d 人" % total if total else "无人定居")
	residents.pop()
	if frame.round:
		var changes = frame.annual.vitals.get(site,{"birth":0,"death":0})
		residents.add_text("　　　出生 %d　死亡 %d" % [changes.birth,changes.death])
	if total:
		residents.newline()
		residents.push_table(2)
		for i in 2: residents.set_table_column_expand(i,true)
		for sid in tile.people:
			if not tile.people[sid]: continue
			residents.push_cell()
			residents.push_color(Color(Region.TINTS.get(sid,"9cd1c5")))
			residents.add_text("●  ")
			residents.pop()
			residents.add_text("%s　%d 人" % [host.sim.local_state.species[sid].name,tile.people[sid]])
			residents.pop()
		residents.pop()
	if frame.round:
		residents.push_color(UI.DIM)
		residents.add_text("\n耗粮 %d　缺粮 %d" % [tile.consumed,tile.shortage])
		residents.pop()


func _open_region():
	host.selected = host.sim.capital_site(host.focus)
	host.map.center(host.selected)
	host._refresh()
	host.game_view.region.open(true)


func _footer(body):
	var row = host._box(body,false,false,12)
	history_button = UI.action(row,"查看国史",host._open_book,0,17)
	history_button.add_theme_stylebox_override("normal",UI.surface(Color("0d2c39"),8,9,UI.LINE))
	host.take_entry = UI.action(row,"接管国家",host._request_turn,0,17)
	host.take_entry.size_flags_stretch_ratio = 1.35
	for b in [history_button,host.take_entry]:
		b.custom_minimum_size.y = 44
		b.size_flags_horizontal = SIZE_EXPAND_FILL
	for state in ["normal","hover","pressed"]:
		var tint = {"normal":"67e3cc","hover":"93f6df","pressed":"4ac8b1"}[state]
		host.take_entry.add_theme_stylebox_override(state,UI.surface(Color(tint),8,9,Color.TRANSPARENT))
		host.take_entry.add_theme_color_override("font"+("" if state=="normal" else "_"+state)+"_color",INK)
	host.take_entry.add_theme_stylebox_override("disabled",UI.surface(Color("11333c"),8,9,UI.LINE))


func fit(height):
	header.custom_minimum_size.y = clampf(height-510,106,144)
	stats.custom_minimum_size.y = 68 if height<590 else 78


func select(i):
	page = i
	if i==3:
		_abilities(host.sim.basis,host.frame.nations[host.focus])
		abilities.scroll_to_line(0)
	for j in tabs.size():
		pages[j].visible = j==i
		UI.button(tabs[j],j==i,true)


func _abilities(model,c):
	abilities.clear()
	abilities.push_color(UI.MINT)
	abilities.add_text("能力等级　·　可用成长点 %d\n"%c.points)
	abilities.pop()
	if not model.skills: abilities.add_text("本世界未设置能力。\n")
	for id in model.ordered():
		var row = model.skills[id]
		var cost = "每级 %d 点"%row.cost if row.enabled else "不开放加点"
		abilities.add_text("%s　%d / %d　　%s\n"%[row.name,model.level(c,id),row.cap,cost])
	abilities.push_color(UI.MINT)
	abilities.add_text("\n能力效果　·　按当前等级试算\n")
	abilities.pop()
	if not model.effect_rows: abilities.add_text("本世界未设置能力效果。")
	var trace = model.contributions(c)
	var targets = model.Effects.targets(model.skills,model.stores,model.metrics)
	var ids = []
	for group in model.terms.values():
		for part in group: ids.append(part.id)
	for id in ids:
		var row = model.effect_rows[id]
		var result = trace[id]
		var title_text = row.name
		if targets[row.target]!=row.name: title_text += " → "+targets[row.target]
		abilities.add_text(title_text+"　"+(host.C.num(result.request) if result.active else "条件未满足")+"\n")
		abilities.push_color(UI.DIM)
		if row.condition: abilities.add_text("条件　"+row.condition+" > 0\n")
		abilities.add_text(row.formula+"\n")
		abilities.pop()
		var group = model.terms[row.target]
		if group.back().id==id and (row.target in model.Effects.DEFAULTS or row.target in model.metrics):
			var total = model.effect(c,row.target)
			if model.metrics.has(row.target) or group.size()>1 or total!=result.request:
				abilities.add_text(targets[row.target]+"合计　"+host.C.num(total)+"\n")


func _value(key,n):
	var l = values[key]
	var exact = host.C.num(n)
	l.tooltip_text = key+"　"+exact
	l.text = exact
	if exact.length()>7:
		if n>0 and n<0.01: l.text = "<0.01"
		elif n>=100000000: l.text = String.num(n/100000000.0,1).trim_suffix(".0")+"亿"
		elif n>=10000: l.text = String.num(n/10000.0,1).trim_suffix(".0")+"万"
		else: l.text = String.num(n,2).trim_suffix(".0")
	l.add_theme_font_size_override("font_size",15 if l.text.length()>6 else 17)


func refresh():
	var w = host.sim
	var cid = host.focus
	var f = host.frame
	var c = f.nations[cid]
	if page==3: _abilities(w.basis,c)
	var site = w.capital_site(cid)
	var waiting = c.has("awaiting")
	var fallen = c.has("fell")
	var role = "预定首都" if waiting else ("故都" if fallen else "首都")
	var capital = host.map.observed.place_name(site)
	if identity != [w.get_instance_id(),cid]:
		identity = [w.get_instance_id(),cid]
		select(0)
		seal.material = host.cards[cid][0].material
		seal.texture = host.map.seals[cid]
		title.text = c.name
		title.tooltip_text = title.text
		title.mouse_filter = MOUSE_FILTER_PASS
		title.add_theme_font_size_override("font_size",23 if c.name.length()>10 else 27)
		host.policy.text = w.basis.policy_summary(w.cfg.policies[cid])
		_load_cover()
	date.text = host.calendar.date(w.turn if w.hand and host.past<0 else f.round)
	date.reset_size()
	host.counts.text = "待建国" if waiting else ("已灭国" if fallen else "%d 人" % c.pop)
	host.counts.tooltip_text = ""
	if fallen:
		host.counts.tooltip_text = host.calendar.date(c.fell)+"灭国，人口 0 人"
		date.text = host.calendar.date(c.fell)+"灭国"
		date.reset_size()
	elif f.has("tiles") and not waiting:
		var people = []
		for sid in c.people:
			people.append("%s %d" % [w.local_state.species[sid].name,c.people[sid]])
		host.counts.tooltip_text = "全国居民　"+"、".join(people)
	values["领地"].text = "%d 区" % c.land.size()
	values["行动力"].text = "—" if waiting else "%d 点" % (c.moves if fallen else c.ap)
	var metrics = {"粮食":c.food,"矿产":c.ore,"驼兽":c.beast,"成长点":c.points}
	for key in metrics: _value(key,metrics[key])
	var more = []
	if not w.basis.standard: more.append("研究 "+host.C.num(c.research))
	for id in w.basis.ordered(): more.append(w.basis.skills[id].name+" "+host.C.num(w.basis.level(c,id)))
	for key in c.get("goods",{}): more.append(w.basis.product_labels.get(key,key)+" "+host.C.num(c.goods[key]))
	extras.visible = not more.is_empty()
	extras.text = "　　".join(more)
	host.info.text = ""
	host.info.tooltip_text = ""
	if waiting: host.info.text = "等待存续规律触发建国"
	elif fallen: host.info.text = "末年记录"
	elif w.world_setup.has("action_rules"):
		var budget = c.balance.get("actions",{"sites":[],"base":c.ap,"bonus":0,"limit":c.ap})
		var rules = w.world_setup.action_rules
		host.info.text = w.Actions.progress(budget,rules)
		host.info.tooltip_text = w.Actions.explain(budget,rules,host.map.observed)
		if rules.version!=2: host.info.text = ("次年" if f.round else "首年")+"额度 %d + %d　" % [budget.base,budget.bonus]+host.info.text
	_sectors(w.production)
	for i in work.size():
		var caption = w.production.names[i]
		if w.production.standard: caption = caption.left(1)
		work[i].text = (caption+" %d%%"%c.shares[i]) if caption.length()<=5 else ("%d%%  "%c.shares[i])+caption
		var bar = strip.get_child(i)
		bar.visible = c.shares[i]>0
		bar.size_flags_stretch_ratio = maxf(1,c.shares[i])
	var action = "查看建国计划" if waiting else ("查看灭国当年的产业收支" if fallen else "查看产业")
	host.sector_button.tooltip_text = w.production.describe(c.shares)+"\n"+action+"　·　累计研究 %s，农业改良 %d 级" % [host.C.num(c.research),c.level]
	host.trend.show_until(w,f.round,cid,host.map.palette)
	values["初始"].visible = f.round==0
	history_button.disabled = waiting
	tabs[1].text = role
	place.text = capital+"　·　"+host.map.observed.land[site]
	place.tooltip_text = place.text
	place.mouse_filter = MOUSE_FILTER_PASS
	local_grid.visible = f.has("tiles")
	if f.has("tiles"):
		var t = f.tiles[site]
		_value("存粮",t.food)
		_value("物料",t.materials)
		_value("地力",t.land_state.soil)
		_value("开垦",t.land_state.cleared)
		_value("道路",t.land_state.road)
		_value("收粮",t.harvest)
		_residents(t,f,site)
	else:
		residents.text = host._region_note(site)
	var pack = w.races[cid]
	var story = role+"　"+place.text+"\n\n"+pack.get("story",pack.flavor)
	for profile in w.Packs.Residents.profiles(pack).values():
		story += "\n\n建国种族　"+w.Packs.Species.summary(profile)
		if profile.description: story += "\n"+profile.description
	if story!=host.bio.text:
		host.bio.text = story
		host.bio.scroll_to_line(0)
