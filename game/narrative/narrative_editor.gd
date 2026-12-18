extends ConfirmationDialog
## 编辑的是左侧所选的已保存文明的本机读本。所有修改先进入草稿。
const Library = preload("res://game/narrative/narrative_pack.gd")
const Writer = preload("res://game/history/annual_report.gd")
const Memory = preload("res://game/narrative/narrative_memory.gd")
const Sim = preload("res://simulation/core/simulation.gd")
const C = preload("res://game/history/chronicle.gd")
const SECTIONS = ["视角与文体","选材权重","概念称谓","意象与提问","年度战报","首次史评","典故","国史正文"]
const META = {"name":"叙事包名称","worldview":"世界观","form":"国史文体","border_note":"通史旧界边评"}
const TERMS = {"people":"人口","land":"土地","food":"粮食","loss":"折损","birth":"新生","discovery":"发现","scout":"探路"}
const TOPICS = {
	"half":"探索折损一半人口","rising":"余粮增加","falling":"动用储粮","empty":"年末空仓",
	"balance_loss":"新生与折损相抵","balance_both":"外派和折损被新生抵消","empty_fed":"足食而空仓",
	"empty_count":"空仓逢十年","empty_break":"饥荒后足食","growth_loss":"折损与新生",
	"growth_after_claim":"折损、得地与新生","one_each":"外派与新生各一人","full_effort":"全力转耕却无投入",
	"final_fallow":"连年无收后人口归零","research_result":"连续研究后达标","growth_draw":"新生与动用积粮",
	"growth_even":"新生与收支持平","growth_save":"新生与积粮","scout_gain":"当年探明并取得","research_count":"研究逢五年"}
const MEMORIES = {
	"return":"再赴旧地","scar":"旧伤与新地","alternative":"重返备选地","balance":"两次派人与新生",
	"surpass":"伤后首超开国人数","burden":"从折半到空册","recover":"空仓后足食","remember":"足食周年重提",
	"apply":"研究首次应用","sequel":"后续研究","boundary":"空册后的边界","revisit":"旧界与旧伤"}
var target
var draft
var backup
var section
var entries
var field
var hint
var preview
var notice
var source
var share
var picker
var subject
var year
var sample
var file_action
var current
var group
var busy = false
var restoring = false


var work_callback = Callable()

func build(editor):
	var host = editor.host
	exclusive = true
	dialog_hide_on_ok = false
	ok_button_text = "带回作品" if work_callback.is_valid() else "保存并应用"
	cancel_button_text = "关闭"
	confirmed.connect(_save)
	add_theme_stylebox_override("panel",host._style("121820","364858",18))
	host._paint_button(get_ok_button(),true)
	host._paint_button(get_cancel_button())
	var body = host._box(self,true,true,12)
	var tools = host._box(body,false,false,10)
	host._label(tools,"取材于",16,"gold")
	source = editor._options(tools,[])
	for id in Library.views.profiles: source.add_item(Library.views.profiles[id].name)
	share = SpinBox.new()
	share.value = 50
	share.suffix = "%"
	tools.add_child(share)
	host._btn(tools,"混入模板",_blend)
	host._btn(tools,"混入文件…",_choose.bind("mix"))
	host._btn(tools,"导入…",_choose.bind("read"))
	host._btn(tools,"导出…",_choose.bind("write"))
	host._btn(tools,"撤回换稿",_undo)
	host._btn(tools,"恢复默认",_reset)
	var cols = host._box(body,false,true,16)
	var left = host._box(cols,true)
	left.custom_minimum_size.x = 242
	section = editor._options(left,SECTIONS)
	section.item_selected.connect(_section)
	entries = ItemList.new()
	entries.size_flags_vertical = Control.SIZE_EXPAND_FILL
	entries.add_theme_font_size_override("font_size",16)
	entries.add_theme_constant_override("v_separation",9)
	entries.item_selected.connect(_pick)
	left.add_child(entries)
	var middle = host._box(cols,true,true,10)
	current = host._label(middle,"",20,"gold",true)
	field = TextEdit.new()
	field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field.add_theme_font_size_override("font_size",18)
	field.add_theme_constant_override("line_spacing",5)
	field.text_changed.connect(_edited)
	middle.add_child(field)
	hint = host._label(middle,"",15,"text_dim",true)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.y = 112
	host._btn(middle,"校验草稿并刷新试读",_preview)
	var right = host._box(cols,true,true,10)
	host._label(right,"同一段历史  ·  用草稿重读",19,"gold")
	var bar = host._box(right)
	subject = editor._options(bar,[])
	year = SpinBox.new()
	year.max_value = 60
	year.suffix = "年"
	year.value = 1
	bar.add_child(year)
	subject.item_selected.connect(func(_i): _preview())
	year.value_changed.connect(func(_n): _preview())
	preview = RichTextLabel.new()
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.add_theme_font_size_override("normal_font_size",17)
	preview.add_theme_constant_override("line_separation",5)
	preview.selection_enabled = true
	right.add_child(preview)
	notice = host._label(body,"",16,"gold",true)
	host._label(body,"试读使用独立历史。编辑后请回文风库保存作品。" if work_callback.is_valid() else "只改变所选国家在本机新旧存档中的读法。关闭会丢弃未应用的草稿。恢复默认也需保存。",15,"text_dim")
	picker = FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.filters = PackedStringArray(["*.json ; 叙事包"])
	picker.file_selected.connect(_file)
	add_child(picker)


func open(country,work={}):
	target = country.id
	title = "叙事包  ·  "+country.name+"  /  本机读本"
	if work: title = "叙事包　·　作品草稿"
	var row = {"pack":work.duplicate(true),"error":""} if work else Library.active(target)
	draft = row.get("pack",Library.preset(target))
	backup = null
	restoring = false
	source.select(maxi(0,Library.views.profiles.keys().find(target)))
	if not sample:
		sample = Sim.new()
		sample.start_history_demo()
		for i in 60: sample.step()
		for id in sample.order: subject.add_item(sample.races[id].name)
	subject.select(maxi(0,sample.order.find(target)))
	_section(4)
	_preview()
	var key = preview.get_meta("topic","")
	if key in group: _pick(group.keys().find(key))
	if row.error: notice.text = "本机文件无效，已载入默认草稿 · "+row.error
	if row.get("notice"): notice.text = row.notice
	popup_centered_clamped(Vector2i(1150,714),0.94)


func _section(i):
	section.select(i)
	entries.clear()
	group = [META,draft.view.weights,draft.view.concepts,draft.view.motifs,draft.annual.lines,
		draft.annual.lines,draft.memory,draft.prose.lines][i]
	for key in group:
		var label
		match i:
			0: label = META[key]
			1,3: label = Library.views.axes[key]
			2: label = TERMS[key]
			4,5: label = _topic(key)
			6: label = MEMORIES.get(key,Library.memories.rules[key].name)
			7: label = Library.prose.common[key][0]
		entries.add_item(label.left(13)+("…" if label.length() > 13 else ""))
		entries.set_item_tooltip(entries.item_count-1,label+" · "+key)
	_pick(0)


func _topic(key):
	return Library.views.topics.get(key,[TOPICS.get(key,Library.reports.common[key][0])])[0]


func _pick(index):
	busy = true
	entries.select(index)
	entries.ensure_current_is_visible.call_deferred()
	var key = group.keys()[index]
	var i = section.selected
	var value = group[key]
	current.text = SECTIONS[i]+"  /  "+entries.get_item_text(index)
	current.tooltip_text = key
	var allowed = []
	match i:
		0:
			value = draft.view.get(key,draft.prose.get(key))
			hint.text = "一行纯文本。战报可用 {worldview} 引用世界观，文体用于国史标题及战报报头，边评在通史重提旧界时出现。"
		1: hint.text = "输入 0 到 100 的整数。权重越高，越倾向选取相关的事实与典故。"
		2: hint.text = "一行称谓。在战报句子里用 {"+key+"} 引用。"
		3: hint.text = "第一行写意象，第二行写提问。战报可以用 {image} 和 {question} 引用当年主材料对应的意象与提问。"
		4:
			hint.text = "每行一句，最多 16 句，按同主题出现次数轮换。"
			allowed = Library.tokens("annual",key)
		5:
			value = draft.annual.notes.get(key,"")
			hint.text = "一行纯文本。首遇时在实录前另列史评，留空即不评论。"
		6:
			hint.text = "首行为题名，后面每行一条典故。{gap} 仅用于正文。"
			if key in ["remember","sequel"]: hint.text += "重提时沿用初次题名。"
			allowed = Memory.FIELDS[key]
		7:
			hint.text = "第一行为标题，第二行为正文。"
			if key == "echo": hint.text = "首行固定为 {name}，第二行为接续正文。"
			allowed = Library.tokens("prose",key)
	if allowed: hint.text += "\n可用 {"+"} {".join(allowed)+"}"
	field.text = "\n".join(value) if value is Array else str(value)
	busy = false


func _edited():
	if busy: return
	restoring = false
	var key = group.keys()[entries.get_selected_items()[0]]
	var line = field.text.strip_edges()
	match section.selected:
		0:
			if draft.view.has(key): draft.view[key] = line
			else: draft.prose[key] = line
		1: group[key] = int(line) if line.is_valid_int() else line
		2: group[key] = line
		5:
			if line: draft.annual.notes[key] = line
			else: draft.annual.notes.erase(key)
		_: group[key] = Array(line.split("\n"))
	notice.text = "草稿已改动 · 请刷新试读"


func _check():
	var error = Library.validate(draft)
	if error:
		notice.text = error
		preview.text = "请修正草稿再试读。"
	return error.is_empty()


func _preview():
	if not _check(): return
	var cid = sample.order[subject.selected]
	var n = int(year.value)
	var writer = Writer.new({cid:draft})
	var pages = sample.journal.pages
	var row = writer.compose(pages,cid,n,cid)
	preview.set_meta("topic",row.key)
	var lines = ["年度战报  /  "+_topic(row.key),row.text]
	if row.note: lines.append("史评　"+row.note)
	if row.memory and not row.memory.get("in_lead"): lines.append("典故　"+row.memory.name+"　"+row.memory.text)
	var refs = []
	var proof = row.memory.sources if row.memory.get("in_lead") else row.sources
	for id in proof: refs.append("〔%d.%02d〕" % [int(id.split("/")[1]),int(id.split("/")[2])])
	lines.append("取材　"+"".join(refs))
	var chapter = writer.chapter(pages,cid,0,n,{})
	if chapter: lines.append("\n"+chapter.form+"  /  "+chapter.title+"\n"+chapter.text)
	preview.text = "\n\n".join(lines)
	notice.text = "校验通过 · "+draft.view.name+"　"+draft.view.worldview


func _swap(p,reset=false):
	backup = [draft,restoring]
	draft = p
	restoring = reset
	var index = entries.get_selected_items()[0]
	_section(section.selected)
	_pick(mini(index,entries.item_count-1))
	entries.ensure_current_is_visible()
	_preview()
	if reset: notice.text = "已载入默认草稿，保存后解除本机绑定。"


func _undo():
	if backup: _swap(backup[0],backup[1])


func _blend(other=null):
	if not _check(): return
	if not other: other = Library.preset(Library.views.profiles.keys()[source.selected])
	_swap(Library.mix(draft,other,int(share.value)))


func _reset():
	_swap(Library.preset(target),true)


func _save():
	if not _check(): return
	if work_callback.is_valid():
		work_callback.call(draft.duplicate(true))
		hide()
		return
	var error = Library.reset(target) if restoring else Library.apply(target,draft)
	if error: notice.text = error
	else:
		restoring = false
		hide()


func _choose(action):
	if action == "write" and not _check(): return
	file_action = action
	picker.title = {"read":"导入草稿","mix":"选取混入的叙事包","write":"导出草稿"}[action]
	picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE if action == "write" else FileDialog.FILE_MODE_OPEN_FILE
	picker.current_file = "narrative.json" if action == "write" else ""
	picker.popup_centered_ratio(0.85)


func _file(path):
	if file_action == "write":
		var error = Library.write(path,draft)
		notice.text = error if error else "已导出 · "+path.get_file()
		return
	var row = Library.read(path)
	if row.error: notice.text = row.error
	elif file_action == "mix": _blend(row.pack)
	else: _swap(row.pack)
	if row.get("notice"): notice.text = row.notice
