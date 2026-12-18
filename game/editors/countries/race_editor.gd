extends ColorRect
## 国家与居民只编辑当前世界的草稿，参演名单另行勾选。
const Packs = preload("res://simulation/countries/civilizations.gd")
const Scenarios = preload("res://simulation/populations/scenarios.gd")
const Generator = preload("res://game/editors/countries/country_generator.gd")
const Species = Packs.Species
const StylePreview = preload("res://text_core/style_preview.gd")
const Residents = Packs.Residents
const LABELS = {"pop":"人口（百人）","rule":"统治","tech":"科技","culture":"文化"}
const TINTS = ["#7fd1c1","#7ea6d8","#d98f80","#b79ade","#dcc07a","#c7db80","#e798bf","#8ed4ed"]
var menu
var world_draft = {}
var work_page
var resident_program = {}
var initial_program = {}
var discard_save
var feature_button
var new_feature_button
var library_button
var species_caption
var world_shelf = preload("res://game/editors/species/world_shelf.gd").new()
var roster_title
var roster_label:
	get: return "世界国家库"
var roster:
	get: return world_draft.bundled
var host
var order
var roster_rows
var rows = {}
var source_id = ""
var draft_id
var initial
var title
var economy_fields
var policy_fields
var origin_hint
var story
var summary_text
var policy_title
var picture_source
var counter
var stats = {}
var basis = preload("res://simulation/economy/world_basis.gd").new()
var skill_fields = GridContainer.new()
var extra_skills = {}
var priority_ids = []
var opening_ap
var species_id = ""
var species_buttons = {}
var species_profiles = {}
var species_sources = {}
var species_grid
var species_scroll
var species_title
var species_origin
var required_primary = ""
var primary
var species_details
var create_species
var adjust_species
const Library = preload("res://game/world/workshop_library.gd")
var library_mode = false
var species_editor = preload("res://game/editors/species/species_editor.gd").new()
var resident_panel = preload("res://game/ui/resident_panel.gd").new()
var summary_box
var population_mix = {}
var add_resident
var only_resident
var replacing_species = ""
var provisional_species = ""
var country_body
var country_foot
var generate_button
var proposal = {}
var proposal_dialog
var proposal_text
var proposal_crest
var proposal_name
var preset
var culture_hint
var sliders = []
var numbers = []
var shares = []
var industry_rows
var production = preload("res://simulation/economy/production.gd").new()
var policy_preview
var terrain
var priority
var preferences = {}
var style
var illustration_id = ""
var artwork = {}
var art_textures = {}
var reset_art = {}
var adjust_art = {}
var croppers = {}
var file_picker
var picking_kind
var prompt_dialog: AcceptDialog
var voice_editor
var narrative_editor
var voice_button
var national_pen
var pen_work = {}
var style_tags
var style_sample
var sample_topic
var sample_label
var extra_voice
var voice = {}
var prompt_kind: OptionButton
var prompt_text: TextEdit
var copy_prompt: Button
var colors = []
var tint
var preview
var flag
var crest_id = ""
var crest_preview
var last_crest = []
var crest_picker = preload("res://game/editors/countries/crest_picker.gd").new()
var choose_crest
var portrait
var seat
var remove_button
var confirm_roster
var save_button
var notice
var discard
var pending
var ready_to_edit = false


enum Step { STORY, SPECIES, STATS, POLICY, ART, VOICE, REVIEW }
const STEPS = ["国家故事","种族","属性","决策与特性","形象","文风","确认保存"]
var tabs = []
var pages = []
var form_scrolls = {}
var step = 0
var shelf
var navigation
var overview
var overview_title
var overview_story
var form
var back
var heading
var edit_button
var previous_button
var next_button
var summary = {}
var review_note
var review_story
var selected_id = ""
var new_button
var batch_panel = preload("res://game/editors/countries/country_batch_panel.gd").new()
var selection = preload("res://game/world/country_selection.gd").new()
var art_labels = {}
var trait_editor = preload("res://game/editors/countries/entity_country_editor.gd").new()
var base_editor = preload("res://game/editors/countries/country_base_editor.gd").new()
var country_base = {}
var feedback = []
var feedback_editor = preload("res://game/editors/tiles/feedback_editor.gd").new()
var feedback_button
var base_buttons = []
var entity_rules = {}
var trait_button
var population_label
var range_hint


func build(parent):
	menu = parent
	host = menu.host
	order = menu.originals.keys()
	color = Color("081821")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var backdrop = TextureRect.new()
	backdrop.texture = menu.default_picture()
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.modulate.a = .235
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var page = host._box(self,true,false,0)
	page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	page.anchor_left = .039
	page.anchor_right = .965
	page.offset_top = 53
	page.offset_bottom = -39
	var head = host._box(page,false,false,17)
	back = menu.plain_button(head,"",leave)
	menu.set_icon(back,"back",36)
	heading = _caption(head,"国家编辑器",44)
	feature_button = menu.plain_button(head,"从特性库选择",_choose_feature.bind(false),17,menu.MINT)
	new_feature_button = menu.plain_button(head,"＋ 新建特性",_choose_feature.bind(true),17,menu.MINT)
	_gap(page,34)
	var body = host._box(page,false,true,46)
	country_body = body
	shelf = _column(body,22)
	_build_roster(shelf)
	navigation = _column(body,22)
	overview = _column(body,45)
	overview_title = _caption(overview,"",30)
	_gap(overview,18)
	_line(overview)
	overview_story = _reader(overview)
	form = _column(body,45)
	_build_form(form)
	_build_preview(_column(body,45))
	_gap(page,22)
	var foot = host._box(page,false,false,36)
	country_foot = foot
	foot.custom_minimum_size.y = 58
	notice = host._label(foot,"",16,"text_dim",true)
	notice.custom_minimum_size.y = 50
	notice.add_theme_color_override("font_color",Color("b4c6ce"))
	notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	remove_button = menu.plain_button(foot,"移出名单",_ask_remove,20,Color("e5b6ac"))
	edit_button = _action(foot,"编辑国家",func(): _request(selected_id))
	previous_button = menu.plain_button(foot,"上一步",func(): _tab(step-1),21)
	next_button = _action(foot,"下一步",func(): _tab(step+1))
	save_button = _action(foot,"新增国家",_save)
	page.add_child(batch_panel)
	batch_panel.build(self,head)
	selection.add_action(batch_panel.actions)
	page.add_child(world_shelf)
	world_shelf.build(self)
	page.add_child(species_editor)
	page.add_child(trait_editor)
	trait_editor.build(self)
	species_editor.build(self,head)
	species_editor.applied.connect(_apply_species)
	species_editor.canceled.connect(_close_species)
	discard = ConfirmationDialog.new()
	discard.title = "有未保存的编辑"
	discard.dialog_text = "放弃对当前国家的修改吗？"
	discard.ok_button_text = "放弃修改"
	discard.cancel_button_text = "继续编辑"
	add_child(discard)
	discard.confirmed.connect(func(): pending.call())
	discard_save = discard.add_button("保存",true,"save")
	discard.custom_action.connect(func(_a):
		discard.hide()
		if species_editor.visible: species_editor._apply()
		else:
			_tab(Step.REVIEW)
			_save())
	add_child(base_editor)
	add_child(feedback_editor)
	base_editor.applied.connect(func(data,values):
		country_base = data
		for key in stats: stats[key].set_value_no_signal(values[key])
		if extra_skills.has("pop") and data.get("属性",{}).has("住房"):
			extra_skills.pop.set_value_no_signal(data["属性"]["住房"]["初值"])
		_preview())


func _action(foot,label,action):
	var button = menu.plain_button(foot,label,action,28,menu.MINT)
	button.add_theme_font_override("font",menu.serif)
	menu.set_icon(button,"forward",34)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.add_theme_constant_override("h_separation",17)
	button.add_theme_color_override("icon_normal_color",menu.MINT)
	button.add_theme_color_override("font_hover_color",Color.WHITE)
	return button


func _reader(col):
	_gap(col,22)
	var reader = TextEdit.new()
	reader.editable = false
	reader.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	reader.size_flags_vertical = SIZE_EXPAND_FILL
	_style_story(reader)
	col.add_child(reader)
	return reader


func _column(parent,weight):
	var col = host._box(parent,true,true,0)
	col.size_flags_stretch_ratio = weight
	return col


func _caption(parent,text,px=21):
	var label = menu._text(parent,text,px,menu.WHITE)
	label.add_theme_font_override("font",menu.serif)
	return label


func _gap(parent,height):
	var gap = Control.new()
	gap.custom_minimum_size.y = height
	parent.add_child(gap)


func _line(parent):
	var line = ColorRect.new()
	line.color = Color("bdd3da50")
	line.custom_minimum_size.y = 1
	parent.add_child(line)


func _build_roster(shelf):
	var types = host._box(shelf)
	types.custom_minimum_size.y = 60
	roster_title = _caption(types,"世界国家库",24)
	roster_title.size_flags_horizontal = SIZE_EXPAND_FILL
	new_button = menu.plain_button(types,"＋ 新建",_request.bind(""),20,menu.MINT)
	selection.build(self,shelf)
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.follow_focus = true
	shelf.add_child(scroll)
	roster_rows = host._box(scroll,true,true,4)
	confirm_roster = ConfirmationDialog.new()
	confirm_roster.cancel_button_text = "取消"
	confirm_roster.confirmed.connect(func(): _remove_country(confirm_roster.get_meta("remove_ids")))
	add_child(confirm_roster)
	var ui = preload("res://game/ui/observer_style.gd")
	ui.dialog(confirm_roster,22)
	ui.button(confirm_roster.get_cancel_button())
	for button in [confirm_roster.get_ok_button(),confirm_roster.get_cancel_button()]:
		button.custom_minimum_size = Vector2(110,40)


func _choice(parent,items):
	var node = _options(parent,items)
	node.add_theme_font_size_override("font_size",19)
	for state in ["normal","hover","focus","pressed"]:
		node.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	node.add_theme_color_override("font_hover_color",menu.MINT)
	node.add_theme_icon_override("arrow",menu.Icons.icon("down",10))
	node.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	return node


func _options(parent,items):
	var node = OptionButton.new()
	for item in items:
		node.add_item(item)
	node.size_flags_horizontal = SIZE_EXPAND_FILL
	node.custom_minimum_size.y = 40
	node.add_theme_stylebox_override("normal",host._style("1b2b35","364858",9))
	parent.add_child(node)
	return node


func _field(parent,hint):
	var field = LineEdit.new()
	field.max_length = Packs.MAX_NAME
	field.placeholder_text = hint
	field.custom_minimum_size.y = 46
	field.add_theme_stylebox_override("normal",host._style("0c171f","344552",10))
	parent.add_child(field)
	return field


# 产业、能力和选址偏好会随世界配置增长。只滚动中栏，页脚和立绘不参与滚动。
func _scroll_form(index):
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.follow_focus = true
	pages[index].add_child(scroll)
	form_scrolls[index] = scroll
	preload("res://game/ui/observer_style.gd").scroll(scroll.get_v_scroll_bar())
	return host._box(scroll,true,true,0)


func _build_form(col):
	for i in STEPS.size():
		var b = menu.plain_button(navigation,STEPS[i],_tab.bind(i),22)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 68
		tabs.append(b)
		_line(navigation)
		pages.append(host._box(col,true,true,0))
	_build_story(pages[Step.STORY])
	_build_species(pages[Step.SPECIES])
	_build_stats(_scroll_form(Step.STATS))
	_build_policy(_scroll_form(Step.POLICY))
	_build_identity(pages[Step.ART])
	_build_voice(pages[Step.VOICE])
	_build_review(pages[Step.REVIEW])


func _tab(index):
	crest_picker.hide()
	step = index
	resident_panel.visible = step == Step.SPECIES
	summary_box.visible = not resident_panel.visible
	for i in tabs.size():
		var active = i == index
		pages[i].visible = active
		var mark = StyleBoxFlat.new()
		mark.bg_color = Color("93e8cf14") if active else Color.TRANSPARENT
		mark.border_color = menu.MINT
		mark.border_width_left = 3 if active else 0
		mark.content_margin_left = 20
		for state in ["normal","hover","focus"]:
			tabs[i].add_theme_stylebox_override(state,mark)
		tabs[i].add_theme_color_override("font_color",menu.MINT if active else menu.WHITE)
	previous_button.visible = step > 0
	next_button.visible = step < Step.REVIEW
	save_button.visible = step == Step.REVIEW
	notice.text = ""
	if step == Step.SPECIES:
		_show_species()
	if step == Step.POLICY: _primary_options()
	_preview()


func _form_row(col,label,height=72):
	var row = host._box(col,false,false,14)
	row.custom_minimum_size.y = height
	_caption(row,label).custom_minimum_size.x = 119
	_line(col)
	return row


func _entry(col,label,hint,callback=_preview):
	var field = _field(_form_row(col,label),hint)
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	field.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	field.add_theme_stylebox_override("focus",host._style("10293266","93e8cf77",0,2))
	field.add_theme_font_size_override("font_size",23)
	field.add_theme_font_override("font",menu.serif)
	field.add_theme_color_override("caret_color",menu.MINT)
	field.text_changed.connect(callback)
	return field


func _build_story(col):
	title = _entry(col,"国家名称","最多八个字")
	summary_text = _entry(col,"国家简介","留空从故事中提取")
	summary_text.max_length = 160
	_gap(col,29)
	var header = host._box(col)
	_caption(header,"国家故事").size_flags_horizontal = SIZE_EXPAND_FILL
	counter = host._label(header,"",15,"text_dim")
	_gap(col,19)
	story = TextEdit.new()
	story.placeholder_text = "这个国家是怎样建立的？居民靠什么生活？他们如何看待邻国？"
	story.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	story.custom_minimum_size.y = 136
	story.size_flags_vertical = SIZE_EXPAND_FILL
	_style_story(story)
	col.add_child(story)
	story.text_changed.connect(_count)
	story.text_changed.connect(_preview)
	_gap(col,16)
	_line(col)
	generate_button = menu.plain_button(col,"一键生成国家和种族",_generate,22,menu.MINT)
	_link_style(generate_button)
	var hint = host._label(col,"可写族名、栖息地和生活习惯，也可指定比例，如「人类 70%，鲛人 30%」。国名留空时一并生成。",16,"text_dim")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _generate():
	notice.text = ""
	proposal = Generator.propose(story.text,title.text)
	if not proposal.has("error"):
		proposal.residents = Generator.read_mix(story.text,species_profiles,proposal.custom_species)
		if proposal.residents.has("error"):
			proposal.error = proposal.residents.error
		elif not proposal.residents:
			var found = _species_named(proposal.custom_species.name)
			if found:
				proposal.residents = {"mix":Residents.replace(population_mix,Residents.largest(population_mix),found),"profiles":{}}
				proposal.reasons = ["沿用已有种族「%s」的设定" % proposal.custom_species.name]
	if proposal.has("error"):
		notice.text = proposal.error
		story.grab_focus()
		return
	if not proposal_dialog:
		proposal_dialog = ConfirmationDialog.new()
		proposal_dialog.title = "国家与种族草稿"
		proposal_dialog.ok_button_text = "采用并编辑"
		proposal_dialog.cancel_button_text = "保留原稿"
		proposal_dialog.exclusive = true
		add_child(proposal_dialog)
		var ui = preload("res://game/ui/observer_style.gd")
		ui.dialog(proposal_dialog,22)
		ui.button(proposal_dialog.get_cancel_button())
		for button in [proposal_dialog.get_ok_button(),proposal_dialog.get_cancel_button()]:
			button.add_theme_font_size_override("font_size",19)
		var col = host._box(proposal_dialog,true,true,12)
		var row = host._box(col,false,false,16)
		proposal_crest = TextureRect.new()
		proposal_crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		proposal_crest.custom_minimum_size = Vector2(58,58)
		row.add_child(proposal_crest)
		proposal_name = _caption(row,"",25)
		_line(col)
		proposal_text = RichTextLabel.new()
		proposal_text.size_flags_vertical = SIZE_EXPAND_FILL
		proposal_text.add_theme_font_size_override("normal_font_size",18)
		proposal_text.add_theme_constant_override("line_separation",5)
		col.add_child(proposal_text)
		_line(col)
		var hint = host._label(col,"本地关键词推荐。未列出的能力仅保留在故事中，采用后仍可修改。",16,"text_dim")
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		proposal_dialog.confirmed.connect(_apply_proposal)
	var stats_row = proposal.stats
	var flags = proposal.field_preferences.keys().map(func(k): return Packs.PREFERENCES[k])
	proposal_name.text = proposal.name if proposal.residents else proposal.name+"　 /　 "+proposal.custom_species.name
	proposal_crest.texture = Packs.crest(proposal.crest_id,proposal.color) if _generate_art() else flag.texture
	proposal_text.clear()
	_proposal_line("初始属性","人口 %d 人" % (stats_row.pop*preset.people_per_point)+_skill_summary(proposal))
	_proposal_line("产业偏好",production.describe(production.target(proposal.industries)))
	_proposal_line("国家决策",basis.policy_summary(proposal.policy)+("　"+"、".join(flags) if flags else ""))
	proposal_text.newline()
	if proposal.residents:
		var options = species_profiles.merged(proposal.residents.profiles)
		var mix = proposal.residents.mix
		var people = Scenarios._allocate(mix,int(stats_row.pop*preset.people_per_point),options)
		for id in mix:
			_proposal_line(options[id].name,Residents.percent(mix[id])+"　%d 人" % people[id])
		proposal.reasons.push_front("按故事指定的种族与比例建国")
	else:
		if population_mix.size() > 1:
			var main = Residents.largest(population_mix)
			_proposal_line("居民构成","替换「%s」的 %s 份额，其余种族保留。" % [species_profiles[main].name,Residents.percent(population_mix[main])])
		for key in proposal.custom_species.traits:
			_proposal_line(Species.library[key].name,Species.describe(Species.library[key]))
		if not proposal.custom_species.traits:
			_proposal_line("种族特性","未识别出特性，可在种族页手动选择。")
	proposal_text.newline()
	_proposal_line("推荐依据","")
	proposal_text.add_text("　·　".join(proposal.reasons) if proposal.reasons else "没有匹配的关键词，先采用均衡开局。")
	proposal_text.scroll_to_line(0)
	proposal_dialog.popup_centered(Vector2i(740,622))


func _proposal_line(label,value):
	proposal_text.push_color(menu.MINT)
	proposal_text.add_text(label)
	proposal_text.pop()
	proposal_text.add_text("　　　" if label.length() == 3 else "　　")
	proposal_text.add_text(value+"\n")


func _generate_art():
	return not source_id and not artwork.has("crest") and crest_id == initial.crest_id and tint == initial.color


func _apply_proposal():
	ready_to_edit = false
	title.text = proposal.name
	if proposal.residents:
		population_mix = proposal.residents.mix.duplicate()
		if provisional_species and not population_mix.has(provisional_species):
			species_profiles.erase(provisional_species)
			species_sources.erase(provisional_species)
		provisional_species = ""
		species_profiles.merge(proposal.residents.profiles)
		for id in proposal.residents.profiles:
			species_sources[id] = "本次草稿"
		species_id = Residents.largest(population_mix)
		_species_list()
	else:
		_add_species(proposal.custom_species,Residents.largest(population_mix))
	for key in stats:
		stats[key].value = proposal.stats[key]
	shares = production.target(proposal.industries)
	_sync()
	_set_policy(proposal)
	if _generate_art():
		crest_id = proposal.crest_id
		_tint(proposal.color)
	ready_to_edit = true
	_tab(Step.SPECIES)
	notice.text = "已生成国家草稿。可以在右侧修改各族比例，或选中一族调整设定。"


func _style_story(field):
	for state in ["normal","focus","read_only"]:
		field.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	field.add_theme_font_size_override("font_size",21)
	field.add_theme_font_override("font",menu.serif)
	field.add_theme_constant_override("line_spacing",10)
	field.add_theme_color_override("caret_color",menu.MINT)
	field.add_theme_color_override("font_color",menu.WHITE)
	field.add_theme_color_override("font_readonly_color",menu.WHITE)


func _build_species(col):
	var header = host._box(col)
	header.custom_minimum_size.y = 56
	species_caption = _caption(header,"本世界种族",17)
	species_caption.size_flags_horizontal = SIZE_EXPAND_FILL
	library_button = menu.plain_button(header,"从种族库选择",_pick_people.bind(false),16,menu.MINT)
	create_species = menu.plain_button(header,"＋ 新建种族",_pick_people.bind(true),16,menu.MINT)
	_gap(col,12)
	species_scroll = ScrollContainer.new()
	species_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	species_scroll.custom_minimum_size.y = 254
	species_scroll.follow_focus = true
	col.add_child(species_scroll)
	species_grid = GridContainer.new()
	species_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	species_grid.columns = 2
	species_grid.add_theme_constant_override("h_separation",12)
	species_grid.add_theme_constant_override("v_separation",6)
	species_scroll.add_child(species_grid)
	_gap(col,12)
	_line(col)
	var row = host._box(col,false,false,12)
	row.custom_minimum_size.y = 66
	species_title = _caption(row,"",23)
	species_title.size_flags_horizontal = SIZE_EXPAND_FILL
	species_title.clip_text = true
	species_origin = host._label(row,"",16,"text_dim")
	adjust_species = menu.plain_button(row,"调整种族",_open_species.bind(false),19,menu.MINT)
	menu.set_icon(adjust_species,"chevron",17)
	adjust_species.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	species_details = RichTextLabel.new()
	species_details.size_flags_vertical = SIZE_EXPAND_FILL
	species_details.add_theme_font_size_override("normal_font_size",18)
	species_details.add_theme_constant_override("line_separation",6)
	col.add_child(species_details)
	var actions = host._box(col,false,false,24)
	only_resident = menu.plain_button(actions,"仅用此族",_only_resident,18)
	only_resident.tooltip_text = "将本国初始居民全部改为此族"
	actions.add_spacer(false)
	add_resident = menu.plain_button(actions,"＋ 加入本国",_join_country,21,menu.MINT)
	actions.custom_minimum_size.y = 58


func _species_named(label):
	for id in species_profiles:
		if species_profiles[id].name == label: return id
	return ""


func _species_list():
	for child in species_grid.get_children():
		species_grid.remove_child(child)
		child.queue_free()
	species_buttons.clear()
	var group = ButtonGroup.new()
	var shown = {}
	# 旧名单可能有不同编号的同名种族。优先展示当前居民，保留原始资料供改名。
	for id in population_mix: shown[species_profiles[id].name] = id
	for key in species_profiles:
		var profile = species_profiles[key]
		if shown.get(profile.name,key) != key: continue
		shown[profile.name] = key
		var b = menu.plain_button(species_grid,profile.name,_select_species.bind(key),20)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 46
		b.clip_text = true
		menu.set_icon(b,"pencil",16)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.tooltip_text = profile.name+"　·　"+species_sources[key]
		b.toggle_mode = true
		b.button_group = group
		b.add_theme_stylebox_override("normal",host._style("0b1e2999","7996a566",2,4))
		b.add_theme_stylebox_override("hover",host._style("254045","93e8cf88",2,4))
		var active = host._style("214342","93e8cf",2,4)
		b.add_theme_stylebox_override("pressed",active)
		b.add_theme_stylebox_override("hover_pressed",active)
		b.add_theme_color_override("font_pressed_color",menu.MINT)
		species_buttons[key] = b
	_select_species(species_id)


func _select_species(key):
	species_id = key
	if species_buttons.has(key): species_buttons[key].button_pressed = true
	if ready_to_edit:
		_show_species()
		_preview()


func _primary_options():
	primary.clear()
	primary.add_item("不限")
	primary.set_item_metadata(0,"")
	for sid in population_mix:
		primary.add_item(species_profiles[sid].name)
		primary.set_item_metadata(primary.item_count-1,sid)
		if sid==required_primary: primary.select(primary.item_count-1)


func _show_species():
	var profile = species_profiles[species_id]
	species_title.text = profile.name
	species_title.tooltip_text = profile.name
	species_origin.text = species_sources[species_id] if species_sources[species_id] in ["本次草稿","种族库副本"] else ("本国副本" if work_page else "本世界")
	species_origin.tooltip_text = species_sources[species_id]
	add_resident.disabled = population_mix.has(species_id) or population_mix.size() >= 100
	add_resident.text = "已加入本国" if population_mix.has(species_id) else "＋ 加入本国"
	only_resident.disabled = population_mix.get(species_id) == Residents.TOTAL
	species_details.clear()
	if profile.description:
		species_details.add_text(profile.description+"\n")
	var fit = Species.effective(profile)
	species_details.push_color(menu.MINT)
	species_details.add_text("环境适应　")
	species_details.pop()
	var deep = "深海耐压 %d" % fit.pressure_limit if Species.Habitat.tolerates(fit,0) else "无法在深海定居"
	species_details.add_text("%s　·　%s\n" % [Species.Habitat.BREATH[fit.breath],deep])
	for key in fit.get("minimums",{}):
		species_details.add_text("%s 需求至少 %d\n" % [key,fit.minimums[key]])
	for key in fit.get("consumption",{}):
		species_details.add_text("%s 每百人年耗 %d　吸收能力 %s\n" % [key,fit.consumption[key],str(fit.get("absorption",{}).get(key,1))])
	var combinations = profile.get("组合",{}).get("特性",{})
	for id in combinations:
		species_details.add_text(id+("　·　已启用" if combinations[id] else "　·　已停用")+"\n")
	for id in Species.Composition.skills(profile):
		var item = Species.resolve(profile,id)
		if item.effect == "narrative":
			species_details.push_color(Color("efd39a"))
			species_details.add_text("文风特性　"+item.name+"　")
			species_details.pop()
			species_details.add_text(Species.describe(item)+"\n")
		else:
			species_details.push_color(menu.MINT)
			species_details.add_text(item.name+"　")
			species_details.pop()
			species_details.add_text(Species.describe(item)+"\n")
	if not profile.traits and not combinations:
		species_details.add_text("尚未选择种族特性。")
	species_details.scroll_to_line(0)
	_reveal_species.call_deferred()


func _reveal_species():
	if species_scroll.is_visible_in_tree() and species_buttons.has(species_id):
		species_scroll.ensure_control_visible(species_buttons[species_id])


func _open_species(create):
	var profile = Species.blank() if create else species_profiles[species_id]
	replacing_species = species_id if not create and population_mix.has(species_id) else ""
	country_body.hide()
	country_foot.hide()
	heading.text = "创建种族" if create else "调整种族"
	back.tooltip_text = "返回种族选择  ·  Esc"
	species_editor.open(profile,species_profiles)
	if create:
		species_editor.explanation.text = "保存国家后，"+world_shelf.SHARE_HINT
	species_editor.confirm_button.text = "确认调整" if replacing_species else "加入本国"


func _close_species():
	if library_mode:
		world_shelf.open(world_shelf.selected)
		return
	species_editor.hide()
	country_body.show()
	country_foot.show()
	heading.text = "新建国家" if source_id == "" else "编辑国家"
	back.tooltip_text = "返回国家名单  ·  Esc"
	_tab(Step.SPECIES)


func _pick_extra(kind):
	menu.pick_work(kind,"选用",_receive_extra.bind(kind))


func _receive_extra(items,kind):
	if items.size()!=1: return "请只选一件作品。"
	var d = items[0]
	match kind:
		"activity": _set_entity_rules(Packs.Behavior.attach(entity_rules,d))
		"pen":
			pen_work = d
			for i in national_pen.item_count:
				if national_pen.get_item_metadata(i)==d.skill: national_pen.select(i)
		"voice": _set_voice(d)
		"accent":
			var profile = species_editor.draft_profile()
			for skill in preload("res://game/world/works.gd").accents():
				profile.traits.erase(skill)
				profile.get("组合",{}).get("技能",{}).erase(skill)
			profile.traits.append(d.skill)
			species_editor.picker.open(profile,species_profiles)
			species_editor._summarize_traits()
			return ""
	_preview()
	return ""


func _pick_people(create):
	menu.pick_work("people","加入本国",_receive_people,create,population_mix.keys())


func _receive_people(items):
	var plan = {"genesis":resident_program.duplicate(true)}
	var profiles = species_profiles.duplicate(true)
	var mix = population_mix.duplicate()
	var added = []
	var placeholder = provisional_species
	for item in items:
		var profile = item.duplicate(true)
		var payload = profile.get("genesis",{})
		profile.erase("genesis")
		var key = Species.key(profile)
		for other in profiles:
			if other!=key and other!=placeholder and profiles[other].name==profile.name:
				return "同名种族资料不同 · %s（%s / %s），请在此基础上新建并修改族名。"%[profile.name,other.right(8),key.right(8)]
		if payload:
			var err = Library.WorldSpecies.References.attach(plan,payload,["species/"+key])
			if err: return profile.name+" · "+err
		if placeholder:
			mix.clear()
			if placeholder!=key: profiles.erase(placeholder)
			placeholder = ""
		if not mix.has(key) and mix.size()>=100: return "每族至少占 1%"
		if not mix: mix[key] = Residents.TOTAL
		else: Residents.append(mix,key)
		profiles[key] = profile
		added.append(key)
	resident_program = plan.genesis
	population_mix = mix
	species_profiles = profiles
	provisional_species = ""
	for key in added: species_sources.get_or_add(key,"种族库副本")
	species_id = added.back()
	_species_list()
	notice.text = "居民已加入，可在右侧调整比例和主体。"
	return ""


func _choose_feature(create):
	menu.pick_work("trait_pack","装配",_mount_traits,create)


func _mount_traits(items):
	var key = "species/"+Species.key(species_editor.initial) if library_mode else "country/"+draft_id
	var result = preload("res://game/world/works.gd").mount(resident_program,key,items)
	if result.error: return result.error
	var styles = []
	for item in items:
		for tid in item.get("mounts",item.traits.keys()):
			var style = item.traits[tid].get("style",{})
			if not style: continue
			if (style.kind=="accent")!=library_mode: return "文风不适用于当前持有者。"
			styles.append(style)
	for style in styles: _receive_extra([style.data],style.kind)
	resident_program = result.pack
	var status = species_editor.notice if library_mode else notice
	status.text = "已装配到当前草稿。"
	return ""


func _join_country():
	Residents.append(population_mix,species_id)
	_show_species()
	_preview()


func _only_resident():
	population_mix = {species_id:Residents.TOTAL}
	_show_species()
	_preview()


func _remove_resident(id):
	Residents.remove(population_mix,id)
	_show_species()
	_preview()


func _set_percentage(id,weight):
	Residents.set_share(population_mix,id,weight)
	_preview()


func _add_species(profile,replace_id):
	provisional_species = ""
	species_id = Species.key(profile)
	species_profiles[species_id] = profile.duplicate(true)
	if not species_sources.has(species_id):
		species_sources[species_id] = "本次草稿"
	if replace_id:
		population_mix = Residents.replace(population_mix,replace_id,species_id)
		if required_primary==replace_id: required_primary = species_id
		if species_id != replace_id and (species_sources[replace_id] == "本次草稿" or species_profiles[replace_id].name == profile.name):
			species_profiles.erase(replace_id)
			species_sources.erase(replace_id)
	else:
		Residents.append(population_mix,species_id)
	_species_list()


func _apply_species(profile):
	if library_mode and work_page:
		work_page.finish_species(profile,resident_program)
		return
	if library_mode:
		world_shelf.apply(profile)
		return
	var id = Species.key(profile)
	for other in species_profiles:
		if species_profiles[other].name != profile.name: continue
		if other == id and species_editor.initial.name: continue
		if species_sources[other]=="本世界" and not work_page:
			species_editor.name_error("本世界已有同名种族，请从世界总览进入「种族」统一修改，或换一个族名加入本国。")
			return
		if other == replacing_species:
			var shared = roster.values().any(func(p): return p.id != source_id and Residents.profiles(p).has(other))
			if not shared: continue
		species_editor.notice.text = "已有同名种族「%s」，请直接选用或换一个名称。" % profile.name
		species_editor.species_name.grab_focus()
		species_editor.species_name.select_all()
		return
	if not replacing_species and population_mix.size() >= 100 and not population_mix.has(id):
		species_editor.notice.text = "每族至少占 1%，请先移出一个种族。"
		return
	# 空世界首个国家的临时居民由玩家创建的第一族接替。
	if replacing_species and id!=replacing_species and resident_program:
		var references = Library.WorldSpecies.References
		var old = "species/"+replacing_species
		var key = "species/"+id
		var updated = references.Pack.extract(resident_program,old)
		var issue = references.Pack.rename_holder(updated,old,key)
		if not issue:
			if work_page:
				var copy = resident_program.duplicate(true)
				issue = references.Pack.rename_holder(copy,old,key)
				if not issue: resident_program = copy
			else:
				var result = references.Pack.merge_pack(resident_program,updated)
				issue = result.error
				if not issue: resident_program = result.pack
		if issue:
			species_editor.name_error(issue)
			return
	_add_species(profile,replacing_species if replacing_species else provisional_species)
	_close_species()
	notice.text = "已更新「%s」，其他居民的比例保持不变。" % profile.name if replacing_species else "「%s」已加入本国。可在右侧调整初始比例。" % profile.name


func _build_review(col):
	seat = _choice(_form_row(col,"保存位置"),[])
	seat.item_selected.connect(func(_i): _update_action())
	_gap(col,16)
	review_note = host._label(col,"",18,"text_dim")
	review_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gap(col,30)
	_caption(col,"国家故事")
	review_story = _reader(col)


func _build_stats(col):
	_base_button(col,0)
	var header = host._box(col)
	_caption(header,"初始属性",23).size_flags_horizontal = SIZE_EXPAND_FILL
	range_hint = host._label(header,"每项 1 – 10，总点数不限",16,"text_dim")
	_gap(col,12)
	var fields = skill_fields
	col.add_child(fields)
	fields.columns = 4
	fields.add_theme_constant_override("v_separation",8)
	for key in LABELS:
		var group = host._box(fields,true,true,8)
		var label = host._label(group,LABELS[key],18)
		if key == "pop": population_label = label
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stats[key] = _stat_input(group)
	_gap(col,8)
	culture_hint = host._label(col,"",16,"text_dim")
	culture_hint.tooltip_text = "年初判定，按比例降低撤守风险。上年因饥荒减员时仍须撤守。"
	economy_fields = host._box(col,true,false,0)
	col = economy_fields
	_gap(col,12)
	_line(col)
	var annual = _form_row(col,"初始行动力",60)
	opening_ap = host._label(annual,"",22)
	opening_ap.add_theme_color_override("font_color",menu.MINT)
	host._label(annual,"在国家基底中调整",16,"text_dim")
	_gap(col,16)
	var section = host._box(col)
	_caption(section,"产业偏好",23).size_flags_horizontal = SIZE_EXPAND_FILL
	host._label(section,"按世界产业分配，合计 100%",16,"text_dim")
	_gap(col,20)
	industry_rows = host._box(col,true,false,0)


func _skill_summary(pack):
	var entries = []
	for key in basis.ordered(): entries.append("%s %d"%[basis.skills[key].name,basis.initial(pack,key)])
	return "　"+"　".join(entries) if entries else ""


func _ability_rows():
	for input in extra_skills.values():
		var group = input.get_parent()
		skill_fields.remove_child(group)
		group.queue_free()
	extra_skills.clear()
	for key in stats:
		if key=="pop": continue
		var group = stats[key].get_parent()
		group.visible = basis.skills.has(key)
		stats[key].min_value = 0
		stats[key].max_value = basis.skills.get(key,{}).get("cap",100)
		if group.visible:
			var label = group.get_child(0)
			label.text = basis.skills[key].name
			label.clip_text = true
			label.tooltip_text = label.text
	for key in basis.ordered():
		if key in Packs.PRIORITIES: continue
		var group = host._box(skill_fields,true,true,8)
		var label = host._label(group,basis.skills[key].name,18)
		label.clip_text = true
		label.tooltip_text = label.text
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var input = _stat_input(group)
		input.min_value = 0
		input.max_value = basis.skills[key].cap
		extra_skills[key] = input
	priority.clear()
	priority_ids = basis.enabled()
	for key in priority_ids: priority.add_item(basis.skills[key].name)
	priority_ids.append("")
	priority.add_item("自主投入" if basis.enabled() else "未开放加点")
	priority.disabled = priority_ids.size()==1


func _industry_rows():
	for child in industry_rows.get_children():
		industry_rows.remove_child(child)
		child.queue_free()
	sliders.clear()
	numbers.clear()
	for i in production.rows.size():
		var line = host._box(industry_rows,false,false,22)
		line.custom_minimum_size.y = 61
		_caption(line,production.names[i],20).tooltip_text = production.recipe(production.rows[i])
		var slider = HSlider.new()
		slider.size_flags_horizontal = SIZE_EXPAND_FILL
		slider.size_flags_vertical = SIZE_SHRINK_CENTER
		slider.step = 1
		slider.editable = production.ids.size()>1
		slider.scrollable = false
		slider.custom_minimum_size.y = 36
		menu.style_slider(slider)
		line.add_child(slider)
		slider.value_changed.connect(_change.bind(i))
		sliders.append(slider)
		var value = host._label(line,"",19)
		value.custom_minimum_size.x = 60
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		numbers.append(value)


func _stat_input(parent):
	var n = SpinBox.new()
	n.min_value = 1
	n.max_value = 10
	n.update_on_text_changed = true
	n.custom_minimum_size.y = 48
	n.get_line_edit().alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.get_line_edit().add_theme_constant_override("minimum_character_width",2)
	n.get_line_edit().add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	n.get_line_edit().add_theme_font_size_override("font_size",22)
	n.value_changed.connect(_preview)
	parent.add_child(n)
	return n


func _base_button(col,section):
	var button = menu.plain_button(col,"国家基底",_edit_base.bind(section),19,menu.MINT)
	_link_style(button)
	base_buttons.append(button)
	_line(col)


func _edit_base(section):
	var p = _pack()
	base_editor.edit(self,p,section)


func _build_policy(col):
	_base_button(col,2)
	feedback_button = menu.plain_button(col,"地块影响",_edit_feedback,19,menu.MINT)
	_link_style(feedback_button)
	_line(col)
	trait_button = menu.plain_button(col,"国家特性",trait_editor.open,21,menu.MINT)
	trait_button.size_flags_horizontal = SIZE_EXPAND_FILL
	trait_button.clip_text = true
	_link_style(trait_button)
	menu.plain_button(col,"从通用实体库选择地区活动",_pick_extra.bind("activity"),17,menu.MINT)
	_line(col)
	origin_hint = host._label(col,"",18,"text_dim")
	origin_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	policy_fields = host._box(col,true,false,0)
	col = policy_fields
	var skills = Packs.pen_skills()
	national_pen = _choice(_form_row(col,"国家文风"),["默认 · 朴素"]+skills.values())
	national_pen.set_item_metadata(0,"")
	for i in skills.size(): national_pen.set_item_metadata(i+1,skills.keys()[i])
	national_pen.item_selected.connect(_preview)
	primary = _choice(_form_row(col,"存续主体族",60),[])
	primary.tooltip_text = "默认不限。指定后，年末该族人数须在全国独居第一，否则国家解散。"
	primary.item_selected.connect(func(i):
		required_primary = primary.get_item_metadata(i)
		_preview())
	policy_title = _entry(col,"国策名称","留空按偏好生成")
	policy_title.max_length = 32
	terrain = _choice(_form_row(col,"地形偏好"),Packs.TERRAINS)
	priority = _choice(_form_row(col,"优先投入"),Packs.PRIORITIES.values())
	terrain.item_selected.connect(_preview)
	priority.item_selected.connect(_preview)
	_gap(col,22)
	for key in Packs.PREFERENCES:
		var toggle = CheckButton.new()
		toggle.text = Packs.PREFERENCES[key]
		toggle.add_theme_font_size_override("font_size",20)
		toggle.add_theme_color_override("font_pressed_color",menu.MINT)
		toggle.custom_minimum_size.y = 56
		toggle.toggled.connect(_preview)
		col.add_child(toggle)
		preferences[key] = toggle
		host._label(col,"地形需求相同时先选沿海地区。" if key == "coastal" else "先比较相邻支援，再考虑地形偏好。",17,"text_dim")
		_gap(col,20)


func _build_voice(col):
	var style_row = host._box(col,false,false,20)
	_caption(style_row,"文风标签",22)
	menu.plain_button(style_row,"选译笔",_pick_extra.bind("pen"),17,menu.MINT)
	menu.plain_button(style_row,"选引语",_pick_extra.bind("voice"),17,menu.MINT)
	_gap(col,12)
	style_tags = _style_text(col,18)
	_line(col)
	_gap(col,12)
	var examples = host._box(col,false,false,12)
	sample_label = _caption(examples,"战报示例",21)
	sample_topic = _options(examples,StylePreview.CASES.map(func(c): return c[0]))
	sample_topic.item_selected.connect(_preview)
	_gap(col,10)
	style_sample = _style_text(col,20)
	style_sample.size_flags_stretch_ratio = 1.3
	_line(col)
	extra_voice = host._box(col,true,false,0)
	voice_button = menu.plain_button(extra_voice,"战报引语与国史题记",_open_voice,20)
	_link_style(voice_button)
	_line(extra_voice)
	var narrative = menu.plain_button(extra_voice,"叙事包",_open_narrative,20)
	_link_style(narrative)
	voice_button.tooltip_text = "为引语和题记另选或编写句式。"
	narrative.tooltip_text = "编辑本机叙事包。新国家需先保存。"


func _style_text(col,px):
	var text = RichTextLabel.new()
	col.add_child(text)
	text.size_flags_vertical = SIZE_EXPAND_FILL
	text.selection_enabled = true
	text.add_theme_font_size_override("normal_font_size",px)
	text.add_theme_constant_override("line_separation",6)
	return text


func _style_preview(pack,settled,national):
	var styles = StylePreview.species_styles(population_mix,species_profiles)
	style_tags.clear()
	for sid in styles:
		var titles = styles[sid].values().map(func(item): return item.name)
		style_tags.push_color(menu.MINT)
		style_tags.add_text("种族　")
		style_tags.pop()
		style_tags.add_text(species_profiles[sid].name+"　"+("、".join(titles) if titles else "默认 · 朴素")+"\n")
	style_tags.push_color(menu.MINT)
	style_tags.add_text("国家　")
	style_tags.pop()
	style_tags.add_text(national+"\n")
	style_tags.push_color(Color("a0b6c1"))
	style_tags.add_text("在「种族」和「决策与特性」调整文风标签。")
	style_tags.pop()
	style_tags.scroll_to_line(0)
	sample_label.text = "战报示例" if settled else "观测示例"
	sample_topic.visible = settled
	extra_voice.visible = settled
	style_sample.clear()
	style_sample.add_text(StylePreview.annual(pack,species_profiles,styles,sample_topic.selected) if settled else StylePreview.observation(entity_rules))
	style_sample.scroll_to_line(0)


func _link_style(b):
	b.custom_minimum_size.y = 62
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	menu.set_icon(b,"chevron",21)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _count():
	var n = story.text.length()
	counter.text = "%d / %d" % [n,Packs.MAX_STORY]
	counter.add_theme_color_override("font_color",Color(host.colors.red if n > Packs.MAX_STORY else host.colors.text_dim))


func _build_preview(col):
	var frame = Control.new()
	frame.custom_minimum_size.y = 205
	frame.size_flags_vertical = SIZE_EXPAND_FILL
	frame.clip_contents = true
	col.add_child(frame)
	portrait = TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	frame.add_child(portrait)
	portrait.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade = TextureRect.new()
	var fade = GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color("05131e00"),Color("05131ee0")])
	fade.fill_to = Vector2.DOWN
	shade.texture = fade
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	shade.offset_top = -109
	crest_preview = TextureRect.new()
	crest_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest_preview.mouse_filter = MOUSE_FILTER_IGNORE
	crest_preview.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	frame.add_child(crest_preview)
	crest_preview.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	crest_preview.offset_left = 18
	crest_preview.offset_right = 84
	crest_preview.offset_top = -81
	crest_preview.offset_bottom = -15
	preview = _caption(frame,"",27)
	preview.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	preview.offset_left = 96
	preview.offset_top = -82
	preview.offset_bottom = -43
	policy_preview = host._label(frame,"",17,"text")
	policy_preview.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	policy_preview.offset_left = 96
	policy_preview.offset_top = -41
	policy_preview.offset_bottom = -14
	policy_preview.add_theme_color_override("font_color",menu.MINT)
	frame.add_child(crest_picker)
	crest_picker.build(menu)
	crest_picker.chosen.connect(_select_crest)
	_gap(col,18)
	summary_box = host._box(col,true,false,0)
	for label in ["居民种族","初始属性","产业偏好","选址偏好","国家文风"]:
		var row = _form_row(summary_box,label,52)
		summary[label] = host._label(row,"",18,"text",true)
		summary[label].text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(resident_panel)
	resident_panel.build(self)
	resident_panel.inspected.connect(_select_species)
	resident_panel.adjusted.connect(_set_percentage)
	resident_panel.removed.connect(_remove_resident)


func _build_identity(col):
	menu._text(col,Packs.Art.REQUIREMENTS,16,menu.MINT)
	host._label(col,"导入后可裁剪、缩放和移动。图片随国家保存。",16,"text_dim")
	_gap(col,10)
	_line(col)
	for kind in ["illustration","crest"]:
		var caption = "背景插画" if kind=="illustration" else "地图国徽"
		var cropper = preload("res://game/ui/image_crop_dialog.gd").new()
		cropper.build(self,kind,caption)
		cropper.applied.connect(_apply_image.bind(kind))
		croppers[kind] = cropper
		var row = host._box(col,false,false,10)
		row.custom_minimum_size.y = 57
		_caption(row,caption)
		if kind == "crest":
			flag = TextureRect.new()
			flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			flag.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			flag.custom_minimum_size.x = 46
			row.add_child(flag)
		art_labels[kind] = host._label(row,"",18,"text",true)
		if kind == "crest":
			choose_crest = menu.plain_button(row,"挑选",_toggle_crests,19,menu.MINT)
			choose_crest.tooltip_text = "从候选图案中选择地图国徽"
			crest_picker.visibility_changed.connect(func():
				preview.visible = not crest_picker.visible
				policy_preview.visible = preview.visible
				crest_preview.visible = preview.visible
				choose_crest.text = "收起" if crest_picker.visible else "挑选")
		adjust_art[kind] = menu.plain_button(row,"调整",_adjust_art.bind(kind),17,menu.MINT)
		var reset = menu.plain_button(row,"移除",_reset_art.bind(kind),17)
		reset.tooltip_text = "移除上传图，恢复原背景" if kind == "illustration" else "移除上传图，恢复原图案"
		reset_art[kind] = reset
		var pick = menu.plain_button(row,"导入",_choose_image.bind(kind),19,menu.MINT)
		menu.set_icon(pick,"upload",20)
		pick.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		pick.add_theme_color_override("icon_normal_color",menu.MINT)
		if kind=="illustration":
			picture_source = _choice(_form_row(col,"公共插画",50),["默认风景"]+order.map(func(id):return menu.originals[id].name))
			picture_source.item_selected.connect(func(i):
				illustration_id = order[i-1] if i else ""
				_reset_art("illustration"))
		menu._text(col,"建议 "+Packs.Art.spec(kind),16,menu.MINT)
		var tip = "主体偏右上，左侧留给菜单，四周留出裁切余量。"
		if kind=="crest": tip = "建议用透明 PNG，图案居中，四边各留一成。不会自动抠图。"
		host._label(col,tip,15,"text_dim").autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_gap(col,12)
		_line(col)
	file_picker = FileDialog.new()
	file_picker.access = FileDialog.ACCESS_FILESYSTEM
	file_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_picker.filters = PackedStringArray([Packs.Art.FILTER])
	add_child(file_picker)
	file_picker.file_selected.connect(_import_image)
	var swatches = _form_row(col,"疆域颜色",65)
	swatches.add_theme_constant_override("separation",6)
	for item in TINTS:
		var b = menu.plain_button(swatches,"",_tint.bind(item))
		b.custom_minimum_size = Vector2(36,36)
		b.size_flags_vertical = SIZE_SHRINK_CENTER
		b.tooltip_text = "国徽底色与地图疆域蒙版　"+item
		colors.append(b)
	style = _choice(_form_row(col,"基础画风",61),order.map(func(k): return menu.catalog.templates[k].get("art_name",menu.originals[k].name)))
	style.tooltip_text = "基础画风只影响绘图提示词，不会更换国徽或背景。"
	style.item_selected.connect(_preview)
	_gap(col,10)
	var prompt = menu.plain_button(col,"生成绘图提示词",_open_prompt,18)
	menu.set_icon(prompt,"pencil",23)
	prompt.alignment = HORIZONTAL_ALIGNMENT_LEFT
	prompt.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	prompt.add_theme_constant_override("h_separation",13)


func _toggle_crests():
	crest_picker.visible = not crest_picker.visible


func _select_crest(key):
	crest_id = key
	croppers.crest.forget()
	artwork.erase("crest")
	art_textures.erase("crest")
	_preview()
	notice.text = "已选择「%s」，保存后生效。" % Packs.Crests.NAMES.get(key,menu.originals.get(key,{}).get("name",""))


func _choose_image(kind):
	crest_picker.hide()
	picking_kind = kind
	file_picker.title = "导入国徽" if kind == "crest" else "导入背景插画"
	file_picker.popup_centered_ratio(0.75)


func _open_narrative():
	if not roster.has(source_id):
		notice.text = "请先保存新国家，再从名单中进入编辑来绑定叙事包。"
		return
	if not narrative_editor:
		narrative_editor = preload("res://game/narrative/narrative_editor.gd").new()
		add_child(narrative_editor)
		narrative_editor.build(self)
	narrative_editor.open(roster[source_id])


func _open_voice():
	if not voice_editor:
		voice_editor = preload("res://game/narrative/voice_editor.gd").new()
		add_child(voice_editor)
		voice_editor.build(self)
		voice_editor.applied.connect(_set_voice)
	voice_editor.open(voice)


func _set_voice(pack):
	voice = pack.duplicate(true)
	voice_button.text = "战报引语与国史题记 · "+voice.get("name","默认")
	_preview()


func _open_prompt():
	if not prompt_dialog:
		prompt_dialog = AcceptDialog.new()
		prompt_dialog.title = "绘图提示词"
		prompt_dialog.ok_button_text = "关闭"
		prompt_dialog.exclusive = true
		add_child(prompt_dialog)
		var body = host._box(prompt_dialog,true,true,12)
		var row = host._box(body,false,false,12)
		host._label(row,"生成用途",17,"gold")
		prompt_kind = _options(row,["地图国徽","画风插画"])
		prompt_kind.item_selected.connect(_show_prompt)
		prompt_text = TextEdit.new()
		prompt_text.editable = false
		prompt_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		prompt_text.size_flags_vertical = SIZE_EXPAND_FILL
		prompt_text.add_theme_stylebox_override("read_only",host._style("0c171f","344552",12))
		prompt_text.add_theme_color_override("font_readonly_color",Color(host.colors.text))
		body.add_child(prompt_text)
		host._label(body,"复制到绘图 AI，生成后回到编辑器导入图片。",16,"text_dim")
		copy_prompt = prompt_dialog.add_button("复制提示词",true,"copy")
		host._paint_button(copy_prompt,true)
		prompt_dialog.custom_action.connect(func(_action):
			if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
				DisplayServer.clipboard_set(prompt_text.text)
				copy_prompt.text = "已复制"
			else:
				prompt_text.grab_focus()
				prompt_text.select_all()
				copy_prompt.text = "请手动复制")
	_show_prompt(prompt_kind.selected)
	prompt_dialog.popup_centered_clamped(Vector2i(760,540),0.9)


func _show_prompt(index):
	var pack = _pack()
	prompt_text.text = Packs.Art.drawing_prompt(pack,"crest" if index == 0 else "illustration",
		menu.catalog.templates[order[style.selected]].art,basis.policy_summary(pack.policy))
	prompt_text.scroll_vertical = 0
	copy_prompt.text = "复制提示词"


func _import_image(path):
	notice.text = croppers[picking_kind].open_file(path)


func _adjust_art(kind):
	crest_picker.hide()
	croppers[kind].adjust(artwork[kind])


func _apply_image(data,texture,kind):
	artwork[kind] = data
	art_textures[kind] = texture
	notice.text = "图片已加入草稿，保存后生效。"
	_preview()


func _reset_art(kind):
	croppers[kind].forget()
	artwork.erase(kind)
	art_textures.erase(kind)
	notice.text = "已移除背景插画。" if kind == "illustration" else "已移除导入的国徽。"
	_preview()


func _tint(item):
	tint = item
	for i in colors.size():
		var selected = TINTS[i] == tint
		var dot = host._style(TINTS[i],"fbfdfb" if selected else "00000000",0,18)
		dot.set_border_width_all(3 if selected else 2)
		var hover = dot.duplicate()
		hover.border_color = menu.MINT
		for state in ["normal","pressed","hover","focus"]:
			colors[i].add_theme_stylebox_override(state,hover if state in ["hover","focus"] else dot)
	_preview()


func _preview(_value = null):
	if not ready_to_edit:
		return
	var pack = _pack()
	var background = menu.illustration_id(pack)
	for b in base_buttons:
		b.text = "国家基底　·　"+_base_summary()
	var settled = Packs.needs_capital(pack)
	feedback_button.text = "地块影响　·　%d 条辖区规律" % feedback.size()
	feedback_button.disabled = not settled
	economy_fields.visible = settled
	policy_fields.visible = settled
	origin_hint.visible = not settled
	origin_hint.text = "「无国土」只设起点，不建都、不占地，不能接管。"
	if not settled and not Packs.Behavior.independent_start(entity_rules,pack.stats.pop):
		origin_hint.text += "没有辖区安置居民，人口可能归零。"
	policy_preview.tooltip_text = "在「决策与特性」页调整地形偏好和优先投入的属性。" if settled else origin_hint.text
	opening_ap.text = "%d 点" % pack.stats.ap
	culture_hint.visible = settled and basis.effects.retreat!="0"
	culture_hint.text = "普通撤守减免（%）　"+basis.effects.retreat
	culture_hint.clip_text = true
	culture_hint.tooltip_text = culture_hint.text
	policy_preview.text = basis.policy_summary(pack.policy)
	portrait.texture = art_textures.get("illustration",menu.default_picture(background))
	art_labels.illustration.text = "已导入" if artwork.has("illustration") else ("内置原画" if background else "默认风景")
	var upload = art_textures.get("crest")
	crest_picker.update_choices(tint,"" if upload else crest_id,upload != null)
	var current = [crest_id,tint,upload]
	if last_crest != current:
		last_crest = current
		if upload:
			flag.texture = Packs.Crests.uploaded(upload,tint)
			art_labels.crest.text = "已导入"
		elif crest_id in order:
			flag.texture = menu.pack_crest({"id":crest_id,"color":tint})
			art_labels.crest.text = "内置"
		else:
			flag.texture = crest_picker.texture(crest_id)
			art_labels.crest.text = Packs.Crests.NAMES[crest_id]
		crest_preview.texture = flag.texture
	for kind in reset_art:
		reset_art[kind].visible = artwork.has(kind)
		adjust_art[kind].visible = artwork.has(kind)
	preview.text = title.text if not title.text.is_empty() else "未命名国家"
	var s = pack.stats
	var counted = Packs.entity_population(pack)
	var count = int(s.pop) if counted else (int(s.pop * preset.people_per_point) if settled else 0)
	var people = Scenarios._allocate(population_mix,count,species_profiles)
	var labels = []
	var details = []
	for id in population_mix:
		var label = species_profiles[id].name
		var pct = Residents.percent(population_mix[id])
		labels.append(label+" "+pct if population_mix.size() > 1 else label)
		details.append("%s　%s　%d %s" % [label,pct,people.get(id,0),"份" if counted else "人"])
	summary["居民种族"].text = "、".join(labels)
	summary["居民种族"].tooltip_text = "\n".join(details)
	if resident_panel.visible:
		resident_panel.refresh(population_mix,species_profiles,count,species_id)
	summary["初始属性"].text = ("人口 %d" % count if counted else "%d 人" % count)+_skill_summary(pack)
	summary["初始属性"].tooltip_text = summary["初始属性"].text
	summary["初始属性"].clip_text = true
	var label = summary["产业偏好"]
	label.text = production.describe(shares)
	label.add_theme_font_size_override("font_size",16 if label.text.length()>20 else 18)
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.tooltip_text = label.text if settled else ""
	var choices = pack.get("field_preferences",{}).keys()
	summary["选址偏好"].text = "、".join(choices.map(func(k): return Packs.PREFERENCES[k])) if choices else "无额外偏好"
	if not settled:
		policy_preview.text = trait_button.text.trim_prefix("国家特性　·　")
		summary["产业偏好"].text = "不参与地区生产"
		summary["选址偏好"].text = "仅选起点，可与别国同区"
		culture_hint.text = "按遗留物的实际份数计人口。" if counted else "无国土，没有地方安置常住居民。"
	national_pen.disabled = not settled
	var styles = []
	if settled and pack.get("national_pen",""): styles.append(Packs.Behavior.library[pack.national_pen].name)
	if pack.has("pen_profile"): styles.append("自编正文")
	for id in Packs.Behavior.STYLES:
		if id in entity_rules.get("traits",[]): styles.append(Packs.Behavior.library[id].name)
	summary["国家文风"].text = "＋".join(styles) if styles else "默认 · 朴素"
	if form.visible and step==Step.VOICE:
		_style_preview(pack,settled,summary["国家文风"].text)
	if form.visible and step == Step.SPECIES:
		notice.text = "点选查看概览，加入后在右侧修改比例。其余份额从名单末尾自动补足。"
	if form.visible and step == Step.REVIEW:
		review_story.text = pack.story if pack.story else "尚未填写国家故事。"
		review_story.text += "\n\n初始人口　%d%s\n" % [count,"" if counted else " 人"]+"\n".join(details)
		if entity_rules: review_story.text += "\n"+trait_button.text
		if country_base: review_story.text += "\n国家基底　"+_base_summary()
		for profile in Residents.profiles(pack).values():
			if profile.description == pack.story: continue
			review_story.text += "\n\n"+Species.summary(profile)+"\n"+profile.description
		_update_action()


func _edit_feedback():
	feedback_editor.edit("国家",feedback,func(rows):
		feedback = rows
		_preview())


func _base_summary():
	if not country_base: return "自定义属性、特性和规律"
	return "%d 属性　%d 特性　%d 规律" % [country_base["属性"].size(),country_base["特性"].size(),country_base["规律"].size()]


func _change(value,i):
	var delta = int(value)-shares[i]
	shares[i] = int(value)
	for j in shares.size():
		if i==j: continue
		var amount = mini(shares[j],delta)
		shares[j] -= amount
		delta -= amount
		if not delta: break
	_sync()
	_preview()


func _sync():
	for i in sliders.size():
		sliders[i].set_value_no_signal(shares[i])
		numbers[i].text = "%d%%" % shares[i]


func _row(p):
	var line = selection.add_row(roster_rows,p)
	var b = menu.plain_button(line,p.name,_browse.bind(p.id),21)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.clip_text = true
	b.tooltip_text = p.name
	b.add_theme_font_override("font",menu.serif)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 49
	b.icon = menu.Icons.icon("knob",9,p.color)
	b.add_theme_constant_override("icon_max_width",17)
	b.add_theme_constant_override("h_separation",10)
	rows[p.id] = b


func open():
	seat.show()
	feature_button.visible = work_page!=null
	new_feature_button.visible = work_page!=null
	species_caption.text = "居民构成" if work_page else "本世界种族"
	resident_program = world_draft.get("genesis",{}).duplicate(true)
	initial_program = resident_program.duplicate(true)
	library_mode = false
	roster_title.text = roster_label
	world_shelf.hide()
	species_editor.world_mode = false
	species_editor.workshop_header.hide()
	species_editor.hide()
	selection.checks.clear()
	show()
	trait_editor.hide()
	country_body.show()
	country_foot.show()
	var plan = world_draft
	production = preload("res://simulation/economy/production.gd").new(plan.get("production",production.defaults()))
	ready_to_edit = false
	basis = host.sim.WorldBasis.new(plan.get("basis",host.sim.WorldBasis.defaults()))
	_ability_rows()
	_industry_rows()
	preset = Scenarios.population_pack()
	for child in roster_rows.get_children():
		roster_rows.remove_child(child)
		child.queue_free()
	rows.clear()
	if roster.is_empty():
		host._label(roster_rows,"名单为空，可新建或批量导入",15,"text_dim")
	for p in roster.values():
		_row(p)
	if not roster.has(selected_id):
		selected_id = "" if roster.is_empty() else roster.keys().front()
	_browse(selected_id)
	_scroll_to_source.call_deferred()


func _set_editing(editing):
	if not editing:
		for cropper in croppers.values(): cropper.forget()
	shelf.visible = not editing
	batch_panel.actions.visible = not editing
	batch_panel.export_button.disabled = roster.is_empty()
	overview.visible = not editing
	crest_preview.visible = editing or not selected_id.is_empty()
	edit_button.visible = not editing and not selected_id.is_empty()
	if editing: remove_button.hide()
	else: selection.refresh()
	navigation.visible = editing
	form.visible = editing
	back.tooltip_text = "返回国家名单  ·  Esc" if editing else "返回世界设定  ·  Esc"
	previous_button.hide()
	next_button.hide()
	save_button.hide()


func _browse(id):
	selected_id = id
	resident_panel.hide()
	summary_box.show()
	_set_editing(false)
	heading.text = "本世界的国家"
	if id.is_empty():
		source_id = ""
		overview_title.text = roster_title.text+"为空"
		overview_story.text = "点「＋ 新建」创建国家，或导入已保存的国家名单。"
		portrait.texture = menu.world_picture
		summary_box.hide()
		preview.text = ""
		policy_preview.text = ""
		notice.text = world_save_hint()
		return
	var pack = roster[id]
	_load(pack)
	overview_title.text = pack.name
	overview_story.text = pack.story if pack.story else "尚未填写国家故事。"
	if country_base: overview_story.text += "\n\n国家基底　"+_base_summary()
	overview_story.scroll_vertical = 0
	notice.text = "居民取自本世界的种族。"+world_save_hint()



func world_save_hint():
	return "返回后点「保存世界」保留修改。"


func _scroll_to_source():
	if rows.has(source_id):
		roster_rows.get_parent().ensure_control_visible(rows[source_id])
	else:
		roster_rows.get_parent().scroll_vertical = 0


func _update_action():
	var target = seat.get_selected_metadata()
	if target == "":
		save_button.text = "新增国家"
		review_note.text = "将「%s」加入名单末尾。" % preview.text
	elif target == source_id:
		save_button.text = "保存国家"
		review_note.text = "更新「%s」，保留原来的名单位置。" % roster[target].name
	else:
		save_button.text = "替换所选国家"
		review_note.text = "「%s」将替换「%s」，已有对局不受影响。" % [preview.text,roster[target].name]
	if work_page:
		save_button.text = "保存国家"
		review_note.text = "保存国家及实际居民的初值、特性和规律。"
		seat.hide()
	if origin_hint.visible: review_note.text += " "+origin_hint.text


func _request(id):
	if changed():
		ask_discard(_switch.bind(id))
	else:
		_switch(id)


func _switch(id):
	_set_editing(true)
	heading.text = "新建国家" if id == "" else "编辑国家"
	if id == "":
		var p = menu.catalog.new_country.duplicate(true)
		p.style = order[roster.size() % order.size()]
		var used = roster.values().map(func(pack): return pack.color)
		p.color = TINTS[roster.size() % TINTS.size()]
		for item in TINTS:
			if item not in used:
				p.color = item
				break
		_load(p)
	else:
		_load(roster[id])
	_tab(Step.STORY)


func _load(p):
	for scroll in form_scrolls.values(): scroll.scroll_vertical = 0
	resident_program = world_draft.get("genesis",{}).duplicate(true)
	initial_program = resident_program.duplicate(true)
	for cropper in croppers.values(): cropper.forget()
	crest_picker.hide()
	get_viewport().gui_release_focus()
	ready_to_edit = false
	source_id = p.id
	required_primary = p.get("required_primary","")
	country_base = p.get("country_base",{}).duplicate(true)
	feedback = p.get("feedback",[]).duplicate(true)
	if not country_base: country_base = Packs.Base.standard(p,Packs.needs_capital(p),Packs.per_region)
	draft_id = p.id if roster.has(p.id) else Packs.new_id()
	illustration_id = menu.illustration_id(p)
	picture_source.select(order.find(illustration_id)+1)
	if p.has("crest_id") or Packs.personal(p.id) or p.has("entity_rules"):
		crest_id = Packs.Crests.for_pack(p)
	else:
		crest_id = Packs.Crests.suggest(roster)
	title.text = p.name
	story.text = p.story
	summary_text.text = p.get("flavor","") if source_id else ""
	_count()
	_collect_species()
	provisional_species = ""
	if source_id:
		population_mix = Residents.weights(p)
	else:
		if not species_profiles:
			var profile = Species.blank()
			profile.name = "新种族"
			var key = Species.key(profile)
			species_profiles[key] = profile
			species_sources[key] = "本次草稿"
			provisional_species = key
		population_mix = {species_profiles.keys().front():Residents.TOTAL}
	species_id = Residents.largest(population_mix)
	_species_list()
	_set_policy(p)
	style.select(order.find(p.style))
	var chosen_pen = p.get("national_pen","")
	pen_work = {"skill":chosen_pen}
	if p.has("pen_profile"): pen_work.profile = p.pen_profile.duplicate(true)
	for i in national_pen.item_count:
		if national_pen.get_item_metadata(i)==chosen_pen: national_pen.select(i)
	sample_topic.select(0)
	_set_voice(p.get("voice",{}))
	artwork = p.get("artwork",{}).duplicate()
	art_textures.clear()
	for kind in artwork:
		art_textures[kind] = Packs.Art.texture(p,kind)
	seat.clear()
	seat.add_item("追加到末尾")
	seat.set_item_metadata(0,"")
	for cid in roster:
		seat.add_item(("更新 " if cid == p.id else "替换 ")+roster[cid].name)
		seat.set_item_metadata(seat.item_count-1,cid)
	seat.select(roster.keys().find(p.id)+1)
	# 旧国家只在编辑副本补全技能，不改写已封存的回放。
	var component = p.get("entity_rules",{}).duplicate(true)
	if not Packs.needs_capital(p) and Packs.Behavior.LANDLESS not in component.traits:
		component.traits.append(Packs.Behavior.LANDLESS)
	_set_entity_rules(component)
	for k in stats:
		stats[k].value = p.stats[k]
	shares = production.target(p.industries)
	_sync()
	for key in rows:
		var selected = key == p.id
		rows[key].add_theme_color_override("font_color",menu.MINT if selected else menu.WHITE)
	_tint(p.color)
	initial = _pack()
	ready_to_edit = true
	_preview()


func _set_entity_rules(component):
	entity_rules = JSON.parse_string(JSON.stringify(component))
	var skill = Packs.Behavior.entity_trait({"country":entity_rules})
	var landless = Packs.Behavior.LANDLESS in entity_rules.get("traits",[])
	var label = skill.get("name",entity_rules.get("deposit",{}).get("name",""))
	if landless: label = "无国土"+(" · "+label if label else "")
	trait_button.text = "国家特性　·　"+(label if label else "未选择")
	var counted = entity_rules.get("deposit",{}).get("population",false)
	population_label.text = "人口（份）" if counted else LABELS.pop
	range_hint.text = "能力初值可为 0，上限由世界定义"
	stats.pop.min_value = 0 if landless else 1


func _set_policy(p):
	var automatic = Packs.make_policy(p.policy[1],p.policy[2],basis.skills)[0]
	policy_title.text = p.policy[0] if p.policy[0]!=automatic and p.get("id","") else ""
	terrain.select(Packs.TERRAINS.find(p.policy[1]))
	priority.select(priority_ids.find(basis.favorite(p.policy)))
	for key in extra_skills:
		extra_skills[key].value = basis.initial(p,key)
	var enabled = Packs.preferences(p) if p.has("id") else p.field_preferences
	for key in preferences:
		preferences[key].button_pressed = enabled.has(key)


# 保存国家时统一从故事和国家基底派生展示用的字段。
static func complete_draft(pack,default_ap):
	pack.story = pack.story.strip_edges()
	var flavor = pack.story.replace("\n"," ")
	if flavor.length() > 54:
		var stop = flavor.left(54).rfind("。")
		flavor = flavor.left(stop+1) if stop >= 12 else flavor.left(52)+"…"
	pack.flavor = flavor
	pack.stats.ap = Packs.Base.Core.opening_ap(pack,default_ap)
	return pack


func _pack():
	var attributes = {}
	for key in stats:
		attributes[key] = int(stats[key].value)
	var pack = {"schema":1,"id":draft_id,"name":title.text.strip_edges(),"stats":attributes,
		"story":story.text,"color":tint,
		"style":order[style.selected],"industries":production.preferences(shares),
		"policy":Packs.make_policy(Packs.TERRAINS[terrain.selected],priority_ids[priority.selected],basis.skills)}
	Residents.write(pack,population_mix,species_profiles,Packs.SPECIES)
	if population_mix.has(required_primary): pack.required_primary = required_primary
	if country_base: pack.country_base = country_base.duplicate(true)
	for key in extra_skills:
		var n = int(extra_skills[key].value)
		if key=="pop" and country_base.get("属性",{}).has("住房"):
			pack.country_base["属性"]["住房"]["初值"] = n
		else:
			pack.get_or_add("initial_skills",{})[key] = n
	if feedback: pack.feedback = feedback.duplicate(true)
	if entity_rules: pack.entity_rules = entity_rules.duplicate(true)
	if Packs.needs_capital(pack): pack.national_pen = national_pen.get_selected_metadata() if national_pen.selected>0 else ""
	if pack.get("national_pen","") and pen_work.get("skill")==pack.national_pen and pen_work.has("profile"):
		pack.pen_profile = pen_work.profile.duplicate(true)
	pack.crest_id = crest_id
	if illustration_id:
		pack.illustration_id = illustration_id
	if not artwork.is_empty():
		pack.artwork = artwork.duplicate()
	if not voice.is_empty():
		pack.voice = voice.duplicate(true)
	var enabled = {}
	for key in preferences:
		if preferences[key].button_pressed:
			enabled[key] = true
	pack.field_preferences = enabled
	complete_draft(pack,host.sim.initial_action_points())
	if summary_text.text.strip_edges(): pack.flavor = summary_text.text.strip_edges()
	if policy_title.text.strip_edges(): pack.policy[0] = policy_title.text.strip_edges()
	return pack


func changed():
	if species_editor.changed():
		return true
	if not form.visible:
		return false
	for field in stats.values()+extra_skills.values():
		if field.get_line_edit().has_focus():
			field.apply()
	return _pack() != initial or resident_program!=initial_program


func ask_discard(action,message="放弃对当前国家的修改吗？"):
	discard_save.visible = work_page!=null
	discard.dialog_text = message
	pending = action
	discard.popup_centered()


func leave():
	if feedback_editor.visible:
		feedback_editor.cancel()
		return
	if base_editor.visible:
		base_editor.cancel()
		return
	if batch_panel.visible:
		batch_panel.cancel()
		return
	if trait_editor.visible:
		trait_editor.close()
		return
	if work_page and not species_editor.picker.creator.visible and (library_mode or not species_editor.visible):
		if changed() or resident_program!=initial_program: ask_discard(work_page.cancel_native,"放弃当前作品的未保存修改？")
		else: work_page.cancel_native()
		return
	if species_editor.visible:
		if species_editor.picker.creator.visible:
			species_editor.picker.close_creator()
			return
		if species_editor.changed():
			ask_discard(_close_species,"放弃当前种族草稿吗？" if library_mode else "放弃本次种族调整，返回种族选择页吗？国家草稿会保留。")
		else:
			_close_species()
		return
	if crest_picker.visible:
		crest_picker.hide()
		return
	if not form.visible:
		_exit_editor()
	elif changed():
		ask_discard(_browse.bind(selected_id))
	else:
		_browse(selected_id)


func _exit_editor():
	hide()
	menu.finish_edit()


func _ask_remove(ids=null):
	if ids != null:
		var count = ids.size()
		var remaining = roster.size()-count
		confirm_roster.title = "批量移除"
		var question = "确定移除选中的 %d 国吗？移除后还剩 %d 国。" % [count,remaining]
		if not remaining: question = "确定清空%s吗？将移除全部 %d 国。" % [roster_label,count]
		confirm_roster.dialog_text = question+"\n已有对局不受影响。如需保留这些国家，请先导出名单。"
		confirm_roster.ok_button_text = "确认移除" if remaining else "确认清空"
	else:
		if not roster.has(source_id): return
		ids = [source_id]
		confirm_roster.title = "移出名单"
		confirm_roster.dialog_text = "将「%s」移出%s？\n已有对局不受影响。如需保留这些国家，请先导出名单。" % [roster[source_id].name,roster_label]
		confirm_roster.ok_button_text = "移出"
	confirm_roster.dialog_text += preload("res://game/world/world_references.gd").note(world_draft,ids.map(func(id):return "country/"+id))
	confirm_roster.set_meta("remove_ids",ids)
	confirm_roster.popup_centered()
	confirm_roster.get_cancel_button().grab_focus()


func _apply_roster(countries,selected,previous=""):
	if countries.size()>512:
		notice.text = "世界国家库最多可保存 512 国。"
		return false
	var draft = world_draft.duplicate(true)
	var issue = Library.WorldSpecies.collect(draft,countries)
	if not issue and resident_program and form.visible:
		for sid in Residents.profiles(countries[selected]):
			var key = "species/"+sid
			var part = Library.WorldSpecies.References.Pack.extract(resident_program,key)
			if not part.objects: continue
			issue = Library.WorldSpecies.References.attach(draft,part,[key])
			if issue: break
	if not issue: issue = preload("res://game/world/world_references.gd").roster(draft,countries,previous,selected)
	if issue:
		notice.text = issue
		return false
	world_draft.merge(draft,true)
	selected_id = selected
	return true


func _remove_country(ids=null):
	var countries = roster.duplicate()
	if ids == null: ids = [source_id]
	for cid in ids: countries.erase(cid)
	var next = selected_id if countries.has(selected_id) else ""
	if not next and countries: next = countries.keys().front()
	if _apply_roster(countries,next):
		open()
		notice.text = "已移除 %d 国，%s共 %d 国。" % [ids.size(),roster_label,countries.size()]


func _save():
	if not form.visible or step != Step.REVIEW:
		return
	var edited = changed()
	var p = _pack()
	var target = seat.get_selected_metadata()
	if source_id in roster and not edited:
		p = roster[source_id].duplicate(true)
	if roster.has(p.id) and target != p.id:
		p.id = Packs.new_id()
	var error_text = Packs.problem(p,order)
	if error_text:
		if p.name.is_empty() or p.story.length() > Packs.MAX_STORY:
			_tab(Step.STORY)
			(title if p.name.is_empty() else story).grab_focus()
		elif p.has("population_mix") or p.has("custom_species"):
			_tab(Step.SPECIES)
		notice.text = error_text
		return
	for cid in roster:
		if cid != target and roster[cid].name.strip_edges() == p.name.strip_edges():
			_tab(Step.STORY)
			title.grab_focus()
			notice.text = "名单中已有同名国家，请换一个名称。"
			return
	var countries = {}
	for cid in roster:
		if cid == target:
			countries[p.id] = p
		else:
			countries[cid] = roster[cid]
	if target == "":
		countries[p.id] = p
	var conflict = Packs.species_conflict(countries)
	if conflict:
		_tab(Step.SPECIES)
		notice.text = conflict
		return
	if work_page:
		work_page.finish_country(p,resident_program)
		return
	if not _apply_roster(countries,p.id,target): return
	open()
	notice.text = "已应用「%s」。" % p.name + world_save_hint()


func _collect_species():
	species_profiles.clear()
	species_sources.clear()
	for country in roster.values():
		var custom = Residents.profiles(country)
		for id in custom:
			if species_sources.has(id): continue
			species_profiles[id] = custom[id]
			species_sources[id] = "来自「%s」" % country.name
	for row in world_draft.get("world_species",{}).values():
		var id = Species.key(row.profile)
		species_profiles[id] = row.profile
		species_sources[id] = "本世界"


func open_library():
	_collect_species()
	library_mode = true
	country_body.hide()
	country_foot.hide()
	batch_panel.actions.hide()
	species_editor.world_mode = true
	world_shelf.open()
