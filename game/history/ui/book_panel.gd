extends ColorRect
## 国史、逐年索引、战报在同一观察截止点内联动。只有显式定位才移动地图。
const ObserverStyle = preload("res://game/ui/observer_style.gd")
const C = preload("res://game/history/chronicle.gd")
const Hist = preload("res://game/history/historians.gd")
const INDEX_WIDTH = 302
enum Page { HISTORY, REPORTS, PREVIEW }
var preview = preload("compiled_book.gd").new()
var preview_button
var from_preview = false
var page = Page.HISTORY
var banner
var inset
var map_marker
var summary
var shrink
var header_title
var header_crest
var tabs
var header_art_key = []
var history_tab
var report_tab
var draft_button
var reading_draft = false
var reports
var chapter_heading
var chapter_dates
var metrics = []
var metric_names = []
var readers = []
var entity_only = false
var entries_by_year
var named_land = {}
var nation_name
var nation_tint
var previous_chapter
var next_chapter
var read_year
var report_record
var report_actions = {}
var route_button
var route_list = []
var route_offset = -1
const ROUTES_PER_PAGE = 40
var active_ref = ""
var chapter_year = 0
var body
var host
var world
var cutoff
var cid
var chapters
var years
var title
var narrative
var source_button
var source_notes
var reading_sources = false
var foreign_refs = {}
var source_volume
var source_era
var source_extras = []
var report
var report_title
var field_details
var field_entries = {}
var links_panel
var links
var highlights_panel
var archive_panel
var branch_panel
const DETAIL_LINKS = {"settlement":"查收支","plan":"查决策","invest":"查决策","founded":"查开局","custom":"查依据","retreat":"查撤守","hold":"查守土","fall":"查灭国"}
var country
var scope
var jump
var source
var chosen
var voice = {}
var eras = []
var spans = []


func build(parent):
	host = parent
	ObserverStyle.backdrop(self,.94)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var margin = MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+side,28 if side in ["left","right"] else 18)
	var root = host._box(margin,true,true,14)
	var top = host._box(root,false,false,18)
	header_crest = ObserverStyle.seal(top,43)
	header_title = host._label(top,"",28,"text",true)
	header_title.add_theme_font_override("font",host.menu.serif)
	scope = host._label(top,"",16,"text_dim")
	country = OptionButton.new()
	country.fit_to_longest_item = false
	country.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ObserverStyle.button(country)
	var popup = country.get_popup()
	popup.add_theme_stylebox_override("panel",ObserverStyle.surface(ObserverStyle.GLASS,10,10))
	popup.add_theme_constant_override("icon_max_width",40)
	popup.add_theme_constant_override("h_separation",10)
	popup.add_theme_constant_override("v_separation",8)
	popup.add_theme_font_size_override("font_size",19)
	country.custom_minimum_size = Vector2(INDEX_WIDTH,54)
	country.add_theme_constant_override("icon_max_width",48)
	country.add_theme_constant_override("h_separation",14)
	country.add_theme_font_size_override("font_size",23)
	country.tooltip_text = "切换正在阅读的国家"
	top.add_child(country)
	country.item_selected.connect(func(i): _country(readers[i],chosen))
	tabs = host._box(top,false,false,4)
	history_tab = ObserverStyle.action(tabs,"国史",_set_page.bind(Page.HISTORY),108)
	report_tab = ObserverStyle.action(tabs,"历年战报",_set_page.bind(Page.REPORTS),108)
	preview_button = ObserverStyle.action(top,"国史试读",_set_page.bind(Page.PREVIEW),108)
	preview_button.tooltip_text = "阅读本国编纂的卷册、年鉴、族录和史评"
	draft_button = ObserverStyle.action(top,"看底稿",_toggle_draft,110)
	draft_button.tooltip_text = "对照同一篇国史或战报的中性底稿，保留史料编号"
	shrink = ObserverStyle.action(top,"收回侧栏",hide,138,18,"restore")
	shrink.tooltip_text = "结束阅读　Esc 可逐层返回"
	ObserverStyle.rule(root)
	_build_history(root)
	_build_reports(root)
	preview.build(self,root)
	hidden.connect(_drop_links)


func _index_list(parent,caption):
	var col = _column(parent,INDEX_WIDTH)
	host._label(col,caption,19).add_theme_color_override("font_color",ObserverStyle.WHITE)
	ObserverStyle.rule(col)
	var items = _list(col)
	items.add_theme_constant_override("v_separation",22)
	items.add_theme_font_size_override("font_size",18)
	return items


func _build_history(root):
	body = host._box(root,false,true,16)
	chapters = _index_list(body,"篇章目录")
	chapters.item_selected.connect(_chapter)
	var mid = host._box(body,true,true,13)
	banner = ObserverStyle.banner(mid,238)
	chapter_heading = host._label(mid,"",17)
	chapter_heading.clip_text = true
	var line = host._box(mid)
	title = host._label(line,"",33)
	title.add_theme_font_override("font",host.menu.serif)
	title.add_theme_color_override("font_color",ObserverStyle.WHITE)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.clip_text = true
	chapter_dates = host._label(line,"",17,"text_dim")
	chapter_dates.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var side = _column(body,300)
	host._label(side,"本篇史料",21).add_theme_font_override("font",host.menu.serif)
	ObserverStyle.rule(side)
	inset = TextureRect.new()
	inset.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	inset.custom_minimum_size.y = 144
	side.add_child(inset)
	map_marker = ObserverStyle.seal(inset,32)
	map_marker.set_anchors_and_offsets_preset(PRESET_CENTER)
	map_marker.mouse_filter = MOUSE_FILTER_IGNORE
	summary = _text(side,17)
	summary.meta_clicked.connect(_locate)
	var totals_strip = host._box(side,true,false,10)
	ObserverStyle.rule(totals_strip)
	host._label(totals_strip,"期初　→　期末",17,"text_dim").horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for caption in ["人口","领地","存粮"]:
		var row = host._box(totals_strip)
		metric_names.append(host._label(row,caption,16,"text_dim"))
		var number = host._label(row,"",18,"text",true)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		metrics.append(number)
	narrative = _text(mid,20)
	narrative.add_theme_constant_override("line_separation",10)
	source_notes = _text(mid,17)
	source_notes.meta_clicked.connect(_locate)
	source_notes.hide()
	ObserverStyle.rule(mid)
	var foot = host._box(mid)
	previous_chapter = ObserverStyle.action(foot,"上一篇",_move_chapter.bind(-1),100)
	next_chapter = ObserverStyle.action(foot,"下一篇",_move_chapter.bind(1),100)
	source_button = ObserverStyle.action(foot,"查阅出处",_toggle_sources,142)
	source_button.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.move_child(source_button,1)
	read_year = ObserverStyle.action(side,"查阅战报",_read_chapter,216)
	ObserverStyle.button(read_year,true)


func _build_reports(root):
	reports = host._box(root,false,true,16)
	years = _index_list(reports,"战报年份")
	years.item_selected.connect(_year)
	var right = _column(reports,0)
	var head = host._box(right)
	report_title = host._label(head,"",25,"text",true)
	jump = ObserverStyle.action(head,"查看当年地图",_jump,186)
	source = host._label(right,"",16,"text_dim")
	ObserverStyle.rule(right)
	report = _text(right,19)
	report.meta_clicked.connect(_report_link)
	ObserverStyle.rule(right)
	var actions = host._box(right,false,false,12)
	report_record = host._label(actions,"",17,"text",true)
	report_record.add_theme_color_override("font_color",ObserverStyle.MINT)
	route_button = ObserverStyle.action(actions,"查路径",_routes,120)
	report_actions.next_routes = ObserverStyle.action(actions,"下一页",func(): _route_page(route_offset+ROUTES_PER_PAGE),92)
	report_actions.prev_routes = ObserverStyle.action(actions,"上一页",func(): _route_page(route_offset-ROUTES_PER_PAGE),92)
	for pair in [["check","查判定"],["site","定位地区"],["links","关联"],["graph","关系图"]]:
		report_actions[pair[0]] = ObserverStyle.action(actions,pair[1],_record_action.bind(pair[0]),106)
	report_actions.take = ObserverStyle.action(actions,"从此处接管",func(): host._request_turn(field_entries[active_ref]),130)
	report_actions.take.tooltip_text = "保留原未来，在这次决策之前接管本国"
	report_actions.site.tooltip_text = "离开史书，在当年地图上定位这条记录中的地区"
	report_actions.links.tooltip_text = "按前因、后续和同年事件查阅相关记录"
	report_actions.graph.tooltip_text = "在世界通史的关系图中追踪这条记录"


func _drop_links():
	if field_details: field_details.hide()
	if branch_panel: branch_panel.hide()
	if archive_panel:
		archive_panel.reset()
	if highlights_panel:
		highlights_panel.reset()
	if links_panel:
		links_panel.reset()
	links = null


func back():
	if page == Page.REPORTS and from_preview:
		_set_page(Page.PREVIEW)
	elif page!=Page.HISTORY:
		_set_page(Page.HISTORY)
	elif reading_sources:
		_show_sources(false)
	else:
		hide()


func _column(parent,width):
	var fill = Color("031d28b3") if width else Color("041d29e6")
	var p = ObserverStyle.sheet(parent,20 if width else 25,fill)
	if width:
		p.custom_minimum_size.x = width
	else:
		p.size_flags_horizontal = SIZE_EXPAND_FILL
	return host._box(p,true,false,12)


func _text(parent,px):
	var t = RichTextLabel.new()
	t.size_flags_vertical = SIZE_EXPAND_FILL
	ObserverStyle.reading(t,px)
	parent.add_child(t)
	return t


func _list(parent):
	var node = ItemList.new()
	node.size_flags_vertical = SIZE_EXPAND_FILL
	ObserverStyle.index_list(node)
	node.add_theme_constant_override("v_separation",13)
	node.add_theme_color_override("guide_color",ObserverStyle.LINE)
	node.add_theme_font_size_override("font_size",16)
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(node)
	return node


func open():
	shrink.text = "返回地图"
	prepare()
	show()


func matches_map():
	return world == host.sim and cid == host.focus and cutoff == host.frame.round


func prepare(preferred=0):
	_drop_links()
	reading_draft = false
	draft_button.text = "看底稿"
	page = Page.HISTORY
	from_preview = false
	world = host.sim
	named_land = world.journal.reading.named_keys(world.land) if world.journal.reading else world.land
	cutoff = host.frame.round
	country.clear()
	readers = C.Entities.countries(world).filter(func(id):
		return id not in world.order or not world.history[cutoff].nations[id].has("awaiting"))
	for key in readers:
		if key in world.order:
			country.add_icon_item(host.map.seals[key],world.races[key].name)
		elif key in world.country_templates:
			country.add_icon_item(host.menu.pack_crest(world.country_templates[key]),C.Entities.name(world,key))
		else:
			country.add_item(C.Entities.name(world,key))
	_country(host.focus if host.focus in readers else readers.front(),-1,preferred)
	_set_page(Page.HISTORY)


func _country(key,at_year=-1,preferred=0):
	cid = key
	from_preview = false
	entity_only = cid not in world.order
	entries_by_year = C.Entities.pages_for(world,cid)
	nation_name = C.Entities.name(world,cid)
	voice = {} if entity_only else C.national_voice(world,cid,cutoff,reading_draft)
	country.select(readers.find(cid))
	if entity_only: reading_draft = false
	draft_button.visible = not entity_only
	draft_button.text = "看正式稿" if reading_draft else "看底稿"
	history_tab.text = "观测汇总" if entity_only else "国史"
	report_tab.text = "逐年观测" if entity_only else "历年战报"
	years.get_parent().get_child(0).text = "观测年份" if entity_only else "战报年份"
	chapters.get_parent().get_child(0).text = "观测范围" if entity_only else "篇章目录"
	scope.text = ("观测截至" if entity_only else "史料截至")+host.calendar.date(cutoff)
	header_title.text = nation_name+"观测记录" if entity_only else nation_name+"国史"
	header_crest.visible = page==Page.HISTORY and not country.visible
	header_crest.texture = country.get_item_icon(country.selected)
	banner.visible = not entity_only
	report_actions.links.visible = not entity_only
	report_actions.graph.visible = not entity_only
	if header_art_key != [world,cid]:
		header_art_key = [world,cid]
		if not entity_only: banner.texture = host.menu.pack_picture(world.races[cid])
		_show_capital()
	nation_tint = ObserverStyle.MINT if entity_only else host.map.palette[cid]
	country.add_theme_color_override("font_color",nation_tint)
	chapter_heading.add_theme_color_override("font_color",nation_tint)
	chapters.clear()
	var last_year = C.last_year(entries_by_year,cid,cutoff) if entity_only else world.history[cutoff].nations[cid].get("fell",cutoff)
	var founded = voice.get("founding",0)
	spans = [[founded,last_year]]
	var pages = entries_by_year
	eras = [] if entity_only else C.chapters(pages,cid,last_year,voice)
	chapters.add_item("全部观测　"+C.Entities.date(last_year) if entity_only else "全卷　"+C.period(founded,last_year,voice))
	if last_year > founded:
		for era in eras:
			spans.append([era.start,era.stop])
			var label = C.date(era.start,voice)
			var row = chapters.add_item("%02d　%s　%s" % [spans.size()-1,era.title,label])
			chapters.set_item_tooltip(row,C.era_dates(era,voice)+"  "+era.reason)
	# 战报独立按年索引，国史中的后记不折叠原始记录。
	years.clear()
	for n in range(last_year,founded-1,-1):
		var line = (C.Entities.date(n) if entity_only else C.date(n,voice))+"　"+C.headline(pages,cid,n,reading_draft)
		var row = years.add_item(line)
		years.set_item_tooltip(row,line if entity_only else host.calendar.date(n)+"　"+line)
		years.set_item_metadata(row,n)
	# 拖动年份时只编写正在读的篇章，退到分篇以前时回到首篇或全卷。
	if preferred < 0 or preferred >= spans.size():
		preferred = mini(1,spans.size()-1)
	chapters.select(preferred)
	_chapter(preferred)
	if page==Page.PREVIEW or page==Page.REPORTS:
		_set_page(page)
	else:
		preview_button.visible = not entity_only
	if at_year >= 0:
		_select_year(mini(last_year,at_year))


func _move_chapter(delta):
	var i = chapters.get_selected_items()[0]+delta
	if i >= 0 and i < chapters.item_count:
		chapters.select(i)
		chapters.ensure_current_is_visible()
		_chapter(i)


func _read_chapter():
	show_round(chapter_year)


func _toggle_sources():
	_show_sources(not reading_sources)


func _toggle_draft():
	if entity_only: return
	var year = chosen
	var ref = active_ref
	var index = chapters.get_selected_items()[0]
	reading_draft = not reading_draft
	draft_button.text = "看正式稿" if reading_draft else "看底稿"
	_country(cid,-1,index)
	chapters.ensure_current_is_visible()
	if year != chosen or ref != active_ref:
		_select_year(year,ref)


func _show_sources(enabled):
	reading_sources = enabled
	narrative.visible = not enabled
	source_notes.visible = enabled
	if enabled and source_notes.get_parsed_text().is_empty():
		_sources(source_volume,source_era)
	source_button.text = "返回正文" if enabled else "查阅出处"
	ObserverStyle.button(source_button,enabled)


func _references(ids):
	var links_text = []
	for id in ids:
		var fields = id.split("/")
		links_text.append("〔%d.%02d〕" % [int(fields[1]),int(fields[2])])
	return " ".join(links_text)


func _sources(v,era):
	foreign_refs.clear()
	source_notes.clear()
	source_notes.push_color(ObserverStyle.MINT)
	source_notes.add_text("本篇出处　")
	source_notes.pop()
	if entity_only: source_notes.add_text("点编号查阅当年观测。")
	else: source_notes.add_text("点编号查阅当年战报，按段落列出关键记录。" if v.get("aligned",true) else "译笔调整了段落，以下按底稿顺序列出依据。")
	for i in v.passages.size():
		var part = v.passages[i]
		source_notes.push_color(ObserverStyle.WHITE)
		source_notes.add_text("\n\n第%d段　%s" % [i+1,part.text.left(27)+("…" if part.text.length() > 27 else "")])
		source_notes.pop()
		for row in part.items:
			var note = ""
			if row.has("foreign"):
				for id in row.sources:
					var entry = _index().entries.get(id)
					if entry and entry.round <= cutoff and entry.country != cid:
						foreign_refs[C.ref_no(entry)] = entry
						if id in row.refs: note = "（含"+world.races[entry.country].name+"战报）"
			host._linked(source_notes,"\n"+row.title+note+"　"+_references(row.refs))
		var more = part.sources.filter(func(id): return id not in part.refs)
		if more:
			source_notes.push_color(ObserverStyle.DIM)
			source_notes.add_text("\n逐年及补充依据　")
			source_notes.pop()
			host._linked(source_notes,_references(more))
	if not v.passages: host._linked(source_notes,"\n"+v.text)
	if v.get("style_sources"):
		host._linked(source_notes,"\n\n文风特性　"+_references(v.style_sources))
		host._linked(source_notes,"\n各族年末人口　"+_references(v.census_sources))
	if era and era.start > 0:
		host._linked(source_notes,"\n\n分篇依据　"+C.turning_point(era))
	for note in source_extras: host._linked(source_notes,"\n"+note)
	source_notes.get_content_height()
	source_notes.get_v_scroll_bar().value = 0


func _chapter(index):
	source_notes.clear()
	foreign_refs.clear()
	source_extras.clear()
	var pages = entries_by_year
	var first = spans[index][0]
	var last = spans[index][1]
	var v = C.volume(pages,cid,first,last,voice,reading_draft)
	var era = eras[index-1] if index and not entity_only else null
	var section = "第 %d 篇" % index if index else "全卷"
	if reading_draft:
		section += " · 基础文稿"
	elif entity_only:
		section = v.tags if v.tags else "观测汇总"
	elif pages[0][cid][0].civilization in C.author().custom:
		section += " · 自定义"
	elif v.has("pen"):
		section += " · "+(v.pen.get_slice(" · ",1) if v.pen else "默认文风")
	chapter_heading.text = nation_name+"　·　"+section
	chapter_heading.tooltip_text = chapter_heading.text
	title.text = era.title if era and not reading_draft else v.title
	title.tooltip_text = title.text
	var period = C.period(first,last,voice)
	var global_period = host.calendar.period(first,last)
	chapter_dates.text = period if period == global_period else "本国　%s\n世界　%s" % [period,global_period]
	previous_chapter.disabled = index == 0
	next_chapter.disabled = index == chapters.item_count-1
	chapter_year = first if index else last
	read_year.text = "查阅%s战报" % C.date(chapter_year,voice)
	var captions = ["人口","领地","存粮"]
	if entity_only:
		chapter_dates.text = "初始观测至"+C.Entities.date(last) if last else "初始观测"
		read_year.text = "查阅"+C.Entities.date(chapter_year)
		var a = pages[first][cid][0].evidence.inputs.entities[0]
		var b = pages[last][cid][0].evidence.inputs.entities[0]
		captions = ["遗留物","分布地区","累计收纳" if b.collection else "活动地区"]
		metrics[0].text = "%d → %d 份"%[a.units,b.units]
		metrics[1].text = "%d → %d 区"%[a.coverage.size(),b.coverage.size()]
		metrics[2].text = "%d → %d 人"%[a.inside,b.inside] if b.collection else "%d → %d 区"%[a.visits.size(),b.visits.size()]
	else:
		metrics[0].text = "%d → %d 人" % [v.opening.after.pop,v.closing.after.pop]
		metrics[1].text = "%d → %d 区" % [v.opening.land,v.closing.land]
		metrics[2].text = "%s → %s" % [C.num(v.opening.after.food),C.num(v.closing.after.food)]
	for i in captions.size(): metric_names[i].text = captions[i]
	for metric in metrics:
		metric.tooltip_text = "期初 → 期末　"+metric.text
	_show_sources(false)
	narrative.clear()
	var clean = host.citations.sub(v.text,"",true)
	if "(" in clean: clean = _keep_faces(clean)
	narrative.add_text("　　"+clean.replace("\n\n","\n").replace("\n","\n　　"))
	source_volume = v
	source_era = era
	for row in C.Regional.reading_notes(v):
		_note(row.title,row.text+_references(row.refs),ObserverStyle.MARGIN_NOTE)
	var epigraph = {} if entity_only else preload("res://game/narrative/voice_annals.gd").inscription(pages,cid,first,last,world.races[cid].get("voice"))
	if not reading_draft and not epigraph.is_empty():
		var quote = "「"+epigraph.text+"」"
		for entry in epigraph.sources:
			quote += "〔"+C.ref_no(entry)+"〕"
		_note("题记",quote,ObserverStyle.MINT)
	if era and not reading_draft:
		var note = Hist.margin_note(pages[era.start][cid],era.anchor,voice)
		if not note.is_empty():
			_note("",note,host.map.palette[cid])
	narrative.scroll_to_line(0)
	fill_summary(summary)
	_select_year(chapter_year)


# 只在排版时把一张脸当成一个词。原文、引用和检索仍用原始字符串。
func _keep_faces(text):
	var faces = RegEx.create_from_string("φ?\\([^()\\n]{1,10}\\)[ﾉっゞ]?")
	var result = ""
	var pos = 0
	for found in faces.search_all(text):
		result += text.substr(pos,found.get_start()-pos)
		result += "\u2060".join(found.get_string().replace(" ","\u00a0").split(""))
		pos = found.get_end()
	return result+text.substr(pos)


func _note(caption,text,tint):
	narrative.add_text("\n")
	narrative.push_font_size(17)
	narrative.push_color(tint)
	if caption: narrative.add_text(caption+"　")
	narrative.add_text(host.citations.sub(text,"",true))
	source_extras.append((caption+"　" if caption else "")+text)
	narrative.pop()
	narrative.pop()


func _year(index,highlight=""):
	chosen = years.get_item_metadata(index)
	var entries = entries_by_year[chosen][cid]
	route_offset = -1
	route_list = []
	for entry in entries:
		for d in entry.evidence.inputs.get("entities",[]):
			if d.routes:
				route_list = d.routes
				route_button.set_meta("activity",d.entity)
	route_button.visible = not route_list.is_empty()
	route_button.text = "查路径"
	report_actions.next_routes.hide()
	report_actions.prev_routes.hide()
	report_actions.links.visible = not entity_only
	report_actions.graph.visible = not entity_only
	var lines = C.report(world,cid,chosen,reading_draft).split("\n")
	report_title.text = lines[0]
	report_title.add_theme_color_override("font_color",nation_tint)
	report.clear()
	field_entries.clear()
	for entry in entries:
		field_entries[C.ref_no(entry)] = entry
	active_ref = highlight if highlight in field_entries else C.ref_no(entries[0])
	var paragraph = 0
	for i in range(1,lines.size()):
		var line = lines[i]
		var ref = line.get_slice("〕",0).trim_prefix("〔")
		if not line.begins_with("〔") or not field_entries.has(ref):
			report.push_color(ObserverStyle.MARGIN_NOTE if line.begins_with("「") else ObserverStyle.WHITE)
			report.add_text(line+"\n")
			report.pop()
			continue
		report.add_text("\n")
		if ref == active_ref:
			paragraph = report.get_paragraph_count()-1
			report.push_bgcolor(Color("16454c"))
		host._linked(report,line)
		if ref == active_ref: report.pop()
		report.add_text("\n")
	# 跳到页首附近的实录时，保留完整导语。
	if highlight and paragraph>5: report.scroll_to_paragraph(paragraph)
	else: report.get_v_scroll_bar().value = 0
	var branch = entries[0].branch
	source.text = "世界纪年　%s    ·    %s    ·    %d 条记录" % [host.calendar.date(chosen),"原世界" if branch == world.journal.world else "分支 "+branch.left(8),entries.size()]
	jump.text = "在地图查看%s" % host.calendar.date(chosen)
	if entity_only:
		source.text = "国家文风　"+C.Entities.tags(entries[0].evidence.inputs.entities[0]) if entries[0].evidence.inputs.entities[0].styles else "年度观测"
		source.text += "　·　世界纪年　"+host.calendar.date(chosen)
	var selected = field_entries[active_ref]
	report_actions.take.visible = (selected.kind in ["invest","plan","explore","expand"] or selected.data.has("action_id")) and (not world.player or cid == world.player)
	report_record.text = "已选记录　〔"+active_ref+"〕"
	report_actions.check.visible = selected.data.has("check") or (selected.has("evidence") and DETAIL_LINKS.has(selected.kind))
	report_actions.check.text = DETAIL_LINKS.get(selected.kind,"查判定")
	report_actions.site.visible = selected.data.has("region") and named_land.has(selected.data.region)
	if entity_only: report_actions.site.text = "定位起点"
	else: report_actions.site.text = "定位地区"


func _routes():
	if route_offset>=0: _select_year(chosen,active_ref)
	elif route_list: _route_page(0)


func _route_page(offset):
	if offset<0 or offset>=route_list.size(): return
	route_offset = offset
	route_button.text = "返回观测" if entity_only else "返回战报"
	for action in report_actions.values(): action.hide()
	var stop = mini(offset+ROUTES_PER_PAGE,route_list.size())
	report_actions.prev_routes.visible = offset>0
	report_actions.next_routes.visible = stop<route_list.size()
	report_record.text = "本年活动路径　%d–%d / %d 批次"%[offset+1,stop,route_list.size()]
	report.clear()
	var activity = route_button.get_meta("activity")
	for i in range(offset,stop):
		var route = route_list[i]
		report.push_color(ObserverStyle.MINT)
		report.add_text("%02d　"%[i+1])
		report.pop()
		report.add_text(C.Entities.path_text(activity,route)+"\n\n")
	report.scroll_to_line(0)


func _record_action(action):
	_report_link(action+"/"+active_ref)


func era_index(n):
	for i in range(1,spans.size()):
		if spans[i][0] <= n and n <= spans[i][1]:
			return i
	return 0


func show_era(n):
	if n < 0 or n > cutoff: return
	_set_page(Page.HISTORY)
	var i = era_index(n)
	chapters.select(i)
	chapters.ensure_current_is_visible()
	_chapter(i)
	_select_year(n)


func _select_year(n,highlight=""):
	var row = clampi(years.get_item_metadata(0)-n,0,years.item_count-1)
	years.select(row)
	years.ensure_current_is_visible()
	_year(row,highlight)


func show_round(n,highlight=""):
	if n < 0 or n > cutoff: return
	_set_page(Page.REPORTS)
	_select_year(n,highlight)


func _index():
	if not links:
		links = preload("res://game/history/history_links.gd").new().build(world.journal.reports,cutoff)
		links.calendar = host.calendar
	return links


func _highlights():
	if not highlights_panel:
		highlights_panel = preload("res://game/history/ui/highlights_panel.gd").new()
		add_child(highlights_panel)
		highlights_panel.build(host)
		highlights_panel.locate.connect(_linked_report)
	highlights_panel.open(_index(),world.races,world.order,cid)


func _branches():
	if not branch_panel:
		branch_panel = preload("res://game/history/ui/branch_panel.gd").new()
		add_child(branch_panel)
		branch_panel.build(host)
	branch_panel.open()


func _archive(id=""):
	if not archive_panel:
		archive_panel = preload("res://game/history/ui/archive_panel.gd").new()
		add_child(archive_panel)
		archive_panel.build(host)
		archive_panel.locate.connect(_archive_record)
	archive_panel.open(_index(),world.races,world.order,named_land,id)


func _archive_record(entry,action):
	if not links or not links.entries.has(entry.id): return
	_linked_report(entry)
	if action in ["check","site"]:
		_report_link(action+"/"+C.ref_no(entry))


func _report_link(link):
	if link.get_slice("/",0) not in ["check","site","links","graph"]:
		_locate(link)
		return
	var entry = field_entries.get(link.get_slice("/",1))
	if not entry or entry.country != cid or entry.round != chosen or chosen > cutoff:
		return
	if link.begins_with("graph/"):
		_archive(entry.id)
		return
	if link.begins_with("links/"):
		if not links_panel:
			links_panel = preload("res://game/history/ui/links_panel.gd").new()
			add_child(links_panel)
			links_panel.build(host)
			links_panel.locate.connect(_linked_report)
		links_panel.open(_index(),world.races,entry.id)
		return
	if link.begins_with("site/"):
		if entry.data.has("region"):
			_jump(entry.data.region)
		return
	if not entry.data.has("check") and not (entry.has("evidence") and DETAIL_LINKS.has(entry.kind)):
		return
	if not field_details:
		field_details = preload("res://game/ui/field_details.gd").new()
		add_child(field_details)
		field_details.build(host)
	field_details.show_record(entry,world.races,C.date(chosen,voice))


func _linked_report(entry):
	if not links or not links.entries.has(entry.id) or entry.round > cutoff or entry.country not in readers:
		return
	if not visible:
		host.game_view.close()
		if host.game_view.dock.mode == "book":
			host.game_view.dock.reader.details()
		else:
			shrink.text = "返回地图"
			show()
	if entry.country != cid:
		_country(entry.country)
	_locate(C.ref_no(entry))


func _locate(ref):
	if reading_sources and foreign_refs.has(ref):
		_linked_report(foreign_refs[ref])
		return
	var n = int(ref.get_slice(".",0))
	if n < 0 or n > cutoff:
		return
	for entry in entries_by_year[n][cid]:
		if C.ref_no(entry) == ref:
			show_round(n,ref)
			return


func _jump(region=""):
	if region and not named_land.has(region):
		return
	# 隐藏详情会唤醒侧栏，先记下战报指向的国家和年份。
	var year = chosen
	var nation = cid
	hide()
	host.local_news = true
	host._scrub(year)
	if not entity_only: host._select(nation)
	elif not region: region = entries_by_year[0][nation][0].data.region
	if region:
		# 保持当事国视角。年末的归属可能和事件发生时不同。
		region = world.geography.place_key(region)
		host.selected = region
		host.map.center(region)
		host._refresh()


func _set_page(target):
	if target==Page.PREVIEW and entity_only: target = Page.HISTORY
	if target!=Page.REPORTS: from_preview = false
	elif page==Page.PREVIEW: from_preview = true
	if target != Page.HISTORY and reading_sources: _show_sources(false)
	page = target
	body.visible = page == Page.HISTORY
	reports.visible = page == Page.REPORTS
	preview.visible = page==Page.PREVIEW
	preview_button.visible = not entity_only
	preview_button.text = "返回试读" if from_preview else "国史试读"
	ObserverStyle.button(preview_button,preview.visible,true)
	draft_button.visible = not entity_only and not preview.visible
	tabs.visible = reports.visible or preview.visible or readers.size()>world.order.size()
	country.visible = tabs.visible
	header_title.visible = body.visible and not country.visible
	header_crest.visible = body.visible and not country.visible
	scope.size_flags_horizontal = SIZE_EXPAND_FILL if country.visible else SIZE_FILL
	ObserverStyle.button(history_tab,body.visible,true)
	ObserverStyle.button(report_tab,reports.visible,true)
	if preview.visible: preview.open()
	if reports.visible:
		years.ensure_current_is_visible.call_deferred()


func _show_capital():
	# 复用本局的原始地形图，取首都周围的一小块，不读取未来疆域。
	var capital = world.geography.place_key(entries_by_year[0][cid][0].data.region) if entity_only else world.capital_site(cid)
	var geo = host.map.chart.world
	var center = geo.regions[geo.index[capital]].center
	var crop = AtlasTexture.new()
	crop.atlas = host.map.chart.base.texture
	var area = Vector2(360,200)
	var origin = (center-area/2).clamp(Vector2.ZERO,crop.atlas.get_size()-area)
	crop.region = Rect2(origin,area)
	inset.texture = crop
	# 底图存的是高度、湿度等原始数据，借用地图着色器，但不带政治蒙版和视口扩边。
	var terrain = ShaderMaterial.new()
	terrain.shader = host.map.chart.shader.shader
	terrain.set_shader_parameter("region_ids",host.map.chart.shader.get_shader_parameter("region_ids"))
	inset.material = terrain
	inset.tooltip_text = ("起点　" if entity_only else "首都　")+capital
	map_marker.texture = header_crest.texture
	var relative = (center-origin)/area
	map_marker.anchor_left = relative.x
	map_marker.anchor_right = relative.x
	map_marker.anchor_top = relative.y
	map_marker.anchor_bottom = relative.y
	map_marker.offset_left = -16
	map_marker.offset_top = -16
	map_marker.offset_right = 16
	map_marker.offset_bottom = 16


func fill_summary(label):
	label.clear()
	if entity_only:
		for n in range(source_volume.start,mini(source_volume.stop+1,source_volume.start+6)):
			var entry = entries_by_year[n][cid][0]
			var d = entry.evidence.inputs.entities[0]
			if n>source_volume.start: label.add_text("\n\n")
			host._linked(label,"〔"+C.ref_no(entry)+"〕 "+C.Entities.date(n)+"　"+C.headline(entries_by_year,cid,n))
			if d.converted: label.add_text("　转化%d人"%d.converted)
		label.scroll_to_line(0)
		return
	var seen = {}
	for part in source_volume.passages:
		for row in part.items:
			for id in row.refs:
				if seen.has(id): continue
				var fields = id.split("/")
				var year = int(fields[1])
				if year > cutoff: continue
				var ref = "%d.%02d" % [year,int(fields[2])]
				if not entries_by_year[year][cid].any(func(e): return e.id == id): continue
				if seen: label.add_text("\n\n")
				seen[id] = true
				label.push_meta(ref,RichTextLabel.META_UNDERLINE_ON_HOVER)
				label.push_color(ObserverStyle.MINT)
				label.add_text("〔"+ref+"〕")
				label.pop()
				label.add_text(" "+row.title)
				label.pop()
				break
			if seen.size() >= 6: break
		if seen.size() >= 6: break
	if not seen:
		var entry = entries_by_year[chapter_year][cid][0]
		host._linked(label,"〔"+C.ref_no(entry)+"〕 "+C.headline(entries_by_year,cid,chapter_year))
	label.scroll_to_line(0)
