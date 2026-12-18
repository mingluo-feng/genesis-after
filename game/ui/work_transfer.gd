extends FileDialog
## 同批全部通过校验才写入，失败时撤回本批已写入的作品。
const Works = preload("res://game/world/works.gd")
const Library = Works.L
const UI = preload("observer_style.gd")
const Worlds = preload("res://game/world/world_package.gd")
var snapshot = {}
var approved_batch = false
signal finished(message, imported)
var settings
var kind
var outgoing = {}
const LIMIT = 67108864
var review = ConfirmationDialog.new()
var choices = ItemList.new()
var pending = {}
var catalog = {}


func build(owner_panel):
	settings = owner_panel
	access = ACCESS_FILESYSTEM
	filters = PackedStringArray(["*.json ; 创始工坊作品"])
	file_selected.connect(_selected)
	add_child(review)
	UI.dialog(review,18)
	UI.index_list(choices)
	review.ok_button_text = "导入所选"
	review.cancel_button_text = "取消"
	review.add_child(choices)
	choices.custom_minimum_size = Vector2(620,300)
	choices.select_mode = ItemList.SELECT_MULTI
	review.confirmed.connect(_confirm)


func choose(category,rows={}):
	kind = category
	outgoing = rows.duplicate(true)
	filters = PackedStringArray(["*.json ; 创始工坊作品"])
	if category=="world" and not rows: add_filter("*.world","创世纪世界包")
	catalog.clear()
	var saved = Library.list_entries(kind,null,catalog)
	for label in rows:
		if saved.get(label)!=rows[label]:
			finished.emit("作品已变更，请重新选择。","")
			return
		var reason = Worlds.catalog_problem(rows[label],settings) if kind=="world" else Works.issue(kind,rows[label],settings)
		if reason:
			finished.emit(label+" · "+reason,"")
			return
	file_mode = FILE_MODE_SAVE_FILE if rows else FILE_MODE_OPEN_FILE
	title = "导出作品" if rows else "导入作品"
	current_file = rows.keys()[0].validate_filename()+".json" if rows else ""
	popup_centered_ratio(.75)


static func program(category,d):
	return d if category in ["entity","trait_pack"] else d.get("genesis",{})


static func _digest(content):
	return JSON.stringify(Works.K.Pack._json_value(content),"",true,true).sha256_text()


static func encode(category,rows,index={}):
	var batch = {"format":1,"version":Library.version(category),"kind":category,"works":rows.duplicate(true),"catalog":{},"pool":{}}
	for label in batch.works:
		if index.has(label): batch.catalog[label] = index[label]
		var p = program(category,batch.works[label])
		if not p: continue
		for table in ["defs","traits","rules","templates"]:
			for id in p[table]:
				var content = p[table][id]
				var ref = _digest(content)
				batch.pool[ref] = content
				p[table][id] = ref
	return JSON.stringify(batch,"",false,true)


func _selected(path):
	if kind=="world" and not outgoing and path.get_extension().to_lower()=="world":
		settings.transfer.mode = "workshop"
		settings.transfer.selected(path)
		return
	if outgoing:
		var raw = encode(kind,outgoing,catalog)
		var issue = ""
		if outgoing.size()>512 or raw.to_utf8_buffer().size()>LIMIT: issue = "作品包超过 512 件或 64 MiB"
		elif path.get_extension().to_lower()!="json": issue = "请选择 .json 文件名"
		else: issue = Library.write_text(path,raw)
		finished.emit(issue if issue else "已导出 "+path.get_file(),"")
		return
	var file = FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>LIMIT:
		finished.emit("无法读取或超过 64 MiB。","")
		return
	read_pack(kind,file.get_as_text(),true)


func _compare(defs,p):
	for id in p.get("defs",{}):
		if defs.has(id) and not Works.K.A.same(defs[id],p.defs[id]): return "属性编号冲突 · "+id
		defs[id] = p.defs[id]
	return ""


func _inventory():
	var defs = {}
	var records = {}
	var sources = Library.DEFINITION_SOURCES+[kind] if kind in Library.DEFINITION_SOURCES else [kind]
	for other in sources:
		if records.has(other): continue
		var index = {}
		var rows = Library.list_entries(other,null,index)
		records[other] = index
		if other=="world": continue
		for item in rows.values():
			var pack = program(other,item)
			if pack is Dictionary and pack.get("defs") is Dictionary:
				for id in pack.defs:
					if Works.K.A.valid(pack.defs[id]): defs[id] = pack.defs[id]
	return {"records":records,"defs":defs}


func inspect(category,raw):
	kind = category
	approved_batch = false
	pending.clear()
	choices.clear()
	var json = JSON.new()
	if raw.to_utf8_buffer().size()>LIMIT or json.parse(raw)!=OK: return "作品包损坏或超过 64 MiB"
	var batch = json.data
	if category not in Library.SHARED or not batch is Dictionary or batch.get("format")!=1 or batch.get("version")!=Library.version(category) or batch.get("kind")!=category or not batch.get("works") is Dictionary or not batch.works:
		return "作品类型或版本不匹配，请选择对应分类。"
	if not batch.get("catalog") is Dictionary or not batch.get("pool") is Dictionary or batch.works.size()>512: return "清单无效"
	var index = {}
	var existing = Library.list_entries(category,null,index)
	var ids = {}
	snapshot = _inventory()
	var defs = snapshot.defs.duplicate()
	var seen = {}
	for label in index: ids[index[label].id] = label
	for label in batch.works:
		var d = batch.works[label]
		if not Library.valid_title(label) or not d is Dictionary: return "名称或内容无效 · "+label
		var p = program(category,d)
		if not p is Dictionary: return "附加定义无效"
		if p:
			for table in ["defs","traits","rules","templates"]:
				if not p.get(table) is Dictionary: return "缺失定义表 · "+table
				for id in p[table]:
					var ref = p[table][id]
					if not ref is String or not batch.pool.get(ref) is Dictionary: return "缺失定义 · "+id
					if _digest(batch.pool[ref])!=ref: return "定义校验失败 · "+id
					p[table][id] = batch.pool[ref].duplicate(true)
		var issue = Worlds.catalog_problem(d,settings) if category=="world" else Works.issue(category,d,settings)
		if not issue: issue = Library.drawing_problem(category,d)
		if not issue and category!="world": issue = _compare(defs,p)
		if issue: return label+" · "+issue
		var info = batch.get("catalog",{}).get(label,{})
		if not info is Dictionary or info.keys().any(func(k):return k not in ["id","revision","created","modified","author","tags","source","description"]): return "目录信息无效"
		if info:
			if not info.get("id") is String or info.id.length()!=32 or not info.id.is_valid_hex_number() or not Works.K.Pack.positive(info.get("revision")): return "作品编号或修订无效"
			if seen.has(info.id): return "包内作品编号重复"
			seen[info.id] = true
			for key in ["description","author","tags"]:
				if not info.get(key,"") is String or info.get(key,"").length()>4096: return "目录文本无效"
			for key in ["created","modified"]:
				if typeof(info.get(key)) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(info[key]) or info[key]<0: return "时间无效"
		var old = ids.get(info.get("id",""),"")
		if old and not existing.has(old): return "包内作品编号重复"
		if old and existing[old]==d:
			choices.add_item("重复 · "+label+"　已跳过")
			choices.set_item_disabled(choices.item_count-1,true)
			continue
		var name_text = label
		var n = 1
		while existing.has(name_text) or pending.has(name_text):
			n += 1
			name_text = label.left(18)+" · "+str(n)
		var status = "新增" if name_text==label else "同名 · 改名导入"
		if old:
			status = "修订 %d → %d · 另存副本"%[index[old].revision,info.revision]
			info = info.duplicate()
			info.id = Crypto.new().generate_random_bytes(16).hex_encode()
			info.revision = 1
			if category=="nation": Works.fork_country(d)
		if info:
			if ids.has(info.id): return "包内作品编号重复"
			ids[info.id] = name_text
		info.source = "导入"
		pending[name_text] = {"data":d,"meta":info}
		choices.add_item(status+"　"+label+(" → "+name_text if name_text!=label else ""))
		choices.set_item_metadata(choices.item_count-1,name_text)
		if not old and label==name_text: choices.select(choices.item_count-1,false)
	approved_batch = true
	return ""


func read_pack(category,raw,preview=false):
	kind = category
	var issue = inspect(kind,raw)
	if issue:
		finished.emit(issue,"")
		return
	if preview:
		review.title = "仅导入所选世界 · 包内素材不自动入库" if category=="world" else "确认导入 · Ctrl 多选，未选项跳过"
		review.popup_centered()
	else: _confirm()


func _confirm():
	if not approved_batch: return
	approved_batch = false
	if snapshot!=_inventory():
		finished.emit("预览后作品库已变更，请重新导入。","")
		return
	var installed = {}
	var index = {}
	var known = snapshot.records[kind].duplicate()
	for i in choices.get_selected_items():
		var label = choices.get_item_metadata(i)
		var item = pending[label]
		var issue = "原稿已变更，请重新导入" if known.values().any(func(m):return m.id==item.meta.get("id")) else Library.save(kind,label,item.data,"","",item.meta)
		if issue:
			if installed:
				var rollback = Library.manage(kind,installed,index)
				if rollback: issue += "　"+rollback
			finished.emit(issue,"")
			return
		var saved = {}
		installed[label] = Library.list_entries(kind,null,saved)[label]
		index[label] = saved[label]
		known[label] = saved[label]
	finished.emit("已导入 %d 件作品。"%installed.size(),installed.keys().front() if installed else "")
