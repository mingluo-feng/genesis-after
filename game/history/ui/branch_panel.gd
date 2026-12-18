extends AcceptDialog
const ObserverStyle = preload("res://game/ui/observer_style.gd")
const Records = preload("res://game/history/records.gd")
const Comparison = preload("res://game/history/branch_history.gd")
const C = preload("res://game/history/chronicle.gd")
var book
var slots
var load_button
var country
var summary
var overview
var body
var years
var headings = []
var readers = []
var details
var model
var cid
var chosen
var proof_side = -1


func build(host):
	book = get_parent()
	title = "分支对照"
	ok_button_text = "返回史书"
	exclusive = true
	ObserverStyle.dialog(self,16)
	var root = host._box(self,true,true,11)
	var row = host._box(root,false,false,12)
	host._label(row,"对卷",18,"text")
	slots = OptionButton.new()
	slots.fit_to_longest_item = false
	slots.clip_text = true
	slots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots.custom_minimum_size.y = 40
	row.add_child(slots)
	slots.item_selected.connect(func(_i): _clear("点「读取对照」核对这个存档。当前对局不会被替换。"))
	load_button = ObserverStyle.action(row,"读取对照",_load,116)
	ObserverStyle.button(load_button,true)
	country = OptionButton.new()
	country.custom_minimum_size = Vector2(226,40)
	row.add_child(country)
	country.item_selected.connect(_select)
	summary = host._label(root,"",17,"text")
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.custom_minimum_size = Vector2(980,50)
	body = host._box(root,false,true,12)
	var side = ObserverStyle.sheet(body,11)
	side.custom_minimum_size.x = 242
	var index = host._box(side,true,true,9)
	host._label(index,"年份    /    两卷差异",18,"text")
	years = book._list(index)
	years.item_selected.connect(_year)
	var right = host._box(body,true,true,12)
	var panel = ObserverStyle.sheet(right,12)
	overview = book._text(panel,16)
	overview.custom_minimum_size.y = 106
	overview.meta_clicked.connect(_jump)
	var columns = host._box(right,false,true,12)
	for i in 2:
		var outer = ObserverStyle.sheet(columns,14)
		outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var column = host._box(outer,true,true,10)
		var caption = host._label(column,"",17,"green" if i == 0 else "gold")
		caption.clip_text = true
		headings.append(caption)
		var reader = book._text(column,16)
		reader.meta_clicked.connect(_proof.bind(i))
		readers.append(reader)
	host._label(root,"仅比较两卷都有的年份。点年份读两侧战报，点编号核对本侧依据。记录有先后，不据此推断因果。",15,"text_dim")
	details = preload("res://game/ui/field_details.gd").new()
	add_child(details)
	details.build(host)
	details.ok_button_text = "返回对照"
	visibility_changed.connect(_release)


func _release():
	if not visible:
		reset()


func reset():
	details.hide()
	_clear("")


func _clear(text):
	model = null
	proof_side = -1
	body.hide()
	country.disabled = true
	summary.text = text
	years.clear()
	overview.clear()
	for reader in readers: reader.clear()


func open():
	reset()
	slots.clear()
	country.clear()
	for key in book.world.order:
		country.add_item(book.world.races[key].name)
	var pick = 0
	for slot in Records.slots(book.world.world_id):
		var value = Records.slot_key(slot)
		var label = value.left(10)+"  "+value.substr(11,8).replace("-",":")+"    ·    "+Records.slot_date(slot)
		var i = slots.item_count
		if slot == book.host.original_slot:
			pick = i
			label = "分支前保存    /    "+label
		slots.add_item(label)
		slots.set_item_metadata(i,slot)
		slots.set_item_tooltip(i,slot)
	load_button.disabled = not slots.item_count
	if slots.item_count:
		slots.select(pick)
		summary.text = "选择同一开局的存档。只读对照不会替换当前世界。"
	else:
		summary.text = "尚无地区存档。回看历史时点「从此年分支」，确认创建后会先保存原世界。"
	popup_centered_clamped(Vector2i(1220,770),0.96)


func _load():
	_clear("")
	var other = Records.restore(slots.get_selected_metadata())
	if not other:
		summary.text = "无法还原这份存档，请检查回放版本或文件完整性。"
		return
	model = Comparison.new()
	if not model.build(book.world,other,book.cutoff):
		_clear("两卷开局不同。请选择地图、种子、国家与开局设定一致的存档。")
		return
	body.show()
	country.disabled = false
	summary.text = "对照至%s。%s" % [model.calendar.date(model.cutoff),model.introduction()]
	var focus = model.first.country if model.first else book.cid
	var i = book.world.order.find(focus)
	country.select(i)
	_select(i)


func _select(i):
	if not model: return
	cid = book.world.order[i]
	var track = model.countries[cid]
	years.clear()
	for row in track.years:
		var tag = "实录相同"
		if row.changes: tag = "、".join(row.changes.map(func(key): return Comparison.METRICS[key]))
		elif row.unique[0] or row.unique[1]: tag = "辖区不同"
		elif row.pair: tag = "实录有别"
		if row.year <= model.common: tag = "共同记录"
		if row.year == track.first: tag = "首处差异"
		var line = model.calendar.date(row.year)+"    "+tag
		years.add_item(line)
		years.set_item_tooltip(row.year,line)
	overview.clear()
	for item in model.narrative(cid):
		overview.push_color(ObserverStyle.MINT)
		overview.push_meta(item.year)
		overview.add_text(model.calendar.date(item.year))
		overview.pop()
		overview.pop()
		overview.add_text("    "+item.text+"\n")
	overview.scroll_to_line(0)
	_jump(track.first if track.first >= 0 else model.cutoff)


func _jump(n):
	if not model or n < 0 or n > model.cutoff: return
	years.select(n)
	years.ensure_current_is_visible.call_deferred()
	_year(n)


func _cite(reader,e):
	if not e: return
	if e.kind in book.DETAIL_LINKS or e.data.has("check"):
		reader.push_color(ObserverStyle.MINT)
		reader.push_meta(e.id)
		reader.add_text("〔"+C.ref_no(e)+"〕")
		reader.pop()
		reader.pop()
	else:
		reader.add_text("〔"+C.ref_no(e)+"〕")


func _year(n):
	if not model or n < 0 or n > model.cutoff: return
	chosen = n
	var row = model.countries[cid].years[n]
	for side in 2:
		headings[side].text = ("本局" if not side else "对卷")+"    /    "+model.lineage(side,n)
		var w = model.worlds[side]
		var reader = readers[side]
		reader.clear()
		var totals = row.ends[side]
		reader.add_text(model.calendar.date(n)+"    ")
		_cite(reader,totals.entry)
		reader.add_text("\n")
		for key in Comparison.METRICS:
			reader.push_color(Color(book.host.colors.green if key in row.changes else book.host.colors.text))
			reader.add_text(Comparison.METRICS[key]+" "+C.num(totals[key])+"    ")
			reader.pop()
		if row.pair:
			reader.add_text("\n\n本年首处差异    ")
			_cite(reader,row.pair[side])
			reader.add_text(Comparison.fact(row.pair[side]))
		if row.unique[side]:
			reader.add_text("\n\n仅此卷由本国管辖    ")
			for claim in row.unique[side]:
				reader.add_text(claim.data.region)
				_cite(reader,claim)
				reader.add_text("  ")
		reader.add_text("\n\n")
		var entries = w.journal.reports[n][cid]
		var refs = {}
		for e in entries: refs[C.ref_no(e)] = e
		for line in C.report(w,cid,n).split("\n"):
			if line.begins_with("〔"):
				var ref = line.get_slice("〕",0).trim_prefix("〔")
				if refs.has(ref):
					_cite(reader,refs[ref])
					line = line.trim_prefix("〔"+ref+"〕")
			reader.add_text(line+"\n\n")
	_rewind.call_deferred()


func _rewind():
	if not model: return
	for reader in readers:
		reader.get_content_height()
		reader.get_v_scroll_bar().value = 0
	if chosen <= 2: years.get_v_scroll_bar().value = 0


func _proof(id,side):
	if not model: return
	var w = model.worlds[side]
	var unique = model.countries[cid].years[chosen].unique[side]
	for e in w.journal.reports[chosen][cid]+unique:
		if e.id != id or not (e.data.has("check") or e.kind in book.DETAIL_LINKS): continue
		proof_side = side
		details.show_record(e,w.races,model.calendar.date(e.round))
		details.title = ("本局" if side == 0 else "对卷")+"    /    "+details.title
		return
