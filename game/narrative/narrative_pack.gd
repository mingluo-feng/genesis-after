extends RefCounted
## 本机阅读偏好。包内只有文本和选材参数，不能提供脚本、取证规则、文件名或绑定对象。
const Views = preload("res://game/narrative/narrative_perspective.gd")
const Memory = preload("res://game/narrative/narrative_memory.gd")
const Civilizations = preload("res://simulation/countries/civilizations.gd")
const DIR = "user://narratives/"
const LIMIT = 262144
const LONG_TOPICS = ["same_roll","same_mine","first_child","households","second_wound","ore_not_food","march","turn_inward","homecoming","spilled","reserve","roll","all_farm","govern","ten_years","old_border","border"]
static var version = 0
static var views = JSON.parse_string(FileAccess.get_file_as_string(Views.PATH))
static var reports = JSON.parse_string(FileAccess.get_file_as_string(Civilizations.Files.path("data/history/annual.json")))
static var memories = JSON.parse_string(FileAccess.get_file_as_string(Memory.PATH))
static var prose = JSON.parse_string(FileAccess.get_file_as_string(Civilizations.Files.path("data/history/prose.json")))


static func preset(id):
	var annual = reports.profiles.get(id,{})
	var lines = reports.common.duplicate(true)
	lines.merge(annual.get("lines",{}),true)
	# 名册已空的年份只留实录，不再模拟发言。
	lines.erase("silent")
	var chapter = prose.profiles.get(id,{})
	var links = chapter.duplicate(true)
	for key in ["form","lines","border_note"]: links.erase(key)
	var body = prose.common.duplicate(true)
	body.merge(chapter.get("lines",{}),true)
	var memory = {}
	for key in memories.rules:
		if key == "custom": continue # 扩展规则自带典故
		var row = memories.rules[key]
		memory[key] = memories.profiles.get(id,{}).get(key,[row.name,row.text])
	var profile = views.profiles.get(id,views.profiles.neutral).duplicate(true)
	for key in profile.weights: profile.weights[key] = int(profile.weights[key])
	return {"schema":1,"view":profile,
		"annual":{"lines":lines,"notes":annual.get("notes",{})},"memory":memory,
		"prose":{"links":links,"form":chapter.get("form","纪事"),"lines":body,
			"border_note":chapter.get("border_note",prose.world.footnote[1])}}.duplicate(true)


static func _plain(s):
	if not Memory._plain(s): return false
	for c in s:
		if c.unicode_at(0) < 32 or c in ["\u2028","\u2029"]: return false
	return true


static func tokens(group,key):
	# 只开放同一主题确有的字段，不让正文索取别的年份或未发生的事件。
	var data = reports if group == "annual" else prose
	var examples = data.common[key].duplicate()
	for profile in data.profiles.values(): examples.append_array(profile.lines.get(key,[]))
	var allowed = ["image","question","term","worldview"]+Views.TERMS if group == "annual" else []
	if group == "prose" and key == "found": allowed.append("terrain") # 兼容旧港志开篇
	for line in examples:
		for piece in Array(line.split("{")).slice(1):
			var field = piece.get_slice("}",0)
			if group == "prose" and key == "echo" and field == "name": continue
			if field not in allowed: allowed.append(field)
	return allowed


static func _literal(line):
	return _plain(line) and not line.contains("{") and not line.contains("}")


static func _valid_fields(line,allowed):
	for field in allowed: line = line.replace("{"+field+"}","")
	return "{" not in line and "}" not in line


static func validate(p):
	var keys = ["schema","view","annual","memory","prose"]
	if not Views._keys(p,keys) or not Views._number(p.schema) or p.schema != 1:
		return "叙事包版本或顶层字段错误"
	var issue = Views._profile_error(p.view,views.axes.keys())
	if issue: return issue
	var words = [p.view.name,p.view.worldview]+p.view.concepts.values()
	for pair in p.view.motifs.values(): words.append_array(pair)
	for word in words:
		if not _literal(word): return "视角仅可写纯文本"
	if not Views._keys(p.annual,["lines","notes"]) or not p.annual.notes is Dictionary: return "战报结构错误"
	var prose_fields = ["form","lines","border_note"]
	if p.prose is Dictionary and p.prose.has("links"): prose_fields.append("links")
	if not Views._keys(p.prose,prose_fields) or not _literal(p.prose.form) or not _literal(p.prose.border_note):
		return "国史结构、文体或边评错误"
	var links = p.prose.get("links",{})
	if not links is Dictionary: return "国史衔接句格式错误"
	for key in links:
		var allowed = []
		var known = false
		for style in prose.profiles.values():
			if not style.has(key) or key in ["lines","form","border_note"]: continue
			known = true
			for token in Array(style[key].split("{")).slice(1):
				allowed.append(token.get_slice("}",0))
		if not known or not _plain(links[key]) or not _valid_fields(links[key],allowed): return "国史衔接句错误 · "+str(key)
	var base = preset("neutral")
	if not Views._keys(p.memory,base.memory.keys()): return "典故主题不全或含未知主题"
	for key in p.memory:
		if not Memory._valid(key,p.memory[key]) or not p.memory[key].all(_plain): return "典故题名、正文或变量错误 · "+key
	for key in p.annual.notes:
		if not base.annual.lines.has(key) or not _literal(p.annual.notes[key]): return "战报史评无效 · "+str(key)
	for group in ["annual","prose"]:
		if not Views._keys(p[group].lines,base[group].lines.keys()): return group+" 主题不全或含未知主题"
		for key in p[group].lines:
			var seq = p[group].lines[key]
			var location = group+" · "+key
			if not seq is Array or seq.is_empty() or seq.size() > 16 or (group == "prose" and seq.size() != 2):
				return "句数错误 · "+location
			var allowed = tokens(group,key)
			for index in seq.size():
				var line = seq[index]
				if group == "prose" and key == "echo" and index == 0:
					if line != "{name}": return "国史 echo 沿用典故名，首行须为 {name}"
					continue
				if not _plain(line): return "每句限 1 至 160 字纯文本 · "+location
				if not _valid_fields(line,allowed): return "变量错误 · "+location+"　可用 "+", ".join(allowed)
	if JSON.stringify(p,"  ").to_utf8_buffer().size() > LIMIT: return "叙事包超过 256 KiB"
	return ""


static func mix(a,b,percent):
	if not Views._number(percent) or validate(a) or validate(b): return {}
	if percent == 100: return b.duplicate(true)
	var out = a.duplicate(true)
	if percent == 0: return out
	for key in out.view.weights:
		out.view.weights[key] = roundi(lerpf(a.view.weights[key],b.view.weights[key],percent/100.0))
	for group in ["motifs","concepts"]:
		for key in out.view[group]:
			if (group+key).hash()%100 < percent: out.view[group][key] = b.view[group][key]
	if percent >= 50:
		out.view.worldview = b.view.worldview
		out.prose.links = b.prose.get("links",{}).duplicate(true)
		out.prose.form = b.prose.form
		out.prose.border_note = b.prose.border_note
	# 同一题的题名与正文一同取用，战报史评跟随正文。排序和世界种子不影响混合。
	for group in ["annual","prose","memory"]:
		var dst = out.memory if group == "memory" else out[group].lines
		var src = b.memory if group == "memory" else b[group].lines
		for key in dst:
			if (group+key).hash()%100 >= percent: continue
			dst[key] = src[key].duplicate()
			if group == "annual":
				out.annual.notes.erase(key)
				if b.annual.notes.has(key): out.annual.notes[key] = b.annual.notes[key]
	return out.duplicate(true)


static func read(path):
	var f = FileAccess.open(path,FileAccess.READ)
	if not f: return {"error":"无法打开文件"}
	if f.get_length() > LIMIT: return {"error":"文件超过 256 KiB"}
	var json = JSON.new()
	if json.parse(f.get_as_text()) != OK: return {"error":"JSON 第 %d 行 · %s" % [json.get_error_line(),json.get_error_message()]}
	if json.data is Dictionary and (json.data.has("literature_patch") or json.data.has_all(["base","documents"])):
		return {"error":"此扩展缺少国史和战报。请导入完整叙事包。"}
	var notice = ""
	# 旧版整组缺失时补通用句式，不动原有自定义内容。
	if json.data is Dictionary and json.data.get("prose") is Dictionary and json.data.prose.get("lines") is Dictionary:
		var lines = json.data.prose.lines
		if not lines.has("retreat"): lines.retreat = prose.common.retreat.duplicate()
		var yearly = json.data.get("annual")
		if yearly is Dictionary and yearly.get("lines") is Dictionary and not yearly.lines.has("retreat"):
			yearly.lines.retreat = reports.common.retreat.duplicate()
		if not LONG_TOPICS.any(func(key): return lines.has(key)):
			for key in LONG_TOPICS: lines[key] = prose.common[key].duplicate()
		# 旧试验包含独立篇目。只在内存中取出国史、战报与共用设置。
		for key in ["literature","documents"]:
			if json.data.erase(key):
				notice = "仅载入国史、战报与共用设置。请另行导出以保留旧稿。"
	var issue = validate(json.data)
	if not issue:
		json.data.schema = 1
		for key in json.data.view.weights: json.data.view.weights[key] = int(json.data.view.weights[key])
	return {"error":issue} if issue else {"error":"","pack":json.data,"notice":notice}


static func write(path,p):
	var issue = validate(p)
	if issue: return issue
	if path.get_extension().to_lower() != "json": return "请选择 JSON 文件"
	var temp = path+"."+Crypto.new().generate_random_bytes(8).hex_encode()+".tmp"
	var f = FileAccess.open(temp,FileAccess.WRITE)
	if not f: return "无法创建临时文件"
	f.store_string(JSON.stringify(p,"  "))
	f.flush()
	var failed = f.get_error() != OK
	f.close()
	if failed or read(temp).get("error") or FileAccess.get_file_as_string(temp) != JSON.stringify(p,"  "):
		DirAccess.remove_absolute(temp)
		return "写入未通过复核"
	if DirAccess.rename_absolute(temp,path) != OK:
		DirAccess.remove_absolute(temp)
		return "无法保存文件"
	return ""


static func _target(id):
	return Civilizations.personal(id) or (id in views.profiles and id != "neutral")


static func active(id):
	if _target(id) and FileAccess.file_exists(DIR+id+".json"):
		return read(DIR+id+".json")
	return {"error":"","pack":preset(id)}


static func installed():
	var result = {}
	for file in DirAccess.get_files_at(DIR) if DirAccess.dir_exists_absolute(DIR) else []:
		var id = file.get_basename()
		if file.get_extension() != "json" or not _target(id): continue
		var row = active(id)
		if row.error: push_warning(id+" · "+row.error)
		else: result[id] = row.pack
	return result


static func apply(id,p):
	if not _target(id): return "请先保存要绑定的国家"
	if DirAccess.make_dir_recursive_absolute(DIR) != OK: return "无法建立本地叙事目录"
	var issue = write(DIR+id+".json",p)
	if not issue: version += 1
	return issue


static func reset(id):
	if not _target(id): return "国家编号无效"
	var path = DIR+id+".json"
	if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK: return "无法恢复默认"
	version += 1
	return ""
