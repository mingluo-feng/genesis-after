extends Control

const ObserverStyle = preload("res://game/ui/observer_style.gd")
const C = preload("res://game/history/chronicle.gd")
const Simulation = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Atlas = preload("res://game/ui/atlas.gd")

var sim = Simulation.new()
var calendar = Records.Calendar.new()
var colors = sim.cfg.theme
var map = Atlas.new()
var trend = preload("res://game/ui/trend.gd").new()
var timer = Timer.new()
var frame = {}
var focus = ""
var selected = ""
var past = -1
var law_viewer
var evolution_panel
var dirty = false
var rate = 1
var pause_year = 0
var date_label
var mode_label
var play
var advance
var rates = {}
var zoom_label
var previous_year
var next_year
var viewed_year
var slider
var latest
var branch_button
var branch_prompt
var branch_note
var inherit_rolls
var reroll
var original_slot = ""
var country_panel = preload("res://game/ui/country_panel.gd").new()
var info
var overview
var article
var report_tools
var archive_button
var highlights_button
var comparison_button
var report_seal
var citations = RegEx.create_from_string("〔([0-9]+[.][0-9]+)〕|← ([0-9]+[.][0-9]+)")
var global_news
var national
var book_button
var book
var status
var policy
var counts
var cards = {}
var country_list
var dialog
var load_list
var load_collect
var saved_collection = preload("res://game/world/world_collection.gd").new()
var legend
var terrain_tools = preload("res://map/layers.gd").new()
var reset_prompt
var local_news := false
var bio
var save_button
var trial
var sectors
var sector_button
var game_view
var menu = preload("res://game/ui/main_menu.gd").new()
var home_button
var console_panel = preload("res://game/ui/turn_panel.gd").new()
var load_seat = ""
var load_original = ""
var load_pending = false
var load_choices = {}
var load_names = {}
var load_production
var load_roster
var load_scroll
var load_reset
var load_banner
var load_nation
var load_place
var load_hint
var load_time
var load_details
var load_headers
var load_sort_key = "order"
var load_descending = true
const SavedCountry = preload("res://game/world/saved_country.gd")
var take_prompt = ConfirmationDialog.new()
var take_target = {}
var take_entry
var take_branch = CheckBox.new()


func _ready():
	var font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","SimHei","Noto Sans CJK SC"])
	theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = 16
	get_window().size_changed.connect(_update_font_sampling)
	_update_font_sampling()
	get_window().min_size = Vector2i(980,640)
	timer.timeout.connect(_step)
	add_child(timer)
	_build()
	_set_speed(1)
	var args = OS.get_cmdline_user_args()
	add_child(menu)
	menu.build(self)
	saved_collection.build(menu)
	console_panel.build(self)
	if OS.has_feature("editor") and "--history-demo" in args:
		_history_demo()
	elif "--supply-trial" in args:
		var trial = preload("res://game/world/supply_trial.gd").create()
		if trial: _install(trial)
		else:
			_home()
			_message("供需试验开局失败，请检查渔港地图与托码头定义。")
	elif "--demo" in args:
		var demo = menu.settings.demo_world("t152")
		if demo:
			for i in 18: demo.step()
			_install(demo)
		else:
			_home()
			_message("演示局开局失败，请检查默认地图和国家名单。")
	else:
		_home()


func _update_font_sampling():
	# 小窗口也保留汉字细笔画的采样精度，大窗口沿用更高的视口采样率。
	theme.default_font.oversampling = 2.0 if get_viewport().get_oversampling() < 2.0 else 0.0
	menu.serif.oversampling = theme.default_font.oversampling


func _history_demo():
	var demo = sim.catalog.history_demo
	sim = Simulation.new()
	sim.start_history_demo()
	for i in int(demo.years):
		sim.step()
	_install(sim)
	_select(demo.country)
	_open_book()
	for era in book.eras:
		if era.kind == "zero":
			book.show_era(era.start)
			break


func _style(bg, edge, margin=0, radius=6):
	var s = StyleBoxFlat.new()
	s.bg_color = Color(bg)
	s.border_color = Color(edge)
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin
	s.content_margin_bottom = margin
	return s


func _box(parent, vertical=false, fill=false, gap=8):
	var box = VBoxContainer.new() if vertical else HBoxContainer.new()
	box.add_theme_constant_override("separation",gap)
	parent.add_child(box)
	if fill:
		box.size_flags_horizontal = SIZE_EXPAND_FILL
		box.size_flags_vertical = SIZE_EXPAND_FILL
	return box


func _panel(parent, padding=15):
	var p = PanelContainer.new()
	p.add_theme_stylebox_override("panel",_style(colors.ink2,colors.line,padding,9))
	parent.add_child(p)
	return p


func _label(parent, text, px=16, color="text", expand=false):
	var l = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",Color(colors[color]))
	if expand:
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		l.clip_text = true
	parent.add_child(l)
	return l


func _paint_button(b, active=false):
	b.add_theme_stylebox_override("normal",_style(colors.gold if active else colors.ink3,colors.gold if active else colors.line,7))
	b.add_theme_color_override("font_color",Color(colors.ink if active else colors.text))
	b.add_theme_stylebox_override("hover",_style(colors.ink3,colors.gold,7))
	b.add_theme_color_override("font_hover_color",Color(colors.gold))
	b.add_theme_stylebox_override("disabled",_style(colors.ink2,colors.line_soft,7))
	b.add_theme_color_override("font_disabled_color",Color(colors.text_dim))


func _btn(parent, title, fn, width=0):
	var b = Button.new()
	b.text = title
	b.custom_minimum_size = Vector2(width,37)
	b.focus_mode = Control.FOCUS_NONE
	_paint_button(b)
	b.pressed.connect(fn)
	parent.add_child(b)
	return b


func _build():
	game_view = preload("res://game/ui/observer_hud.gd").new()
	add_child(game_view)
	game_view.build(self)
	game_view.add_child(console_panel)
	map.picked.connect(_pick)
	map.inspected.connect(_inspect)
	map.magnification.connect(func(value): zoom_label.text = "%d%%" % roundi(value*100))
	game_view.details.add_child(country_panel)
	country_panel.build(self)
	_build_reports()
	_build_branch_prompt()
	_build_dialogs()


func _build_dialogs():
	dialog = ConfirmationDialog.new()
	dialog.title = "读取存档"
	dialog.ok_button_text = "读取"
	dialog.cancel_button_text = "取消"
	add_child(dialog)
	var veil = ColorRect.new()
	veil.color = Color("001019ab")
	veil.hide()
	add_child(veil)
	veil.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	veil.z_index = 50
	dialog.visibility_changed.connect(func(): veil.visible = dialog.visible)
	ObserverStyle.dialog(dialog,18)
	var confirm = dialog.get_ok_button()
	confirm.custom_minimum_size = Vector2(150,40)
	confirm.add_theme_stylebox_override("normal",ObserverStyle.surface(ObserverStyle.MINT,7,8))
	confirm.add_theme_color_override("font_color",Color("04232a"))
	confirm.add_theme_color_override("font_focus_color",Color("04232a"))
	confirm.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	for state in ["hover","pressed"]:
		confirm.add_theme_stylebox_override(state,ObserverStyle.surface(Color("95ffe8"),7,8))
		confirm.add_theme_color_override("font_"+state+"_color",Color("04232a"))
	ObserverStyle.button(dialog.get_cancel_button())
	load_list = ItemList.new()
	load_list.custom_minimum_size = Vector2(322,206)
	load_list.size_flags_vertical = SIZE_EXPAND_FILL
	load_list.add_theme_font_size_override("font_size",16)
	load_list.add_theme_constant_override("v_separation",19)
	ObserverStyle.index_list(load_list)
	load_list.item_activated.connect(func(_idx):
		if confirm.disabled: return
		dialog.hide()
		_ask("load"))
	var col = _box(dialog,true,true,15)
	var body = _box(col,false,true,19)
	var left = _box(body,true,true,10)
	var saved_head = _box(left,false,false,8)
	var heading = _label(saved_head,"选择存档",22,"text",true)
	heading.custom_minimum_size.y = 40
	heading.add_theme_font_override("font",menu.serif)
	load_collect = ObserverStyle.action(saved_head,"提取世界与素材",_collect_saved,132,16)
	dialog.add_child(saved_collection)
	ObserverStyle.rule(left)
	left.add_child(load_list)
	load_banner = ObserverStyle.banner(left,128)
	var caption = _box(load_banner,false,false,12)
	caption.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	caption.offset_left = 16
	caption.offset_right = -16
	caption.offset_top = -48
	caption.offset_bottom = -8
	load_nation = _label(caption,"",23,"text",true)
	load_nation.add_theme_font_override("font",menu.serif)
	load_place = _label(caption,"",16,"text")
	for label in [load_nation,load_place]:
		label.add_theme_color_override("font_outline_color",Color("02141dd9"))
		label.add_theme_constant_override("outline_size",4)
	load_details = _label(left,"",15,"text",true)
	load_details.custom_minimum_size.y = 76
	load_details.add_theme_constant_override("line_spacing",5)
	load_details.add_theme_color_override("font_color",ObserverStyle.DIM)
	var line = ObserverStyle.rule(body)
	line.custom_minimum_size.x = 1
	var right = _box(body,true,false,10)
	right.custom_minimum_size.x = 900
	var head = _box(right)
	var load_title = _label(head,"读取后本国",22)
	load_title.add_theme_font_override("font",menu.serif)
	load_time = _label(head,"",17,"text",true)
	load_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	load_time.add_theme_color_override("font_color",ObserverStyle.MINT)
	load_reset = ObserverStyle.action(head,"沿用原档",_select_load_seat.bind(""),98,16,"restore")
	ObserverStyle.rule(right)
	load_headers = SavedCountry.headers(self,right,_sort_load_choices)
	load_scroll = ScrollContainer.new()
	load_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	load_scroll.custom_minimum_size.y = 360
	load_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	load_scroll.follow_focus = true
	ObserverStyle.scroll(load_scroll.get_v_scroll_bar())
	right.add_child(load_scroll)
	load_roster = _box(load_scroll,true,true,5)
	var guide = _label(right,"人口与行动力显示当前值 / 上限。点击列名排序，悬停查看精确库存。",15)
	guide.add_theme_color_override("font_color",ObserverStyle.DIM)
	ObserverStyle.rule(col)
	load_hint = _label(col,"",16,"text",true)
	load_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	load_hint.add_theme_color_override("font_color",ObserverStyle.DIM)
	load_hint.custom_minimum_size.y = 36
	load_list.item_selected.connect(_load_seats)
	add_child(take_prompt)
	take_prompt.title = "接管本国"
	take_prompt.cancel_button_text = "取消"
	take_prompt.confirmed.connect(_take_confirmed)
	ObserverStyle.dialog(take_prompt,20)
	dialog.confirmed.connect(func(): _ask("load"))
	reset_prompt = ConfirmationDialog.new()
	reset_prompt.ok_button_text = "放弃进度"
	reset_prompt.cancel_button_text = "取消"
	add_child(reset_prompt)
	reset_prompt.confirmed.connect(func(): _proceed(reset_prompt.get_meta("next")))


func _build_reports():
	var news = _box(game_view.reports,true,false,14)
	var titles = _box(news,false,false,12)
	global_news = ObserverStyle.action(titles,"世界年报",_edition.bind(false),116,20)
	national = ObserverStyle.action(titles,"单国战报",_edition.bind(true),116,20)
	report_seal = ObserverStyle.seal(titles,39)
	overview = _label(titles,"",18,"text",true)
	overview.add_theme_color_override("font_color",ObserverStyle.TEXT)
	ObserverStyle.action(titles,"",game_view.close,40,21,"close").tooltip_text = "收起战报"
	article = RichTextLabel.new()
	article.size_flags_vertical = SIZE_EXPAND_FILL
	ObserverStyle.reading(article,18)
	article.add_theme_constant_override("table_v_separation",9)
	article.add_theme_constant_override("table_h_separation",24)
	article.meta_clicked.connect(_read_article)
	news.add_child(article)
	report_tools = _box(news)
	report_tools.alignment = BoxContainer.ALIGNMENT_END
	archive_button = ObserverStyle.action(report_tools,"世界通史",_world_tool.bind("archive"),100,16)
	highlights_button = ObserverStyle.action(report_tools,"史事选读",_world_tool.bind("highlights"),100,16)
	comparison_button = ObserverStyle.action(report_tools,"分支对照",_world_tool.bind("branches"),100,16)


func _world_tool(key):
	_ensure_book()
	if not book.visible and not book.matches_map():
		book.prepare()
	match key:
		"archive": book._archive()
		"highlights": book._highlights()
		"branches": book._branches()


func _build_branch_prompt():
	branch_prompt = ConfirmationDialog.new()
	branch_prompt.title = "从此年分支"
	branch_prompt.ok_button_text = "创建并进入分支"
	branch_prompt.cancel_button_text = "取消"
	branch_prompt.add_theme_stylebox_override("panel",_style(colors.ink2,colors.line,20))
	add_child(branch_prompt)
	var options = _box(branch_prompt,true,true,12)
	branch_note = _label(options,"",18,"gold")
	_label(options,"确认后先保存原世界，原有未来可随时读取。新分支需单独保存。")
	options.add_child(HSeparator.new())
	var group = ButtonGroup.new()
	inherit_rolls = CheckBox.new()
	inherit_rolls.button_group = group
	inherit_rolls.text = "沿用骰序　条件相同时，重现原来的发展过程"
	options.add_child(inherit_rolls)
	reroll = CheckBox.new()
	reroll.button_group = group
	reroll.text = "另掷分支　从下一年换用新骰序，结果可能改变"
	options.add_child(reroll)
	options.add_child(HSeparator.new())
	options.add_child(take_branch)
	_paint_button(branch_prompt.get_ok_button(),true)
	branch_prompt.get_ok_button().add_theme_color_override("font_focus_color",Color(colors.ink))
	_paint_button(branch_prompt.get_cancel_button())
	branch_prompt.confirmed.connect(func(): _branch(reroll.button_pressed,take_branch.button_pressed))


func _home():
	game_view.dock.close()
	game_view.close()
	timer.stop()
	game_view.hide()
	menu.open()


func _resume():
	var id = menu.worlds.current_id() if menu.worlds.visible else sim.world_id
	if frame.is_empty() or sim.world_id!=id:
		var slots = Records.slots(id)
		if slots: _ask(_restore.bind(slots.front()))
		return
	menu.hide()
	game_view.show()
	_refresh()


func _message(text):
	if menu.is_visible_in_tree() and menu.worlds.visible:
		menu.worlds.notice.text = text
	elif menu.visible:
		menu.notice.text = text
	else:
		game_view.notify(text)


func _build_countries():
	for child in country_list.get_children():
		country_list.remove_child(child)
		child.queue_free()
	cards.clear()
	game_view.build_roster()
	_scroll_to_country.call_deferred()


func _scroll_to_country():
	if not cards.has(focus): return
	country_list.get_parent().ensure_control_visible(cards[focus][0])


func _install(world,stop_year = 0,preferred = ""):
	game_view.dock.close()
	game_view.close()
	status.hide()
	game_view.hover.hide()
	original_slot = ""
	pause_year = stop_year
	menu.hide()
	game_view.show()
	timer.stop()
	sim = world
	calendar = Records.Calendar.from_creation(world.creation)
	var title = menu.worlds.ids.find_key(sim.world_id)
	if title!=null: menu.worlds.selected = title
	focus = sim.player if sim.player else (preferred if preferred in sim.order else (sim.order[0] if sim.order else ""))
	selected = sim.capital_site(focus) if focus else sim.geography.land.keys().front()
	map.setup(sim)
	map.political = terrain_tools.mask_toggle.button_pressed
	past = -1
	local_news = false
	dirty = false
	_build_countries()
	_refresh()
	game_view.sync_layers()


func _set_speed(factor):
	rate = menu.settings.playback_speed(factor)
	timer.wait_time = 1.0/rate
	if not timer.is_stopped():
		timer.start()
	game_view.speed_button.text = str(rate)+"×"
	game_view.close()
	for speed in rates:
		_paint_button(rates[speed],speed == rate)


func _toggle():
	if past != -1 or sim.hand or not sim.can_advance():
		return
	if timer.is_stopped():
		timer.start()
	else:
		timer.stop()
	_refresh()


func _step():
	if past != -1 or sim.hand or not sim.can_advance():
		return
	sim.step()
	if not sim.can_advance():
		timer.stop()
		game_view.notify("所有国家均已灭亡。可回看历史，或从更早的年份建立分支。")
	elif sim.turn-1 == pause_year:
		timer.stop()
		game_view.notify("已在%s末暂停。点顶部播放键可继续。" % calendar.date(pause_year))
	else:
		var fallen = sim.order.filter(func(cid): return sim.nations[cid].get("fell") == sim.turn-1)
		if fallen:
			var notices = []
			for cid in fallen:
				var reason = sim.annual.get("falls",{}).get(cid,{})
				notices.append(sim.nations[cid].name+("触发「"+reason.law+"」，国家解体" if reason.has("law") else "灭亡"))
			game_view.notify("。".join(notices)+"。")
	dirty = true
	_refresh()


func _browse_year(delta):
	var target = frame.round + delta
	if target >= 0 and target < sim.turn:
		_scrub(target)


func _scrub(index):
	timer.stop()
	if sim.hand and index < 0:
		game_view.dock.close()
		game_view.close()
		focus = sim.player
		selected = sim.capital_site(focus)
	past = -1 if index < 0 or index >= sim.turn-int(sim.hand == null) else int(index)
	_refresh()


func _ask_branch():
	if past < 0:
		return
	branch_note.text = "分支起点　%s　　原世界保留至%s" % [calendar.date(past),calendar.date(sim.turn-1)]
	var id = sim.player if sim.player else focus
	take_branch.visible = not id.is_empty()
	take_branch.text = "" if not id else "从下一年接管"+sim.races[id].name+("（设为本国）" if not sim.player else "")
	take_branch.button_pressed = false
	take_branch.disabled = not id or frame.nations[id].pop <= 0
	inherit_rolls.button_pressed = true
	branch_prompt.popup_centered()


func _branch(reroll=false,take=false):
	if past < 0:
		return
	var cutoff = past
	var stream = Crypto.new().generate_random_bytes(8).hex_encode() if reroll else ""
	var fork = Records.branch(sim,cutoff,stream)
	if take and fork and not fork.take(sim.player if sim.player else focus): fork = null
	if fork == null:
		game_view.notify("无法复原这一年，已保留原世界。")
		return
	var original = Records.store(sim)
	if original.is_empty():
		game_view.notify("原世界未能保存，未开启新分支。")
		return
	var end = sim.turn - 1
	_install(fork,pause_year,focus)
	original_slot = original
	dirty = true
	game_view.notify("原世界已保存至%s。%s后%s。推进后可在世界年报里对照分支。" % [calendar.date(end),calendar.date(cutoff),"换用新骰序" if reroll else "沿用原骰序"])


func _select(cid):
	focus = cid
	_scroll_to_country()
	selected = sim.capital_site(cid)
	if not game_view.dock.mode:
		map.center(selected)
	_refresh()


func _country_clicked(cid):
	if console_panel.visible:
		map.center(sim.capital_site(cid))
		return
	if focus == cid and game_view.opened == game_view.details:
		game_view.close()
		return
	_select(cid)
	if not game_view.dock.mode:
		game_view.reveal(game_view.details)


func _pick(t):
	if map.chart.display.subject and not console_panel.visible:
		map.chart.subject_layer.pin(t)
		game_view.subject_picker.sync(map.chart.subject_layer)
		_inspect(t)
		return
	selected = t
	if console_panel.visible:
		_refresh()
		return
	focus = frame.owners.get(t,focus)
	_scroll_to_country()
	_refresh()
	if not game_view.dock.mode:
		game_view.region.open()
	else:
		_inspect(t)


func _inspect(t):
	game_view.hover.visible = not t.is_empty() and not frame.is_empty() and not game_view.opened
	if map.chart.display.subject and not map.chart.subject_layer.marks.has(t): game_view.hover.hide()
	if game_view.hover.visible:
		var readings = map.chart.ground.readings(t)
		if map.chart.display.subject:
			game_view.hover.text = map.observed.place_name(t)+"\n"+map.chart.subject_layer.describe(t)
		elif readings:
			var owner = frame.nations.get(frame.owners.get(t,""),{}).get("name","")
			game_view.hover.text = map.observed.place_name(t)+"  "+owner+"\n"+"\n".join(readings)
		else:
			game_view.hover.text = _region_note(t)
		game_view.hover.reset_size()


func _region_note(t):
	var kind = map.observed.land[t]
	var industry = "工业" if kind == "山地" else "农业"
	var note = "%s %s  ·  %s容量 %d" % [map.observed.place_name(t),kind,industry,sim.terrain.get(kind,{}).get("cap",0)]
	if frame.has("tiles"):
		var tile = frame.tiles[t]
		var dev = tile.land_state
		note = "%s %s　粮 %d　物料 %d\n地力 %d　开垦 %d　道路 %d　收粮 %d" % [
			map.observed.place_name(t),kind,tile.food,tile.materials,dev.soil,dev.cleared,dev.road,tile.harvest]
	for s in frame.get("wonders",{}).get("instances",{}).values():
		if s.region==t: note += "　"+sim.world_setup.wonders.definitions[s.entity].name
	for c in frame.nations.values():
		if c.get("former_capital") == t:
			return note+" · "+c.name+"故都"
	return note


func _open_sectors():
	game_view.dock.open("industry")


func _read_article(link):
	if local_news:
		if game_view.dock.mode == "book":
			game_view.dock._details()
		else:
			_open_book()
		book._locate(link)
	elif link in sim.order:
		timer.stop()
		local_news = true
		_select(link)


# 地图战报和史书共用编号链接，实际来源仍由封存记录给出。
func _linked(label,text):
	var start = 0
	for m in citations.search_all(text):
		label.add_text(text.substr(start,m.get_start()-start))
		label.push_color(ObserverStyle.MINT)
		label.push_meta(m.get_string(1)+m.get_string(2),RichTextLabel.META_UNDERLINE_ON_HOVER)
		label.add_text(m.get_string())
		label.pop()
		label.pop()
		start = m.get_end()
	label.add_text(text.substr(start))


func _show_news(single):
	if game_view.opened == game_view.reports and local_news == single:
		game_view.close()
		return
	timer.stop()
	local_news = single
	game_view.reveal(game_view.reports)
	_refresh()


func _edition(single):
	local_news = single
	_report()


func _report():
	var n = frame.round
	ObserverStyle.button(global_news,not local_news,true)
	ObserverStyle.button(national,local_news,true)
	report_tools.visible = not local_news
	report_seal.visible = local_news
	report_seal.texture = map.seals[focus]
	article.clear()
	if local_news:
		var edition = C.report(sim,focus,n).split("\n",true,1)
		overview.text = edition[0]
		var paragraphs = edition[1].split("\n")
		for i in paragraphs.size():
			if i: article.add_text("\n")
			var note = paragraphs[i].begins_with("「")
			if note: article.push_color(ObserverStyle.MARGIN_NOTE)
			_linked(article,paragraphs[i])
			if note: article.pop()
	else:
		overview.text = "　"+calendar.date(n)+"　·　点击国名查阅战报"
		if frame.get("annual",{}):
			article.push_color(ObserverStyle.MINT)
			article.add_text(C.Regional.world(frame)+"\n")
			article.pop()
		article.push_table(4)
		article.set_table_column_expand(1,true,1,false)
		for cid in sim.order:
			article.push_cell()
			article.push_color(map.palette[cid])
			article.push_meta(cid,RichTextLabel.META_UNDERLINE_ON_HOVER)
			article.add_text(sim.races[cid].name)
			article.pop()
			article.pop()
			article.pop()
			article.push_cell()
			var nation = frame.nations[cid]
			if nation.has("awaiting"): article.add_text("待建国")
			elif nation.has("fell") and nation.fell<n: article.add_text("已于"+calendar.date(nation.fell)+"灭亡")
			else: article.add_text(C.headline(sim.journal.reports,cid,n))
			article.pop()
			for value in ["人口  %d 人" % nation.pop,"领地  %d 区" % nation.land.size()]:
				article.push_cell()
				article.push_color(ObserverStyle.DIM)
				article.add_text(value)
				article.pop()
				article.pop()
		article.pop()
	overview.tooltip_text = overview.text
	article.scroll_to_line(0)
	if game_view.reports.visible:
		_fit_report.call_deferred()


func _fit_report():
	# 保持下缘与时间轴的距离，短报少遮地图，长报在面板内滚动。
	var panel = game_view.reports
	panel.offset_top = panel.offset_bottom - clampf(article.get_content_height()+(112 if local_news else 166),204,420)


func _refresh():
	var live = past < 0
	var stopped = timer.is_stopped()
	var active = live and sim.hand != null
	if active: focus = sim.player
	frame = sim.snapshot() if active else sim.history[past]
	console_panel.visible = active
	game_view.dock._layout()
	game_view.rail.visible = not active
	game_view.history_line.visible = not active
	game_view.news_button.visible = not active
	mode_label.text = "历史回看  ·  只读" if not live else ("已暂停" if stopped else "演化中")
	mode_label.add_theme_color_override("font_color",Color(colors.text_dim if live else colors.gold))
	play.visible = live
	advance.visible = live
	play.disabled = not live or not sim.can_advance()
	advance.disabled = play.disabled or not stopped
	game_view.update_controls(live,stopped)
	viewed_year.text = calendar.date(frame.round)
	previous_year.disabled = frame.round == 0
	next_year.disabled = live or frame.round == sim.turn-1
	slider.set_block_signals(true)
	slider.max_value = sim.turn-1
	slider.value = frame.round
	slider.set_block_signals(false)
	slider.editable = sim.turn > 1
	latest.text = "已在当下" if live else "回到当下  ·  "+calendar.date(sim.turn-1,true)
	latest.disabled = live
	save_button.visible = live
	save_button.disabled = not live
	save_button.tooltip_text = "回到当下再保存" if not live else "保存当前世界"
	map.frame = frame
	map.selected = selected
	map.focus = focus
	map.refresh_view()
	game_view.sync_metric()
	if game_view.hover.visible: _inspect(map.region_at(map.chart.get_local_mouse_position()))
	if not focus:
		if game_view.opened == game_view.region_card: game_view.region.refresh()
		return
	var id = sim.player if sim.player else focus
	var own = frame.nations[id]
	take_entry.visible = focus == id and not active
	take_entry.text = ("从此年接管" if not live else "接管国家") if sim.player else "设为本国并接管"
	take_entry.disabled = own.pop <= 0
	var take = game_view.take_button
	take.text = "回看历史" if active else ("接管本国" if sim.player else "接管国家")
	take.disabled = not active and own.pop <= 0
	take.tooltip_text = "查看已结算年份" if active else ("本国人口已归零，可回到更早的年份" if take.disabled else "接管"+own.name)
	if sim.player:
		cards[id][0].tooltip_text = "本国 · "+cards[id][0].tooltip_text
	if live and sim.player and not active:
		mode_label.text = "本国  ·  "+own.name+("（已灭亡）" if own.has("fell") else "")
		mode_label.add_theme_color_override("font_color",ObserverStyle.MINT)
		mode_label.show()
	if active:
		play.hide()
		advance.hide()
		game_view.speed_button.hide()
		game_view.divider.hide()
		date_label.text = calendar.date(sim.turn)+"  ·  本国执政"
		date_label.tooltip_text = date_label.text
		console_panel.refresh()
	elif sim.hand:
		latest.text = "返回手操"
	country_panel.refresh()
	if game_view.opened == game_view.region_card: game_view.region.refresh()
	if game_view.reports.visible or local_news:
		_report()


func _labels():
	map.labels = not map.labels
	legend.set_pressed_no_signal(map.labels)
	terrain_tools.sync_name()
	map.refresh_view()


func _save():
	game_view.close()
	timer.stop()
	_refresh()
	var name_saved = Records.store(sim)
	if name_saved == "":
		game_view.notify("保存失败，请检查本机存储空间。")
		return
	dirty = false
	game_view.notify("已保存%s的手操进度。" % calendar.date(sim.turn) if sim.hand else "已保存%s的进度。点右上角齿轮，选择「读取」可继续。" % calendar.date(sim.turn-1))


func _choose(slots=null):
	game_view.close()
	timer.stop()
	if not menu.visible:
		_refresh()
	load_list.clear()
	if slots==null:
		var id = menu.worlds.current_id() if menu.worlds.is_visible_in_tree() else sim.world_id
		slots = Records.slots(id)
	for name_saved in slots:
		var key = Records.slot_key(name_saved)
		var stamp = key.left(10)+"  "+key.substr(11,8).replace("-",":")
		var row = load_list.add_item("%s   ·   %s" % [Records.slot_date(name_saved),stamp])
		load_list.set_item_metadata(row,name_saved)
		load_list.set_item_tooltip(row,name_saved)
	if load_list.item_count == 0:
		_message("还没有存档。进入世界后，点击「保存」即可记录进度。")
		return
	load_list.select(0)
	_load_seats(0)
	dialog.popup_centered()


func _ask(what):
	timer.stop()
	if not dirty:
		_proceed(what)
		return
	_refresh()
	reset_prompt.title = "当前进度未保存"
	reset_prompt.dialog_text = "放弃未保存的进度并继续吗？"
	reset_prompt.set_meta("next",what)
	reset_prompt.popup_centered()


func _proceed(what):
	if what is Callable:
		what.call()
	elif what == "new":
		var world = menu.settings.new_world()
		if not world:
			menu.settings.hint.text = "无法开局，请检查参演国家和地图设定。"
			return
		var plan = menu.settings.applied
		terrain_tools.begin_session(menu.settings.layers.snapshot(),menu.settings.layers.local_views)
		_set_speed(plan.speed)
		_install(world,plan.pause)
	elif what == "load" and load_list.is_anything_selected():
		_restore(load_list.get_item_metadata(load_list.get_selected_items()[0]),load_seat)


func _restore(slot,seat=""):
	var restored = Records.restore(slot)
	if restored:
		var changed = seat and seat != restored.player
		if changed and not restored.change_player(seat): return
		terrain_tools.restore_plan(restored.creation.get("data",{}))
		_install(restored)
		dirty = changed
		game_view.notify("已恢复%s的手操进度。" % calendar.date(sim.turn) if sim.hand else "已恢复至%s。点顶部播放键继续。" % calendar.date(sim.turn-1))
	else:
		_message("读取失败，记录已损坏或版本不兼容。请从「读取存档」中选择其他记录。")


func _ensure_book():
	if not book:
		book = preload("res://game/history/ui/book_panel.gd").new()
		add_child(book)
		book.hide()
		book.build(self)
		book.hidden.connect(game_view.dock.reader.resume_reading)


func _open_book():
	game_view.close()
	timer.stop()
	_refresh()
	_ensure_book()
	book.open()
	get_viewport().gui_release_focus()


func _open_trial():
	game_view.close()
	timer.stop()
	_refresh()
	if not trial:
		trial = preload("res://game/ui/economy_panel.gd").new()
		add_child(trial)
		trial.build(self)
	trial.show()
	get_viewport().gui_release_focus()


func _open_evolution():
	if not sim.local_state: return
	if not timer.is_stopped(): _toggle()
	game_view.close()
	if not evolution_panel:
		evolution_panel = preload("res://game/ui/evolution/live_panel.gd").new()
		add_child(evolution_panel)
		evolution_panel.applied.connect(func():
			dirty = true
			_refresh())
	evolution_panel.open(sim,past,selected,focus)


func _open_laws():
	if not frame.has("surface"): return
	if not timer.is_stopped(): _toggle()
	game_view.close()
	if not law_viewer:
		law_viewer = preload("res://game/ui/tile_laws/live_view.gd").new()
		add_child(law_viewer)
	law_viewer.open_history(sim,frame.round,selected)


func _unhandled_key_input(event):
	if not event.pressed or event.echo:
		return
	if evolution_panel and evolution_panel.visible:
		if event.keycode == KEY_ESCAPE: evolution_panel.hide()
		return
	if law_viewer and law_viewer.visible:
		if event.keycode == KEY_ESCAPE: law_viewer.go_back()
		return
	if menu.visible:
		if event.keycode == KEY_ESCAPE:
			menu.back()
		return
	if book and book.visible:
		if event.keycode == KEY_ESCAPE:
			book.back()
		return
	if trial and trial.visible:
		if event.keycode == KEY_ESCAPE:
			trial.hide()
		return
	if console_panel.visible and event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_SPACE]: return
	match event.keycode:
		KEY_SPACE: _toggle()
		KEY_LEFT: _browse_year(-1)
		KEY_RIGHT:
			if past >= 0:
				_browse_year(1)
			elif timer.is_stopped():
				_step()
		KEY_HOME: map.reset()
		KEY_ESCAPE:
			if game_view.opened:
				game_view.close()
			elif game_view.dock.mode:
				game_view.dock.close()
			elif past >= 0:
				_scrub(-1)
			else:
				_home()


func _collect_saved():
	if not load_list.is_anything_selected(): return
	var data = Records.read_slot(load_list.get_item_metadata(load_list.get_selected_items()[0]))
	if data: saved_collection.from_save(data)
	else: load_hint.text = "存档损坏或版本不兼容。"


func _load_seats(index):
	load_collect.disabled = true
	for child in load_roster.get_children():
		load_roster.remove_child(child)
		child.queue_free()
	load_choices.clear()
	load_names = {}
	load_pending = false
	load_original = ""
	load_time.text = ""
	load_place.text = ""
	load_sort_key = "order"
	_select_load_seat("")
	_sort_load_choices("order")
	dialog.get_ok_button().disabled = true
	var data = Records.read_slot(load_list.get_item_metadata(index))
	if not data or not data.get("civilizations") is Dictionary:
		load_hint.text = "存档损坏或版本不兼容。"
		return
	var values = data.preview
	load_pending = values.pending
	var saved_calendar = Records.Calendar.from_creation(data.get("creation",{}))
	var when = saved_calendar.date(values.year)
	var stamp = load_list.get_item_text(index).get_slice("   ·   ",1)
	load_list.set_item_text(index,when+("手操中" if load_pending else "")+"   ·   "+stamp)
	load_time.text = when+("  ·  手操中，尚未结算" if load_pending else ("末" if values.year else ""))
	var setup = data.get("world_setup")
	load_production = Simulation.Production.new(setup.get("production",Simulation.Production.defaults()))
	var model = Simulation.WorldBasis.new(setup.get("basis",Simulation.WorldBasis.defaults()))
	var ids = model.ordered()
	for i in 3:
		var column = SavedCountry.SKILL_COLUMNS[i]
		var button = load_headers[column]
		button.visible = i<ids.size()
		if button.visible:
			button.text = model.skills[ids[i]].name
			button.set_meta("caption",button.text)
			button.tooltip_text = button.text+"，点击排序。悬停国家可查看全部能力。"
	if setup is Dictionary and setup.get("regions") is Dictionary and setup.regions.get("locations") is Array:
		if setup.regions.get("place_names") is Dictionary: load_names = setup.regions.place_names
		load_place.text = "%d 国  /  %d 区" % [data.order.size(),setup.regions.locations.size()]
	var templates = menu.originals.keys()
	for id in data.order:
		var pack = data.civilizations.get(id)
		if not id is String or Simulation.Packs.problem(pack,templates): continue
		var saved = id == data.get("player","")
		if saved: load_original = id
		var choice = SavedCountry.new()
		load_roster.add_child(choice)
		choice.build(self,id,pack,_select_load_seat,saved)
		choice.fill(self,values.countries[id],model)
		load_choices[id] = choice
	load_scroll.scroll_vertical = 0
	_select_load_seat("")
	var free = data.order.is_empty() and setup is Dictionary and setup.has("wonders")
	if free: load_hint.text = "自由观察　·　实体与地表"
	dialog.get_ok_button().disabled = load_choices.is_empty() and not free
	load_collect.disabled = dialog.get_ok_button().disabled


func _sort_load_choices(key):
	load_descending = not load_descending if key == load_sort_key else true
	load_sort_key = key
	var sorted = load_choices.values()
	if key != "order":
		var positions = {}
		for i in sorted.size(): positions[sorted[i]] = i
		sorted.sort_custom(func(a,b):
			if a.value(key) == b.value(key): return positions[a] < positions[b]
			return a.value(key) > b.value(key) if load_descending else a.value(key) < b.value(key))
	for i in sorted.size(): load_roster.move_child(sorted[i],i)
	load_scroll.scroll_vertical = 0
	for col in load_headers:
		var button = load_headers[col]
		var hot = key == col
		button.add_theme_color_override("font_color",ObserverStyle.MINT if hot else ObserverStyle.DIM)
		if col == "order": continue
		var arrow = "↓" if load_descending else "↑"
		button.text = button.get_meta("caption",SavedCountry.COLUMNS[col][0])+(arrow if hot else "")


func _reveal_load_seat():
	# 同一帧可能已切换存档，滚动时只查找当前名单中的控件。
	var id = load_seat if load_seat else load_original
	if load_choices.has(id):
		load_scroll.ensure_control_visible(load_choices[id])


func _select_load_seat(id):
	load_seat = id if id != load_original else ""
	var selected = load_seat if load_seat else load_original
	for key in load_choices:
		load_choices[key].highlight(key == selected)
	load_reset.disabled = load_seat.is_empty()
	dialog.ok_button_text = "换国并读取" if load_seat and load_original else "读取"
	if selected:
		_reveal_load_seat.call_deferred()
	var country = load_choices[selected].title.text if selected else ""
	load_nation.text = country if selected else "自由观察"
	load_banner.texture = menu.pack_picture(load_choices[selected].civilization) if selected else menu.world_picture
	if selected:
		var c = load_choices[selected].stats
		var capital = c.get("former_capital","") if not c.land else c.land[0]
		capital = load_names.get(capital,capital)
		load_details.text = "待建国　预定首都 "+str(load_names.get(c.awaiting,c.awaiting)) if c.has("awaiting") else ("故都" if c.has("fell") else "首都")+"  %s     ·     领地 %d 区\n累计研究  %s     农业改良 %d 级\n%s" % [capital,c.land.size(),C.num(c.research),c.level,load_production.describe(c.shares)]
		var regions = []
		for i in range(0,c.land.size(),10):
			regions.append("、".join(c.land.slice(i,i+10).map(func(t): return str(load_names.get(t,t)))))
		load_details.tooltip_text = load_production.describe(c.shares)+"\n领地  ·  "+"\n".join(regions)
	else:
		load_details.text = "从右侧选择本国，查看首都、研究进度\n和产业比例。" if load_choices else ""
		load_details.tooltip_text = ""
	if not load_choices:
		load_hint.text = "无法预览此存档的国家。"
	elif load_pending and load_seat:
		load_hint.text = "换为%s  ·  先按已有操作结算本年，次年可接管。原国国策解除，原档保留。" % country
	elif load_pending:
		load_hint.text = "继续%s尚未结束的手操回合。" % country
	elif load_seat and load_original:
		load_hint.text = "换为%s  ·  原国将自主行动，原有国策解除。原存档保留。" % country
	elif selected:
		load_hint.text = "本国  ·  %s　　进入世界后可随时接管。" % country
	else:
		load_hint.text = "自由观察  ·  可在右侧选择本国，也可以直接读取。"
	if selected and not load_choices[selected].stats.pop:
		load_hint.text = "该国已灭亡，可回到灭国前接管。" if load_choices[selected].stats.has("fell") else "该国人口已归零，可从更早的年份接管。"
		if load_choices[selected].stats.has("awaiting"): load_hint.text = "该国尚未建立，可在建国后接管。"


func _request_turn(entry={}):
	if not focus: return
	if console_panel.visible:
		_scrub(sim.turn-1)
		return
	timer.stop()
	_refresh()
	var id = entry.country if entry else (sim.player if sim.player else focus)
	if sim.player and sim.player != id: return
	var historical = past >= 0 or not entry.is_empty()
	var at = entry.round if entry else frame.round+1
	if sim.history[at-1].nations[id].pop <= 0: return
	take_target = {"id":id,"entry":entry,"past":historical}
	var start = calendar.date(at)
	if entry: start += "〔"+C.ref_no(entry)+"〕行动前"
	take_prompt.dialog_text = "从%s接管%s。%s" % [start,sim.races[id].name,"" if sim.player else "该国将成为本国。"]
	if historical: take_prompt.dialog_text += "\n先保存原世界，再沿用骰序建立独立分支。"
	take_prompt.ok_button_text = "创建分支并接管" if historical else "开始执政"
	take_prompt.popup_centered()


func _take_confirmed():
	var id = take_target.id
	var entry = take_target.entry
	var saved = original_slot
	var world = sim
	if take_target.past:
		world = Records.intervene(sim,entry) if entry else Records.branch(sim,past)
		if not world:
			_message("未能还原该行动，请从上一年末接管。")
			return
		saved = Records.store(sim)
		if not saved:
			_message("原世界未能保存，已取消接管。")
			return
	if not world.hand and not world.take(id): return
	if book and book.visible: book.hide()
	if take_target.past:
		_install(world,pause_year)
		original_slot = saved
	else:
		game_view.close()
		game_view.dock.close()
		selected = sim.capital_site(id)
		_refresh()
	dirty = true
	if entry and entry.data.has("region"): _pick(sim.geography.place_key(entry.data.region))
	map.center(selected)


func finish_turn(again):
	sim.hand.finish(sim)
	dirty = true
	if again and sim.nations[sim.player].pop > 0: sim.take(sim.player)
	_refresh()
	if sim.nations[sim.player].has("fell"):
		game_view.notify("本国已灭亡。可回到灭国前的年份接管。")
	elif not sim.hand:
		game_view.notify("本年已结算。点播放继续自主演化。" if sim.nations[sim.player].pop else "本国人口归零。可从时间轴回到此前的年份。")
