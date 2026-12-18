extends ConfirmationDialog

const Voice = preload("res://game/narrative/voice_pack.gd")
const FIELD_NAMES = {
	"we":"自称","people":"人口称谓","region":"地区名","place":"地点与地形","terrain":"地形","pop":"人口",
	"food":"粮食","ore":"矿产","before":"原值","after":"现值","born":"新增",
	"paid":"耗粮","lost":"减员","short":"缺粮","research":"研究","effective_round":"生效年份","level":"等级",
	"year":"当年","start":"前事年份","years":"相隔年数","origin":"建都地形"}
signal applied(pack)
var presets
var blends
var mix_row
var layer
var slider
var ratio
var keywords
var channel
var source
var recommendation
var active
var loading = false
var pack_name
var we
var people
var event_list
var sentences
var variables
var preview
var notice
var picker
var importing_secondary = false
var export_button
var draft
var current
var variant = 0
var host


func build(editor):
	title = "国家文风  ·  战报与国史"
	ok_button_text = "应用到草稿"
	cancel_button_text = "取消"
	exclusive = true
	host = editor.host
	source = editor
	add_theme_stylebox_override("panel",host._style("121820","364858",16))
	host._paint_button(get_ok_button(),true)
	host._paint_button(get_cancel_button())
	var body = host._box(self,true,true,8)
	var tools = host._box(body,false,false,10)
	presets = editor._options(tools,[])
	presets.item_selected.connect(_preset)
	blends = editor._options(tools,[])
	blends.item_selected.connect(_blend)
	host._btn(tools,"导入…",_choose.bind(false))
	export_button = host._btn(tools,"导出…",_choose.bind(true))
	recommendation = host._label(body,"",15,"text_dim",true)
	mix_row = host._box(body,false,false,12)
	layer = editor._options(mix_row,["编辑主文风","编辑副文风"])
	layer.item_selected.connect(_layer)
	ratio = host._label(mix_row,"",16,"gold")
	ratio.custom_minimum_size.x = 162
	slider = HSlider.new()
	slider.min_value = 1
	slider.max_value = 99
	slider.custom_minimum_size.x = 180
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(_weight)
	mix_row.add_child(slider)
	host._btn(mix_row,"移除副文风",_remove_mix)
	var names = host._box(body,false,false,12)
	pack_name = _field(editor,names,"文风名称")
	we = _field(editor,names,"自称")
	people = _field(editor,names,"人口称谓")
	keywords = _field(editor,names,"推荐关键词 · 逗号分隔")
	keywords.max_length = 203
	keywords.placeholder_text = "如 船队，潮汐"
	body.add_child(HSeparator.new())
	var row = host._box(body)
	channel = editor._options(row,["战报引语","国史题记"])
	channel.item_selected.connect(_channel)
	channel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	event_list = editor._options(row,[])
	event_list.item_selected.connect(_select)
	host._label(row,"每行一句，留空跳过",15,"text_dim")
	variables = host._box(body,false,false,6)
	sentences = TextEdit.new()
	sentences.placeholder_text = "写下这个国家遇到此事时会说的话。点击上方变量可插入。"
	sentences.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	sentences.custom_minimum_size.y = 86
	sentences.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sentences.add_theme_stylebox_override("normal",host._style("0c171f","344552",12))
	body.add_child(sentences)
	sentences.text_changed.connect(_edit)
	var example = host._box(body)
	host._label(example,"试读 · 示例数据",17,"gold",true)
	host._btn(example,"下一句",func():
		variant += 1
		_refresh())
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 84
	host._panel(body,9).add_child(scroll)
	preview = host._label(scroll,"",17,"text",true)
	preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview.custom_minimum_size.y = 58
	notice = host._label(body,"",15,"text_dim",true)
	picker = FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.filters = PackedStringArray(["*.json ; 语言包"])
	add_child(picker)
	picker.file_selected.connect(_file)
	confirmed.connect(func(): applied.emit(draft.duplicate(true) if _has_lines() else {}))


func _field(editor,parent,label):
	var col = editor.host._box(parent,true,true,4)
	editor.host._label(col,label,16,"gold")
	var field = editor._field(col,"")
	field.max_length = 16
	field.text_changed.connect(func(_s): _edit())
	return field


func open(pack,standalone=false):
	presets.clear()
	presets.add_item("更换模板…")
	presets.set_item_disabled(0,true)
	presets.add_item("空白 · 仅保留原战报")
	presets.set_item_metadata(1,"")
	blends.clear()
	blends.add_item("混入副文风…")
	blends.set_item_disabled(0,true)
	blends.add_item("从文件混入…")
	var context = "" if standalone else "\n".join([source.title.text,source.policy_preview.text,source.story.text])
	var best = 0
	recommendation.text = "可从空白开始，也可选择模板。更换模板或导入会替换整份草稿。"
	var folders = {Voice.PRESETS:"内置",Voice.MODS:"扩展","user://voices/":"个人"}
	for folder in folders:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for file in DirAccess.get_files_at(folder):
			if file.get_extension() != "json":
				continue
			var path = folder+file
			var result = Voice.read_file(path)
			if not result.has("pack"):
				continue
			var hits = Voice.matches(result.pack,context)
			var label = folders[folder]+" · "+result.pack.name
			if not hits.is_empty():
				label += "  ★"
			if hits.size() > best:
				best = hits.size()
				recommendation.text = "推荐「%s」  ·  匹配到 %s" % [result.pack.name,"、".join(hits)]
			presets.add_item(label)
			presets.set_item_metadata(presets.item_count-1,path)
			if not result.pack.has("mix") and not result.pack.lines.is_empty():
				blends.add_item(label)
				blends.set_item_metadata(blends.item_count-1,path)
	presets.select(0)
	blends.select(0)
	_load(pack)
	popup_centered_clamped(Vector2i(922,734),0.92)


func _load(pack):
	draft = pack.duplicate(true) if pack else {"schema":2.0,"name":"自定义","lines":{}}
	current = "founded"
	for key in Voice.events:
		if draft.lines.has(key):
			current = key
			break
	_layer(0)


func _blend(index):
	var path = blends.get_item_metadata(index)
	blends.select(0)
	if index == 1:
		_choose(false,true)
		return
	_import_secondary(path)


func _import_secondary(path):
	var result = Voice.read_file(path)
	if result.has("error") or result.pack.has("mix"):
		notice.text = result.get("error","请选择单一文风。")
		return
	draft.schema = 2.0
	draft.mix = {"voice":result.pack,"percent":draft.get("mix",{}).get("percent",30.0)}
	_layer(1)


func _remove_mix():
	draft.erase("mix")
	_layer(0)


func _weight(value):
	draft.mix.percent = value
	_refresh()


func _layer(index):
	loading = true
	mix_row.visible = draft.has("mix")
	layer.select(index)
	active = draft if index == 0 else draft.mix.voice
	if draft.has("mix"):
		slider.set_value_no_signal(draft.mix.percent)
	pack_name.text = active.name
	we.text = active.get("we",Voice.DEFAULTS.we)
	people.text = active.get("people",Voice.DEFAULTS.people)
	keywords.text = "，".join(active.get("keywords",[]))
	loading = false
	_channel(1 if current.begins_with("annals.") else 0)


func _channel(index):
	channel.select(index)
	event_list.clear()
	var selected = 0
	for key in Voice.events:
		if key.begins_with("annals.") != (index == 1):
			continue
		if key == current:
			selected = event_list.item_count
		event_list.add_item(Voice.events[key].label)
		event_list.set_item_metadata(event_list.item_count-1,key)
	event_list.select(selected)
	_select(selected)


func _preset(index):
	var path = presets.get_item_metadata(index)
	presets.select(0)
	if path:
		_import(path)
	else:
		_load({})


func _select(index):
	current = event_list.get_item_metadata(index)
	for child in variables.get_children():
		variables.remove_child(child)
		child.queue_free()
	host._label(variables,"插入",16,"gold")
	var sample = Voice.events[current].sample
	for field in Voice.variables(current):
		var token = "{"+field+"}"
		var button = host._btn(variables,FIELD_NAMES.get(field,field),_insert.bind(token))
		button.tooltip_text = "插入 "+token
		if field == "place":
			button.tooltip_text += "    例如 云津（山地）"
		elif sample.has(field):
			button.tooltip_text += "    示例 · "+str(sample[field])
	sentences.text = "\n".join(active.lines.get(current,[]))
	variant = 0
	_refresh()


func _insert(token):
	sentences.grab_focus()
	sentences.insert_text_at_caret(token)


func _edit():
	if loading:
		return
	active.name = pack_name.text
	active.we = we.text
	active.people = people.text
	var words = []
	for word in keywords.text.replace("，",",").split(","):
		var term = word.strip_edges()
		if term and term not in words:
			words.append(term)
	if words.is_empty():
		active.erase("keywords")
	else:
		active.keywords = words
		active.schema = 2.0
	var lines = []
	for line in sentences.text.split("\n"):
		if not line.strip_edges().is_empty():
			lines.append(line.strip_edges())
	if lines.is_empty():
		active.lines.erase(current)
	else:
		if current.begins_with("annals."):
			active.schema = 2.0
		active.lines[current] = lines
	variant = 0
	_refresh()


func _has_lines():
	return not draft.lines.is_empty() or (draft.has("mix") and not draft.mix.voice.lines.is_empty())


func _refresh():
	var error = Voice.problem(draft)
	get_ok_button().disabled = not error.is_empty()
	export_button.disabled = not error.is_empty() or not _has_lines()
	if draft.has("mix"):
		layer.set_item_text(0,"主 · "+draft.name)
		layer.set_item_text(1,"副 · "+draft.mix.voice.name)
		ratio.text = "主 %d%%    副 %d%%" % [100-slider.value,slider.value]
	for i in event_list.item_count:
		var key = event_list.get_item_metadata(i)
		event_list.set_item_text(i,Voice.events[key].label.trim_prefix("国史 · ")+("  ·  已写" if active.lines.has(key) else ""))
	if error:
		preview.text = error
		notice.text = "修改后即可应用。"
		return
	var data = Voice.events[current].sample.duplicate()
	data.merge(Voice.events[current].get("when",{}))
	var kind = current.get_slice(".",0)
	var previews = []
	for option in Voice.choices(draft,kind,data):
		var prefix = "%s  %d%%    " % [option.pack.name,option.percent] if draft.has("mix") else ""
		previews.append(prefix+"「"+Voice.render(option.pack,kind,data,variant)+"」")
	preview.text = "\n".join(previews) if previews else "保留原始史料，不另附引语。"
	preview.get_parent().scroll_vertical = 0
	notice.text = "当前文风已写 %d 类。专用句优先，同类按比例选句，保存国家后对新局生效。" % active.lines.size()


func _choose(saving,secondary=false):
	importing_secondary = secondary
	picker.title = "导出语言包" if saving else ("混入副文风" if secondary else "导入语言包")
	picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	picker.current_file = "voice.json" if saving else ""
	picker.popup_centered_ratio(0.85)


func _file(path):
	if picker.file_mode == FileDialog.FILE_MODE_OPEN_FILE:
		if importing_secondary:
			_import_secondary(path)
		else:
			_import(path)
		return
	if not path.to_lower().ends_with(".json"):
		notice.text = "请使用 .json 扩展名。"
		return
	var file = FileAccess.open(path,FileAccess.WRITE)
	if not file:
		notice.text = "无法写入语言包，请检查保存位置。"
		return
	file.store_string(JSON.stringify(draft,"  "))
	file.flush()
	notice.text = "已导出语言包。" if file.get_error() == OK else "导出失败，请检查存储空间。"


func _import(path):
	var result = Voice.read_file(path)
	if result.has("error"):
		notice.text = result.error
		return
	_load(result.pack)
