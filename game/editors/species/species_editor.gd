extends VBoxContainer
## 世界种族分页编辑，国家内并排编辑。两种入口都只在确认时交出草稿。
signal applied(profile)
signal canceled
## 史书模块可接收当前种族草稿及已选文风的独立副本。
signal history_voice_requested(profile: Dictionary, voices: Array)

const Species = preload("res://simulation/species/species_profile.gd")
var adaptation = preload("res://game/editors/species/species_fields.gd").new()
var habitat = {}
var feedback = []
var combinations = preload("res://game/editors/evolution/template_traits.gd").new()
var composition = {}
var combination_button
var feedback_button
var habitat_button
var species_name
var species_story
var counter
var picker = preload("res://game/editors/countries/trait_picker.gd").new()
var explanation
var history_voice_button
var notice
var confirm_button
var cancel_button
var initial = {}
var world_mode = false
enum Page { PROFILE, BODY, NEEDS, RESPONSES, TRAITS }
var body_page
var body_tabs = []
var environment
var workspace
var workshop_header
var tabs = []
var panel
var workshop_style
var profile_column
var country_links
var overview
var summaries = {}
var workshop_links = {}


func build(editor,head):
	var host = editor.host
	var menu = editor.menu
	combinations.mount(self)
	_build_header(editor,head)
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",22)
	panel = PanelContainer.new()
	workshop_style = host._style("0a202de8","5b818a87",34,9)
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(panel)
	workspace = host._box(panel,false,true,42)
	var body = workspace
	profile_column = editor._column(body,31)
	_build_profile(editor,profile_column)
	_build_overview(editor,body)
	body_page = host._box(body,true,true,16)
	var bar = host._box(body_page,false,false,20)
	for title in ["自定义属性","生理与环境耐受"]:
		var button = menu.plain_button(bar,title,_body_tab.bind(body_tabs.size()),19)
		button.custom_minimum_size.x = 148
		body_tabs.append(button)
	environment = host._box(body_page,false,true,36)
	adaptation.reactions.edit_attributes.connect(func():
		if world_mode:
			_page(Page.BODY)
			_body_tab(0))
	body_page.hide()
	body.add_child(picker)
	picker.size_flags_stretch_ratio = 69
	picker.build(editor)
	picker.selection_changed.connect(_summarize_traits)
	picker.editing.connect(func(active):
		confirm_button.disabled = active
		combination_button.disabled = active
		history_voice_button.disabled = active
		for i in Page.TRAITS: tabs[i].disabled = active)
	var foot = host._box(self,false,false,36)
	foot.custom_minimum_size.y = 58
	notice = host._label(foot,"",17,"text_dim",true)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	combination_button = menu.plain_button(foot,"特性组合",_combinations,20,menu.MINT)
	feedback_button = menu.plain_button(foot,"地块影响",func():
		editor.feedback_editor.edit("种族",feedback,_set_feedback),20,menu.MINT)
	cancel_button = menu.plain_button(foot,"取消",func():
		if world_mode: editor.leave()
		else: canceled.emit(),21)
	confirm_button = editor._action(foot,"确认使用",_apply)
	hide()


func _build_profile(editor,left):
	var host = editor.host
	var menu = editor.menu
	var name_row = host._box(left)
	name_row.custom_minimum_size.y = 48
	editor._caption(name_row,"种族名称",23).size_flags_horizontal = SIZE_EXPAND_FILL
	menu.plain_button(name_row,"选种族口吻",editor._pick_extra.bind("accent"),16,menu.MINT)
	species_name = editor._field(left,"输入族名，最多十二个字")
	species_name.max_length = Species.MAX_NAME
	species_name.text_changed.connect(_refresh)
	species_name.custom_minimum_size.y = 56
	editor._gap(left,14)
	var row = host._box(left)
	row.custom_minimum_size.y = 48
	editor._caption(row,"种族设定",23).size_flags_horizontal = SIZE_EXPAND_FILL
	counter = host._label(row,"",16,"text_dim")
	species_story = TextEdit.new()
	species_story.placeholder_text = "写下他们的外貌、来历和生活习惯。"
	species_story.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	species_story.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(species_story)
	for field in [species_name,species_story]:
		field.add_theme_stylebox_override("normal",host._style("091e29ef","45616d",14,5))
		field.add_theme_stylebox_override("focus",host._style("0c2531","83dcca",14,5))
		field.add_theme_color_override("caret_color",menu.MINT)
		field.add_theme_color_override("font_color",menu.WHITE)
		field.add_theme_color_override("font_placeholder_color",Color("92abb7"))
		field.add_theme_font_size_override("font_size",22 if field == species_name else 20)
	species_story.add_theme_constant_override("line_spacing",7)
	species_story.text_changed.connect(_refresh)
	country_links = host._box(left,true,false,0)
	editor._line(country_links)
	add_child(adaptation)
	adaptation.applied.connect(func(values):
		_set_habitat(values)
		if composition: composition = _metadata())
	adaptation.edited.connect(func():
		if world_mode: _refresh())
	var shade = ColorRect.new()
	shade.color = Color("020d17ad")
	shade.hide()
	editor.add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	adaptation.visibility_changed.connect(func(): shade.visible = adaptation.visible)
	habitat_button = menu.plain_button(country_links,"环境适应",func():
		adaptation.edit(habitat)
		_mark_rows(),21,Color("83e5ca"))
	editor._link_style(habitat_button)
	history_voice_button = menu.plain_button(country_links,"史书文风",_open_history_voice,21,Color("efd39a"))
	editor._link_style(history_voice_button)
	history_voice_button.tooltip_text = "查看和选择这个种族的史书文风特性"
	editor._line(country_links)
	editor._gap(left,16)
	explanation = host._label(left,"",18,"text_dim")
	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	explanation.add_theme_constant_override("line_spacing",6)


func _build_header(editor,head):
	var host = editor.host
	var menu = editor.menu
	workshop_header = host._box(head,false,false,16)
	workshop_header.size_flags_horizontal = SIZE_EXPAND_FILL
	workshop_header.hide()
	for title in ["基础设定","自身属性","生存需求","响应规律","种族特性"]:
		var tab = menu.plain_button(workshop_header,title,_page.bind(tabs.size()),22)
		tab.custom_minimum_size.x = 109
		tabs.append(tab)
	workshop_header.add_spacer(false)


func _build_overview(editor,body):
	overview = editor._column(body,30)
	_overview_row(editor,"自身属性","atlas",_page.bind(Page.BODY))
	_overview_row(editor,"生存需求","grain",_page.bind(Page.NEEDS))
	_overview_row(editor,"响应规律","gear",_page.bind(Page.RESPONSES))
	_overview_row(editor,"种族特性","layers",_page.bind(Page.TRAITS))


func _overview_row(editor,title,icon,action):
	var host = editor.host
	var menu = editor.menu
	if workshop_links: editor._line(overview)
	var surface = PanelContainer.new()
	surface.size_flags_vertical = SIZE_EXPAND_FILL
	surface.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	overview.add_child(surface)
	var row = host._box(surface,false,true,18)
	var mark = TextureRect.new()
	mark.texture = menu.Icons.icon(icon,28,"#93e8cf")
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.custom_minimum_size = Vector2(30,30)
	mark.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(mark)
	var words = host._box(row,true,true,7)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	editor._caption(words,title,24)
	var detail = host._label(words,"",18,"text_dim")
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.max_lines_visible = 2
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail.add_theme_color_override("font_color",Color("b7cdd5"))
	summaries[title] = detail
	var inset = Control.new()
	inset.custom_minimum_size.x = 14
	row.add_child(inset)
	var button = menu.plain_button(surface,"",action)
	button.accessibility_name = title
	editor._link_style(button)
	for state in ["hover","focus"]:
		button.add_theme_stylebox_override(state,host._style("93e8cf10","93e8cf55",0,5))
	workshop_links[title] = button


func _body_tab(index):
	preload("res://game/ui/menu_style.gd").select_tab(body_tabs,[adaptation.attributes,environment],index)


func _page(index):
	profile_column.visible = not world_mode or index==Page.PROFILE
	if world_mode:
		var pages = [overview,body_page,adaptation.needs,adaptation.reactions,picker]
		preload("res://game/ui/menu_style.gd").select_tab(tabs,pages,index)
		if index==Page.PROFILE: _summarize_habitat(adaptation.draft())
	else:
		overview.hide()
		body_page.hide()
		picker.show()


func _summarize_traits():
	if not world_mode: return
	var names = []
	for id in composition.get("特性",{}):
		names.append(id if composition["特性"][id] else id+"（已停用）")
	for id in picker.selected:
		if not composition.get("技能",{}).has(id): names.append(picker.pool[id].name)
	summaries["种族特性"].text = "、".join(names) if names else "选择能力、文风等特性，或新建特性"


func _set_habitat(values):
	habitat = values.duplicate(true)
	habitat_button.text = "环境适应　·　"+("自定 %d 项" % habitat.size() if habitat else "继承基底")


func _summarize_habitat(values):
	var env = Species.effective({"habitat":values})
	var attributes = values.get("attributes",{})
	var air = Species.Habitat.BREATH[env.breath]
	var deep = "耐压上限 %d" % env.pressure_limit if Species.Habitat.tolerates(env,0) else "不适应深海"
	summaries["自身属性"].text = "%s　·　%s　·　%s" % [air+"呼吸" if air!="免呼吸" else air,deep,Species.Habitat.band_text("heat",env.heat)]
	var extra = Species.Habitat.tile_keys(values)
	if extra: summaries["自身属性"].text += "　·　"+"、".join(extra.map(func(key): return key.trim_prefix(Species.Habitat.TILE)))
	if attributes:
		summaries["自身属性"].text = "、".join(attributes.values().map(func(a): return "%s %d" % [a.name,a.initial]))+"\n"+summaries["自身属性"].text
	var resources = adaptation.needs.rows.map(func(row): return row.key)
	summaries["生存需求"].text = "、".join(resources) if resources else "从地块属性库选择最低需求和年耗"
	var rules = values.get("responses",[])
	summaries["响应规律"].text = "\n".join(rules.map(func(rule): return Species.Habitat.Responses.describe(rule,attributes))) if rules else "根据地块或自身属性，设置本族属性的变化"


func open(profile,profiles):
	composition = profile.get("组合",{}).duplicate(true)
	_set_feedback(profile.get("feedback",[]).duplicate(true))
	adaptation.mount(world_mode,body_page,environment,workspace,profile.get("habitat",{}))
	if world_mode:
		_mark_rows()
		_body_tab(0)
	_page(Page.PROFILE)
	panel.add_theme_stylebox_override("panel",workshop_style if world_mode else StyleBoxEmpty.new())
	country_links.visible = not world_mode
	picker.wide = world_mode
	_set_habitat(profile.get("habitat",{}))
	species_name.text = profile.name
	species_story.text = profile.description
	species_story.scroll_vertical = 0
	picker.open(profile,profiles)
	if world_mode:
		explanation.text = "只填族名即可保存，其他设定可留空。"
	elif profile.name:
		explanation.text = "修改只用于当前国家。使用同一种族的其他国家将保留原有设定。"
	else:
		explanation.text = "设定文字会收录到国家详情。文风特性会在战报和国史中留下旁注，不改变数值。"
	initial = draft_profile()
	_refresh()
	show()
	species_name.grab_focus()
	species_name.select_all()


func _open_history_voice():
	if not history_voice_requested.has_connections():
		_page(Page.TRAITS)
		picker.show_voices()
		return
	var profile = draft_profile()
	var voices = []
	for id in Species.Composition.skills(profile):
		var item = Species.resolve(profile,id)
		if item.effect == "narrative":
			var voice = item.duplicate(true)
			voice.id = id
			voices.append(voice)
	history_voice_requested.emit(profile,voices)


func _set_feedback(rows):
	feedback = rows
	feedback_button.text = "地块影响（%d）" % rows.size()


func draft_profile():
	var profile = {"name":species_name.text.strip_edges(),"description":species_story.text.strip_edges(),"traits":picker.selected.duplicate()}
	var fields = adaptation.draft() if world_mode else habitat
	if fields: profile.habitat = fields.duplicate(true)
	if feedback: profile.feedback = feedback.duplicate(true)
	for id in picker.selected:
		if picker.custom.has(id):
			profile.get_or_add("custom_traits",{})[id] = picker.custom[id].duplicate()
	if composition: profile["组合"] = _metadata() if world_mode else _current_groups()
	return profile


func changed():
	# 取消再选同一组特性只改变顺序，不应把原种族变成副本。
	if not visible: return false
	if world_mode and adaptation.problem(): return true
	return picker.creator.visible or Species.key(initial) != Species.key(draft_profile())


func _refresh(_value=null):
	counter.text = "%d / %d" % [species_story.text.length(),Species.MAX_DESCRIPTION]
	counter.add_theme_color_override("font_color",Color("ffb19b") if species_story.text.length()>Species.MAX_DESCRIPTION else Color("adc1cb"))
	notice.add_theme_color_override("font_color",Color("b7cdd5"))
	notice.text = "应用后返回世界种族列表，已有存档保持原样。" if world_mode else "确认后返回种族选择页。保存国家时一并保存所选种族。"


func name_error(message):
	_page(0)
	notice.text = message
	notice.add_theme_color_override("font_color",Color("ffb19b"))
	species_name.grab_focus()
	species_name.select_all()


func _apply():
	if world_mode:
		var invalid = adaptation.problem()
		if invalid:
			_page([Page.BODY,Page.NEEDS,Page.RESPONSES,Page.BODY][invalid.page])
			if body_page.visible: _body_tab(0 if invalid.page==adaptation.Page.ATTRIBUTES else 1)
			notice.text = invalid.text
			notice.add_theme_color_override("font_color",Color("ffb19b"))
			if invalid.has("control"): invalid.control.grab_focus()
			return
	var draft = draft_profile()
	var issue = Species.problem(draft,Species.key(draft))
	if issue:
		if not draft.name:
			name_error(issue)
		else:
			_page(0)
			notice.text = issue
			notice.add_theme_color_override("font_color",Color("ffb19b"))
			species_story.grab_focus()
		return
	applied.emit(draft)


func _mark_rows():
	var links = composition.get("归属",{})
	for k in adaptation.attributes.rows:
		var row = adaptation.attributes.rows[k]
		row.group = links.get(k,"")
		row.title.tooltip_text = "来源 · "+links.get(k,"自身")
	var tags = composition.get("响应",[])
	for i in adaptation.reactions.rows.size():
		var row = adaptation.reactions.rows[i]
		row.group = tags[i] if tags else ""
		if row.group:
			row.origin = row.group+("" if composition["特性"][row.group] else "（已停用）")
			row.title.text = adaptation.reactions._title(row)
			row.title.clip_text = true
			row.title.tooltip_text = row.origin


func _current_groups():
	var meta = composition.duplicate(true)
	for id in meta.get("技能",{}).keys():
		if id not in picker.selected: meta["技能"].erase(id)
	return meta


func _metadata():
	var meta = _current_groups()
	meta["归属"] = {}
	for k in adaptation.attributes.rows:
		var tag = adaptation.attributes.rows[k].get("group","")
		if tag: meta["归属"][k] = tag
	meta["响应"] = adaptation.reactions.rows.map(func(row): return row.get("group",""))
	return meta


func _combinations():
	if world_mode and adaptation.problem():
		notice.text = adaptation.problem().text
		return
	var profile = draft_profile()
	combinations.edit("species",Species.Composition.flat(profile),_composition_problem,_accept_traits)


func _composition_problem(data):
	var result = Species.Composition.unpack(draft_profile(),data)
	if not result.ok: return result.error
	var p = result.data
	if not p.name: p.name = "草稿"
	return Species.problem(p,Species.key(p))


func _accept_traits(data):
	var profile = Species.Composition.unpack(draft_profile(),data).data
	composition = profile.get("组合",{}).duplicate(true)
	_set_habitat(profile.get("habitat",{}))
	if world_mode:
		adaptation._load(habitat)
		_mark_rows()
	var custom = picker.custom.duplicate(true)
	custom.merge(profile.get("custom_traits",{}),true)
	picker.open(profile,{"当前":{"custom_traits":custom}})
	if world_mode:
		_summarize_habitat(habitat)
		_body_tab(0)
	notice.text = "已更新草稿的种族特性。"
