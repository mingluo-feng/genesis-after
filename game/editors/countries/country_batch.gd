extends RefCounted
## 一次导入只追加国家。预览阶段只读，确认后一次性保存名单。
const Packs = preload("res://simulation/countries/civilizations.gd")
const Works = preload("res://game/world/works.gd")
const MAX_BYTES = 128 * 1024 * 1024
var additions = {}
var skipped = PackedStringArray()
var lines = PackedStringArray()
var has_entities = false
var _names = {}
var _species = {}
var _original_ids = []


static func export_roster(path,roster,plan={}):
	if not path.to_lower().ends_with(".json"): path += ".json"
	var target = ProjectSettings.globalize_path(path).simplify_path().to_lower()
	if target == ProjectSettings.globalize_path(Packs.ROSTER).to_lower() or target.begins_with(ProjectSettings.globalize_path(Packs.LEGACY_DIR).to_lower()):
		return "请另选位置，避免覆盖游戏名单或个人作品。"
	var entries = []
	for c in Packs.roster_entries(roster):
		entries.append(Works.owned(c,"country/"+c.id,plan.get("genesis",{}),plan))
	var data = JSON.stringify(entries,"  ",false,true).to_utf8_buffer()
	if data.size() > MAX_BYTES: return "名单超过 128 MiB，请分批导出。"
	var file = FileAccess.open(path,FileAccess.WRITE)
	if not file: return "无法写入指定位置。"
	file.store_buffer(data)
	file.flush()
	var result = file.get_error()
	file.close()
	return "" if result == OK else "导出未完成，请检查剩余空间。"


func read_files(paths,roster,builtins,order):
	# 旧名单允许用编号显式导入实体国家，不加入新世界的默认候选。
	builtins = builtins.merged(Packs.with_entities())
	_original_ids = roster.keys()
	for p in roster.values():
		_names[p.name.strip_edges()] = true
		Packs.register_species(_species,p)
	var remaining = MAX_BYTES
	for path in paths:
		var label = path.get_file()
		var file = FileAccess.open(path,FileAccess.READ)
		if not file:
			skipped.append(label+"　无法读取文件")
			continue
		var size = file.get_length()
		if size > remaining:
			skipped.append(label+"　本批超过 128 MiB，请分批导入")
			continue
		remaining -= size
		var json = JSON.new()
		var result = json.parse(file.get_as_text())
		file.close()
		if result != OK:
			skipped.append("%s　第 %d 行 JSON 格式有误" % [label,json.get_error_line()+1])
			continue
		var items = json.data if json.data is Array else [json.data]
		if not items: skipped.append(label+"　名单为空")
		for i in items.size():
			var reason = _consider(items[i],roster,builtins,order)
			if reason:
				var source = "%s [%d]" % [label,i+1] if items.size() > 1 else label
				skipped.append(source+"　"+reason)


func _consider(item,roster,builtins,order):
	var p = item
	if item is String:
		if not builtins.has(item): return "无法识别旧版国家编号，请导入完整的国家数据"
		p = builtins[item]
	elif item is Dictionary and item.get("id","") == "":
		p.id = Packs.new_id()
	var problem = Packs.problem(p,order)
	if not problem: problem = Works.CountryImport.label_problem(p)
	if not problem and p.has("genesis"): problem = Works.K.Pack.problem(p.genesis)
	if problem != "":
		if p is Dictionary and p.get("name") is String and p.name.length() <= Packs.MAX_NAME:
			return p.name+"　"+problem
		return problem
	var name = p.name.strip_edges()
	if _names.has(name): return name+"　已有同名国家"
	if roster.has(p.id) or additions.has(p.id): return name+"　国家编号重复"
	var conflict = Packs.register_species(_species,p)
	if conflict: return name+"　"+conflict
	var entry = Packs.with_base(p.duplicate(true))
	if entry.industries is Array: entry.industries = Works.CountryImport.weights(entry)
	additions[p.id] = entry
	_names[name] = true
	var note = "国家"
	if not Packs.needs_capital(p): note += "  ·  无国土"
	if Packs.has_entities(p):
		has_entities = true
		note += "  ·  实体特性"
	lines.append("%02d    %s　　%s" % [roster.size()+additions.size(),name,note])
	return ""


func commit(editor,resolved=null):
	if not additions: return "没有可加入的国家。"
	if editor.roster.keys() != _original_ids: return "国家名单已变动，请重新预览。"
	var draft = editor.world_draft.duplicate(true)
	var issue = Works.stage_nations(draft,additions.values() if resolved==null else resolved,editor.menu.settings)
	if issue: return issue
	editor.world_draft.merge(draft,true)
	editor.selected_id = additions.keys().front()
	return ""
