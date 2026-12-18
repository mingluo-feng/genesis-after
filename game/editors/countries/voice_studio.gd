extends CanvasLayer
## 同一份封存摘录只换译笔。研究台保存试稿，工坊带回所选作品，两者都不改随附国家。
const Design = preload("res://text_core/voice_design.gd")
const Files = preload("res://game/game_files.gd")
const Packs = preload("res://simulation/countries/civilizations.gd")
const Editions = preload("res://text_core/editions.gd")
const INK = Color("183d3b")
const GREEN = Color("12685c")
const MUTED = Color("516d68")
const PAPER = Color("fffefa")
const DRAFT = "user://translator_lab/five_voices.json"
const FILL = Control.SIZE_EXPAND_FILL
var samples
var countries = {}
var drafts = {}
var selected = ""
var inputs = {}
var outputs = {}
var rows = {}
var listing
var buttons = {}
var compare
var original
var topic
var source_label
var section
var active_sample = -1
var heading
var hint
var commit
var evidence
var source_text
var callback
var loading = false
var skills


func _skin(color,x=14,y=10):
	var s = StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(9)
	s.content_margin_left = x
	s.content_margin_right = x
	s.content_margin_top = y
	s.content_margin_bottom = y
	return s


func _box(parent,vertical=false,gap=10):
	var box = VBoxContainer.new() if vertical else HBoxContainer.new()
	parent.add_child(box)
	box.add_theme_constant_override("separation",gap)
	return box


func _panel(parent,color=PAPER,x=16,y=12):
	var box = PanelContainer.new()
	parent.add_child(box)
	box.add_theme_stylebox_override("panel",_skin(color,x,y))
	return box


func _label(parent,value,px=18,color=INK,wrap=false):
	var node = Label.new()
	parent.add_child(node)
	node.text = value
	node.add_theme_font_size_override("font_size",px)
	node.add_theme_color_override("font_color",color)
	node.add_theme_constant_override("line_spacing",4)
	if wrap:
		node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		node.size_flags_horizontal = FILL
	return node


func _paint(button,active=false):
	button.add_theme_stylebox_override("normal",_skin(GREEN if active else Color("dfebe5"),13,9))
	button.add_theme_stylebox_override("hover",_skin(Color("247969") if active else Color("cbe2d7"),13,9))
	button.add_theme_stylebox_override("pressed",_skin(GREEN,13,9))
	button.add_theme_color_override("font_color",Color.WHITE if active else GREEN)
	button.add_theme_color_override("font_hover_color",Color.WHITE if active else INK)
	button.add_theme_color_override("font_pressed_color",Color.WHITE)


func _button(parent,value,action,active=false):
	var b = Button.new()
	parent.add_child(b)
	b.text = value
	b.pressed.connect(action)
	_paint(b,active)
	return b


func _choice(parent,labels,action):
	var b = OptionButton.new()
	parent.add_child(b)
	for title in labels: b.add_item(title)
	b.item_selected.connect(action)
	b.fit_to_longest_item = false
	b.size_flags_horizontal = FILL
	b.add_theme_constant_override("modulate_arrow",1)
	_paint(b)
	return b


func _scroll(parent):
	var scroll = ScrollContainer.new()
	parent.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = FILL
	scroll.size_flags_horizontal = FILL
	var box = _box(scroll,true,9)
	box.size_flags_horizontal = FILL
	return box


func _field(parent,key,title,height=0):
	_label(parent,title,16,MUTED)
	var n = TextEdit.new() if height else LineEdit.new()
	parent.add_child(n)
	n.size_flags_horizontal = FILL
	n.add_theme_stylebox_override("normal",_skin(Color("eef3ee"),10,7))
	n.add_theme_color_override("font_color",INK)
	n.add_theme_color_override("caret_color",GREEN)
	if height:
		n.custom_minimum_size.y = height
		n.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		n.text_changed.connect(_changed)
	else:
		n.max_length = Design.LIMITS[key]
		n.text_changed.connect(_changed)
	inputs[key] = n


func open(work={},on_apply=Callable()):
	layer = 40
	callback = on_apply
	skills = Packs.pen_skills()
	var world = JSON.parse_string(FileAccess.get_file_as_string(Files.path("data/worlds/无名之地.json")))
	samples = JSON.parse_string(FileAccess.get_file_as_string(Files.path("data/history/voice_samples.json")))
	samples.samples.append_array(JSON.parse_string(FileAccess.get_file_as_string(Files.path("data/history/voice_chapters.json"))))
	if world is Dictionary:
		for nation in world.data.bundled.values():
			var skill = nation.get("national_pen","")
			if skill in Design.BASE: countries[skill] = nation.name
	for skill in Design.BASE:
		if not countries.has(skill): countries[skill] = skills[skill]
		drafts[skill] = Design.preset(skill)
	if not callback.is_valid() and FileAccess.file_exists(DRAFT):
		var saved = JSON.parse_string(FileAccess.get_file_as_string(DRAFT))
		if saved is Dictionary:
			for skill in drafts:
				if saved.has(skill) and not Design.problem(saved[skill]): drafts[skill] = saved[skill]
	if work.has("profile"): drafts[work.skill] = work.profile.duplicate(true)
	var root = _panel(self,Color("edf0e9"),28,19)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = Theme.new()
	root.theme.default_font_size = 17
	var font = SystemFont.new()
	font.font_names = ["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"]
	root.theme.default_font = font
	var col = _box(root,true,13)
	var top = _box(col)
	_label(top,"五国同题",29,GREEN)
	_label(top,"同一份底稿，只换国家译笔",17,MUTED).size_flags_horizontal = FILL
	var files = FileDialog.new()
	add_child(files)
	files.access = FileDialog.ACCESS_FILESYSTEM
	files.filters = PackedStringArray(["*.json ; 国家译笔"])
	files.file_selected.connect(func(path):_exchange(path,files.file_mode==FileDialog.FILE_MODE_SAVE_FILE))
	_button(top,"导出译笔",_choose_file.bind(files,true))
	_button(top,"导入译笔",_choose_file.bind(files,false))
	commit = _button(top,"带回所选译笔" if callback.is_valid() else "保存五国试稿",_save,true)
	_button(top,"返回",close)
	var main = _box(col,false,18)
	main.size_flags_vertical = FILL
	var left = _box(main,true,10)
	left.size_flags_horizontal = FILL
	var page = _box(_panel(left,Color("153e3c"),20,14),true,6)
	var bar = _box(page)
	source_label = _label(bar,"",16,Color("b4ddd0"),true)
	topic = _choice(bar,samples.samples.map(func(s):return s.kind+" · "+s.topic if s.kind!="年报" else "第%d年 · %s"%[s.year,s.topic]),_refresh)
	topic.custom_minimum_size.x = 205
	section = _choice(bar,["全文"],_refresh)
	section.custom_minimum_size.x = 145
	compare = _button(bar,"看内置稿",_toggle)
	compare.toggle_mode = true
	_button(bar,"查出处",_evidence)
	original = _label(page,"",20,PAPER,true)
	original.max_lines_visible = 4
	listing = _scroll(left)
	for skill in countries:
		rows[skill] = _panel(listing,PAPER,14,12)
		var line = _box(rows[skill],false,16)
		var by = _box(line,true,4)
		by.custom_minimum_size.x = 166
		var select = _button(by,countries[skill],_select.bind(skill))
		buttons[skill] = select
		select.tooltip_text = "编辑这支译笔"
		_label(by,skills[skill],15,MUTED)
		outputs[skill] = _label(line,"",18,INK,true)
	var right = _panel(main,PAPER,19,15)
	right.custom_minimum_size.x = 440
	var editor = _box(right,true,10)
	var head = _box(editor)
	heading = _label(head,"",21,GREEN)
	heading.size_flags_horizontal = FILL
	_button(head,"还原本国",_reset)
	var fields = _scroll(editor)
	var r = _box(fields)
	for key in ["speaker","rhythm","focus"]:
		var cell = _box(r,true,5)
		cell.size_flags_horizontal = FILL
		if key=="speaker": _field(cell,key,"自称")
		else:
			_label(cell,"断句" if key=="rhythm" else "关注点",16,MUTED)
			inputs[key] = _choice(cell,Design.RHYTHMS if key=="rhythm" else Design.FOCUS,_changed)
	_field(fields,"frame","篇首排版　填入 {正文}，可加 {自称}",74)
	_field(fields,"words","用词　每行一组「原词→新说法」",184)
	_field(fields,"up","顺利时的收尾")
	_field(fields,"down","受挫时的收尾")
	hint = _label(col,"",16,MUTED,true)
	evidence = AcceptDialog.new()
	root.add_child(evidence)
	evidence.title = "封存实录 · 摘录"
	source_text = TextEdit.new()
	source_text.editable = false
	source_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	evidence.add_child(source_text)
	_select(work.get("skill",countries.keys()[0]))


func _input(event):
	if event.is_action_pressed("ui_cancel") and not evidence.visible:
		get_viewport().set_input_as_handled()
		close()


func close():
	queue_free()


func _select(skill):
	selected = skill
	loading = true
	for key in inputs:
		var n = inputs[key]
		var value = drafts[skill][key]
		if n is OptionButton:
			n.select((Design.RHYTHMS if key=="rhythm" else Design.FOCUS).find(value))
		else: n.text = value
	inputs.words.scroll_vertical = 0
	loading = false
	heading.text = countries[skill]+" · 正文"
	_refresh()
	_reveal.call_deferred(skill)


func _reveal(skill):
	await get_tree().process_frame
	if is_inside_tree() and selected==skill:
		listing.get_parent().ensure_control_visible(rows[skill])


func _changed(_value=null):
	if loading: return
	compare.button_pressed = false
	for key in inputs:
		var n = inputs[key]
		drafts[selected][key] = n.get_item_text(n.selected) if n is OptionButton else n.text
	_refresh()


func _toggle():
	_refresh()


func _refresh(_index=0):
	var sample = samples.samples[topic.selected]
	if active_sample!=topic.selected:
		active_sample = topic.selected
		section.clear()
		section.add_item("全文")
		for title in sample.get("titles",[]): section.add_item("%d · %s"%[section.item_count,title])
		section.visible = section.item_count>1
		section.select(1 if section.visible else 0)
		listing.get_parent().scroll_vertical = 0
	source_label.text = sample.get("source_label",samples.world+"   /   "+samples.country+"实录")
	var index = section.selected-1
	original.text = sample.text.split("\n\n")[index] if index>=0 else sample.text
	if section.visible and index<0:
		original.text = sample.topic+"　·　共%d段，选择段落可对照底稿与五国译文。"%sample.titles.size()
	compare.text = "回到试稿" if compare.button_pressed else "看内置稿"
	var error = ""
	for skill in drafts:
		var active = skill==selected
		var draft = drafts[skill]
		var issue = Design.problem(draft)
		if issue and (active or not callback.is_valid()): error = countries[skill]+" · "+issue
		var pair = Editions.for_reader("",skill)
		if not compare.button_pressed: pair = pair.merged({"profile":draft})
		if issue and not compare.button_pressed:
			outputs[skill].text = issue
		else:
			var result = Editions.render(pair,sample)
			var parts = Editions.paragraphs(result,sample.titles.size()) if index>=0 else []
			outputs[skill].text = result.text if index<0 else (parts[index] if parts.size()==sample.titles.size() else "段落无法对齐，请切换到全文。")
		rows[skill].add_theme_stylebox_override("panel",_skin(Color("d9eee4") if active else PAPER,14,12))
		_paint(buttons[skill],active)
	commit.disabled = not error.is_empty()
	hint.add_theme_color_override("font_color",Color("a14533") if error else MUTED)
	hint.text = error if error else "点击国名切换。"+("带回后在文风库保存作品，再加入世界。" if callback.is_valid() else "试稿只在研究台保存。导出的文件可在文风库导入。")
	if not error and sample.kind=="国史": hint.text = "国史沿用原译笔分段。试试修改自称，或在用词栏加一行，把左边译文中的词换掉。先报人数只用于战报。"
	if not error and sample.kind=="国史长篇": hint.text = "整卷保留长篇译笔的卷题、正文与回帖。可改自称、断句、排版，或追加长篇里出现的用词。"
	if compare.button_pressed: hint.text = "当前为内置译笔。修改设置后自动回到试稿。"
	if not error and sample.world=="截图摘录": hint.text += "　仅含截图可见的五楼，沿用原帖纪年和引句。"


func _reset():
	compare.button_pressed = false
	drafts[selected] = Design.preset(selected)
	_select(selected)


func _work():
	return {"skill":selected,"profile":drafts[selected].duplicate(true)}


func _choose_file(files,saving):
	if saving and Design.problem(drafts[selected]): return
	files.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	files.current_file = countries[selected]+" · 正文试稿.json" if saving else ""
	files.popup_centered_ratio(.75)


func _exchange(path,saving):
	var transfer = preload("res://game/ui/work_transfer.gd")
	if saving:
		var label = countries[selected]+" · 正文试稿"
		var error = transfer.Library.write_text(path,transfer.encode("pen",{label:_work()}))
		hint.text = error if error else "已导出「"+label+"」。"
		return
	var file = FileAccess.open(path,FileAccess.READ)
	if file and file.get_length()<=transfer.LIMIT:
		var json = JSON.new()
		if json.parse(file.get_as_text())==OK:
			var data = json.data
			if data is Dictionary and data.get("kind")=="pen" and data.get("version",1)==1 and data.get("format",1)==1 and data.get("works") is Dictionary and data.works.size()==1:
				var work = data.works.values()[0]
				if work is Dictionary and work.get("skill") in drafts and not Design.problem(work.get("profile")):
					drafts[work.skill] = work.profile.duplicate(true)
					compare.button_pressed = false
					_select(work.skill)
					return
	hint.text = "请选择一件含正文设置的国家译笔。原试稿已保留。"


func _save():
	if commit.disabled: return
	if callback.is_valid():
		callback.call(_work())
		close()
		return
	var file = FileAccess.open(DRAFT,FileAccess.WRITE)
	if not file:
		hint.text = "无法写入试稿，当前修改仍保留。"
		return
	file.store_string(JSON.stringify(drafts,"  ",false))
	file.close()
	hint.text = "已保存五国试稿。重新打开五国同题时自动载入。"


func _evidence():
	var sample = samples.samples[topic.selected]
	var notes = sample.evidence
	evidence.title = "连年开图 · 截图原文（仅可见五楼）" if sample.world=="截图摘录" else "封存实录 · 摘录"
	var ids = notes.keys()
	if section.selected>0:
		var i = section.selected-1
		ids = sample.passages[i].sources if sample.has("passages") else [sample.refs[i]]
	var lines = []
	for id in ids: lines.append("〔"+id+"〕\n"+notes[id])
	source_text.text = "\n\n".join(lines)
	source_text.scroll_vertical = 0
	evidence.popup_centered(Vector2i(680,385))
