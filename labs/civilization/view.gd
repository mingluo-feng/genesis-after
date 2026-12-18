extends ColorRect
## 唯一游戏场景。查看地块和切换图层均不结算。
const World = preload("res://simulation/core/world.gd")
const Crests = preload("res://game/ui/crest_library.gd")
const Files = preload("res://game/game_files.gd")
const INK = Color("edf2e9")
const MUTED = Color("a6bcb9")
const GOLD = Color("f5cf8f")
const MINT = Color("94dfc5")
const DARK = Color("0e2028")
const PANEL = Color("192f38")
const RED = Color("ffad90")
const FOCUS = ["tech","rule","culture","housing",""]
const GOALS = ["科技","统治","文化","营建","暂停投入"]
const MODES = ["点数制","活动制"]
const VARIANTS = ["二刺猿单族","二刺猿统治 · 兽人受奴役"]
var seals = {}
var quit_dialog = ConfirmationDialog.new()
var serif = SystemFont.new()
var state = {}
var last = {}
var opening = {}
var census = {}
var catalog
var selected = "1-1"
var nation = ""
var cells = {}
var countries = {}
var metrics = []
var title
var stamp
var layer
var crest
var name_plate
var population
var levels
var skills
var location
var local_stats
var people
var context
var focus
var works
var status
var setup
var seed_input
var mode
var variant
var enabled = {}
var error_label
var next
var decade
var fresh
var remaining = 0


func _place(parent,node,x,y,w,h):
	parent.add_child(node)
	node.position = Vector2(x,y)
	node.size = Vector2(w,h)
	return node


func _box(bg, radius=9, edge=Color.TRANSPARENT, width=0):
	var style = StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	style.border_color = edge
	style.set_border_width_all(width)
	return style


func _panel(parent,x,y,w,h,bg=PANEL):
	var p = _place(parent,Panel.new(),x,y,w,h)
	p.add_theme_stylebox_override("panel",_box(bg,14))
	return p


func _label(parent,text,x,y,w,h,px=18,tint=INK):
	var label = _place(parent,Label.new(),x,y,w,h)
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",tint)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.text = text
	return label


func _style(button,accent=false):
	var base = MINT if accent else Color("29454e")
	for key in ["normal","hover","pressed","disabled"]:
		var shade = base.lightened(.12) if key == "hover" else (base if key == "normal" else base.darkened(.22))
		button.add_theme_stylebox_override(key,_box(shade))
		button.add_theme_color_override("font_color" if key == "normal" else "font_"+key+"_color",DARK if accent else INK)
	button.add_theme_font_size_override("font_size",18)
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND


func _button(parent,text,x,y,w,h,action,accent=false):
	var b = _place(parent,Button.new(),x,y,w,h)
	b.text = text
	_style(b,accent)
	b.pressed.connect(action)
	return b


func _select(parent,items,x,y,w):
	var b = _place(parent,OptionButton.new(),x,y,w,42)
	for item in items:
		b.add_item(item)
	_style(b)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	return b


func _ready():
	get_window().min_size = Vector2i(980,640)
	theme = Theme.new()
	theme.default_font = SystemFont.new()
	theme.default_font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","SimHei","Noto Sans CJK SC"])
	theme.default_font_size = 16
	serif.font_names = PackedStringArray(["SimSun","Songti SC","Noto Serif CJK SC","STSong"])
	get_window().size_changed.connect(_update_font_sampling)
	_update_font_sampling()
	get_tree().auto_accept_quit = false
	add_child(quit_dialog)
	quit_dialog.title = "退出游戏"
	quit_dialog.dialog_text = "当前进度不会保存。确定退出游戏？"
	quit_dialog.ok_button_text = "退出"
	quit_dialog.cancel_button_text = "继续游戏"
	quit_dialog.confirmed.connect(get_tree().quit)
	color = DARK
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var page = Control.new()
	add_child(page)
	page.set_anchors_preset(PRESET_CENTER)
	page.offset_left = -720
	page.offset_right = 720
	page.offset_top = -450
	page.offset_bottom = 450
	catalog = JSON.parse_string(FileAccess.get_file_as_string(World.Founding.TERRAIN_FILE))
	title = _label(page,"文明实验",44,24,222,60,39)
	title.add_theme_font_override("font",serif)
	stamp = _label(page,"",254,34,830,46,19,GOLD)
	fresh = _button(page,"新建实验",1117,32,128,46,_configure)
	_button(page,"退出游戏",1260,32,135,46,_ask_quit)
	var bar = _panel(page,44,102,1352,100)
	var i = 0
	for text in ["世界人口","现有存粮","本年收获","本年需粮","调运后缺粮","迁移人次"]:
		_label(bar,text,25+i*224,10,205,30,17,MUTED)
		metrics.append(_label(bar,"",24+i*224,37,205,53,32))
		i += 1
	_label(page,"五国疆域",46,221,170,50,25)
	_label(page,"色条表示归属，数字表示当地人口",200,224,537,44,17,MUTED)
	layer = _select(page,["地形","国家","粮食余缺"],737,225,188)
	layer.item_selected.connect(func(_i): _refresh())
	for y in World.Founding.HEIGHT:
		for x in World.Founding.WIDTH:
			var id = "%d-%d" % [x,y]
			var cell = _button(page,"",45+x*111,285+y*88,104,81,_choose.bind(id))
			cell.add_theme_font_size_override("font_size",19)
			cells[id] = cell
	for cid in ["tuomatou","leviathan","chong","mingmingming","niciyuan"]:
		var b = _button(page,"",45+countries.size()*178,742,169,60,_country.bind(cid))
		b.add_theme_font_size_override("font_size",16)
		countries[cid] = b
	var card = _panel(page,954,224,442,578)
	crest = _place(card,TextureRect.new(),20,18,68,68)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	name_plate = _label(card,"",104,14,316,41,25)
	population = _label(card,"",105,54,320,30,17,MUTED)
	levels = _label(card,"",23,94,405,38,18,GOLD)
	skills = _label(card,"",23,133,397,63,16)
	skills.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_label(card,"成长方针",24,202,180,30,16,MUTED)
	_label(card,"工程方针",230,202,180,30,16,MUTED)
	focus = _select(card,GOALS,22,238,188)
	works = _select(card,["养地优先","道路优先"],228,238,190)
	focus.item_selected.connect(func(index): _policy("focus",FOCUS[index]))
	works.item_selected.connect(func(index): _policy("priority",["farm","road"][index]))
	_panel(card,23,303,395,1,Color("42606a"))
	location = _label(card,"",23,317,400,42,22,MINT)
	local_stats = _label(card,"",23,365,399,62,17)
	people = _label(card,"",23,437,399,60,17,GOLD)
	people.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	context = _label(card,"",23,502,399,60,16,MUTED)
	context.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	status = _label(page,"",45,823,980,50,18,MUTED)
	decade = _button(page,"推进十年",1044,822,166,52,_ten)
	next = _button(page,"推进一年",1227,822,169,52,_advance.bind(1),true)
	_build_setup()
	_new_game()
	set_process(false)


func _build_setup():
	setup = ColorRect.new()
	add_child(setup)
	setup.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	setup.color = Color("07141de6")
	var p = _panel(setup,0,0,680,506)
	p.set_anchors_preset(PRESET_CENTER)
	p.position = (size - p.size) / 2
	_label(p,"新建文明实验",34,20,520,52,30)
	_label(p,"五国共 1,800 人。创建后将替换当前世界，原进度无法恢复。",35,84,620,34,17,MUTED)
	_label(p,"地图种子",36,140,155,42)
	seed_input = _place(p,LineEdit.new(),200,140,432,42)
	seed_input.text = "20261215"
	seed_input.max_length = 9
	_label(p,"国家成长",36,202,155,42)
	mode = _select(p,MODES,200,202,432)
	_label(p,"二刺螈仌",36,264,155,42)
	variant = _select(p,VARIANTS,200,264,432)
	var i = 0
	for id in catalog:
		var check = _place(p,CheckBox.new(),34+122*i,328,117,46)
		check.text = catalog[id].name
		check.button_pressed = true
		enabled[id] = check
		i += 1
	error_label = _label(p,"",35,378,610,36,17,RED)
	_button(p,"取消",318,428,138,48,_cancel_setup)
	_button(p,"创建世界",474,428,161,48,_new_game,true)
	setup.hide()


func _configure():
	setup.show()
	error_label.text = ""
	seed_input.grab_focus()


func _new_game():
	if not seed_input.text.is_valid_int():
		error_label.text = "请输入整数地图种子"
		return
	var result = World.create({"seed":int(seed_input.text),"mode":["points","activity"][mode.selected],
		"variant":["single","ruling"][variant.selected],"enabled":enabled.keys().filter(func(id):return enabled[id].button_pressed)})
	if not result.ok:
		error_label.text = result.error
		setup.show()
		return
	state = result.state
	if seals.is_empty():
		for id in state.countries:
			var image = Image.new()
			var svg = Files.artwork("data/races/"+id+"/crest.svg")
			if image.load_svg_from_string(FileAccess.get_file_as_string(svg),Crests.SIZE/96.0) == OK:
				seals[id] = Crests.compose(image,state.countries[id].color)
	opening = World.Growth.prepare(state,{"mode":state.experiment.mode}).tiles
	last = {}
	selected = "1-1"
	setup.hide()
	_refresh()


func _choose(id):
	selected = id
	_refresh()


func _country(cid):
	if not census.countries[cid].tiles.is_empty():
		_choose(census.countries[cid].tiles[0])


func _policy(field,value):
	if nation and remaining == 0:
		state.experiment[field][nation] = value
		status.text = state.countries[nation].name + "的方针将在下一次结算时生效。"


func _ten():
	if remaining:
		_advance(0)
	else:
		_advance(10)


func _advance(n):
	remaining = n
	set_process(n > 0)
	next.disabled = n > 0
	fresh.disabled = n > 0
	decade.text = "停止推进" if n > 0 else "推进十年"
	focus.disabled = n > 0 or not nation
	works.disabled = focus.disabled


func _process(_delta):
	if remaining <= 0:
		return
	var result = World.run(state)
	if not result.ok:
		_advance(0)
		status.text = "本年未提交  ·  %s  ·  %s" % [result.stage,result.error]
		return
	last = result
	state = result.state
	_advance(remaining-1)
	_refresh()


func _update_font_sampling():
	theme.default_font.oversampling = 2.0 if get_viewport().get_oversampling() < 2.0 else 0.0
	serif.oversampling = theme.default_font.oversampling


func _cancel_setup():
	if state.is_empty():
		_ask_quit()
	else:
		setup.hide()


func _ask_quit():
	_advance(0)
	quit_dialog.popup_centered(Vector2i(390,150))


func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		_ask_quit()


func _unhandled_key_input(event):
	if event.is_action_pressed("ui_cancel"):
		if setup.visible:
			_cancel_setup()
		elif remaining:
			_advance(0)
		else:
			_ask_quit()


func _mix(composition):
	var pieces = []
	for sid in composition:
		if composition[sid] > 0:
			pieces.append("%s %d" % [state.species[sid].name,composition[sid]])
	return "   ".join(pieces)


func _refresh():
	census = World.Population.census(state)
	var data = state.experiment
	var year = "建国之初" if last.is_empty() else "第 %d 年末" % last.year
	stamp.text = "%s     /     %s     /     %s     /     种子 %d" % [year,MODES[int(data.mode=="activity")],VARIANTS[int(data.variant=="ruling")],state.seed]
	var food = 0
	for id in cells:
		var tile = state.tiles[id]
		food += int(tile.food)
		var tint = Color(state.countries[tile.owner].color) if tile.owner else MUTED
		var b = cells[id]
		var land = catalog[tile.land_template]
		var bg = Color(land.color).darkened(.55)
		var heading = land.name
		if layer.selected == 1:
			bg = tint.darkened(.56)
			heading = state.countries[tile.owner].name.left(3) if tile.owner else "无主地"
		elif layer.selected == 2:
			var gap = 0 if last.is_empty() else last.tiles[id].economy.shortage
			bg = Color("773e37") if gap else Color("215349")
			heading = "缺 %d" % gap if gap else "余 %d" % tile.food
		b.text = "%s\n%d" % [heading,census.tiles[id].total]
		b.tooltip_text = "%s    %s    %s\n%s" % [id,land.name,state.countries[tile.owner].name if tile.owner else "无主地",_mix(tile.people)]
		var style = _box(bg,7,INK if id == selected else tint,3 if id == selected else 0)
		style.border_width_top = 5
		b.add_theme_stylebox_override("normal",style)
		b.add_theme_stylebox_override("hover",_box(bg.lightened(.12),7,INK,2))
	var values = [census.world.total,food,"—","—","—","—"]
	if not last.is_empty():
		values = [census.world.total,food,last.world.harvest,last.world.need,last.world.shortage,last.world.migrants]
	for i in values.size():
		metrics[i].text = str(values[i])
	metrics[4].add_theme_color_override("font_color",RED if not last.is_empty() and last.world.shortage else INK)
	nation = state.tiles[selected].owner
	for cid in countries:
		var info = state.countries[cid]
		var b = countries[cid]
		var tint = Color(info.color)
		b.disabled = info.has("fallen_year")
		b.text = info.name + "\n" + ("已灭亡" if b.disabled else "%d 人" % census.countries[cid].total)
		b.tooltip_text = _mix(census.countries[cid].people)
		b.add_theme_stylebox_override("normal",_box(tint.darkened(.73),9,tint,2 if nation==cid else 0))
		b.add_theme_color_override("font_color",tint)
	_detail()
	status.text = "选择地块查看居民与生产。实验进度保留到关闭游戏。"
	if not last.is_empty():
		status.text = "出生 %d 人    死亡 %d 人    流民 %d 人    国内调入 %d 粮    途中损耗 %d 粮    消耗物料 %d" % [
			last.world.births,last.world.deaths,last.world.displaced,last.world.received,last.world.loss,last.world.materials_used]


func _detail():
	var tile = state.tiles[selected]
	var terrain = catalog[tile.land_template].name
	focus.disabled = not nation or remaining > 0
	works.disabled = focus.disabled
	crest.texture = seals.get(nation)
	if nation:
		var country = state.countries[nation]
		var count = census.countries[nation]
		name_plate.text = country.name
		population.text = "%d 人   ·   %d 地块   ·   行动力 %d" % [count.total,count.tiles.size(),country.ap]
		population.tooltip_text = _mix(count.people)
		levels.text = "科技 %d     统治 %d     文化 %d     营建 %d" % [country.tech,country.rule,country.culture,country.housing]
		levels.tooltip_text = "投入在下一年生效。行动力固定。"
		if state.has("growth"):
			var account = state.growth.accounts[nation]
			var detail = "储备 %d 点" % account.points
			if state.growth.mode == "activity":
				var xp = account.xp
				detail = "经验（每 6 点升级）    科技 %d    统治 %d    文化 %d    营建 %d" % [xp.get("tech",0),xp.get("rule",0),xp.get("culture",0),xp.get("housing",0)]
			levels.tooltip_text += "\n%s    研究 %d" % [detail,account.research]
		var names = []
		for item in country.growth_skills:
			if item.get("effect") != "narrative":
				names.append(item.name)
		skills.text = "  ·  ".join(names)
		skills.tooltip_text = skills.text
		focus.select(FOCUS.find(state.experiment.focus[nation]))
		works.select(int(state.experiment.priority[nation]=="road"))
	else:
		name_plate.text = "无主地"
		population.text = "流民暂居" if tile.has("displaced") else "暂无归属"
		levels.text = ""
		levels.tooltip_text = ""
		skills.text = ""
		skills.tooltip_text = ""
		population.tooltip_text = ""
		focus.select(-1)
		works.select(-1)
	var soil = tile.get("land_state",{})
	location.text = "%s   /   %s     ·     %d 人" % [terrain,selected,census.tiles[selected].total]
	local_stats.text = "地力 %d     道路 %d     物料 %d     存粮 %d" % [soil.get("soil",100),soil.get("road",0),tile.materials,tile.food]
	local_stats.tooltip_text = "产粮上限 %d 粮／年    满地力基础产出率 %d%%\n每人每年基础需粮 1，混居口粮合计后向上取整。" % [tile.land.food_capacity,tile.land.yield_percent]
	people.text = _mix(tile.people) if census.tiles[selected].total else "暂无居民"
	var traits = []
	for sid in tile.people:
		if tile.people[sid] > 0:
			var list = state.species[sid].growth_skills.map(func(s):return s.name)
			traits.append(state.species[sid].name + "   " + "、".join(list))
	people.tooltip_text = "\n".join(traits)
	if last.is_empty():
		var site = opening[selected]
		local_stats.text += "\n承载 %d 人     需粮 %d     产粮上限 %d" % [site.capacity,site.food_need,tile.land.food_capacity]
		context.text = "每人每年基础需粮 1，种族技能可改变消耗。悬停居民可查看技能。"
	else:
		var row = last.tiles[selected].economy
		local_stats.text += "\n收获 %d     需粮 %d     调入 %d     调出 %d" % [row.harvest,row.need,row.received,row.sent]
		context.text = "年初 %d 人    承载 %d 人    缺粮 %d\n工程 %d 人    成长 %d 人    农业 %d 人" % [
			row.pop_before,last.tiles[selected].growth.capacity,row.shortage,row.development.workers,
			row.production.get("reserved_workers",0),row.development.farmers]
