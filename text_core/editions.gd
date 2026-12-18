extends RefCounted
## 正式版与测试台共用译笔选择、回退和记忆规则。只加载数据文件，不运行外部脚本。
const Core = preload("res://text_core/engine.gd")
const Files = preload("res://game/game_files.gd")
const Packs = preload("res://simulation/countries/civilizations.gd")
const Writing = preload("res://text_core/records/writing.gd")
const MEMORY = 3
static var _catalog = null
static var _skills = {}

static func catalog():
	if _catalog != null: return _catalog
	_catalog = {}
	var path = Files.path("data/translators.json")
	if not FileAccess.file_exists(path): return _catalog
	var json = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK: return _catalog
	var data = json.data
	if not data is Dictionary or not data.get("bindings") is Dictionary: return _catalog
	if not data.get("pens") is Array or not data.get("blind") is Array: return _catalog
	for skill in data.bindings:
		if skill not in Packs.pen_skills(): continue
		var slot = data.bindings[skill]
		if not (slot is float or slot is int) or slot != floor(slot): continue
		var i = int(slot)
		if i < 0 or i >= mini(data.pens.size(),data.blind.size()): continue
		_skills[skill] = {"slot":i,"skill":skill,"specific":Core.new(data.pens[i]),"general":Core.new(data.blind[i])}
	for id in Packs.catalog().initial:
		var skill = Packs.builtin(id).get("national_pen","")
		if skill not in _skills: continue
		_catalog[id] = _skills[skill].merged({"reader":id,"name":Packs.builtin(id).name})
	return _catalog


static func for_reader(reader,skill=null):
	var defaults = catalog()
	if skill==null: return defaults.get(reader)
	if skill not in _skills: return null
	return _skills[skill].merged({"reader":reader,"name":defaults.get(reader,{}).get("name",reader)})


static func for_country(pages,cid):
	var entry = pages[0][cid][0]
	var data = entry.get("evidence",{}).get("inputs",{})
	var pair = for_reader(entry.civilization,data.get("national_pen"))
	if pair and data.has("pen_profile"): pair = pair.merged({"profile":data.pen_profile})
	if pair and data.has("country_name"): return pair.merged({"name":data.country_name},true)
	return pair


static func _usable(result):
	return not result.error and not result.original and result.text.strip_edges() != ""

# 实录国史与战报有不同的题材粒度。通用译笔只读正文、通用语义和盲测记忆。
static func render(pair,row,history=[]):
	if row.has("manuscript"):
		var writing = Writing.new(row.manuscript,pair.get("reader","") if pair else "")
		return compose(pair,writing,history)
	return _translate(pair,row,history) if pair else {"text":row.text,"pen":""}


static func compose(pair,writing,history=[],index=-1):
	var packet = writing.draft(index)
	var translated = _translate(pair,Writing.Manuscript.for_pen(packet),history) if pair else {"text":packet.species.text,"pen":""}
	translated.skill = pair.get("skill","") if pair else ""
	return writing.finish(packet,translated)


# 仅转换交给译笔的年份。实录、传稿、查证编号和连续年数都保持原值。
static func _dated(row,offset):
	var facts = row.facts.duplicate()
	for key in ["起年","止年","当年","末年","首年","连始","连末","停始","停末","复研","初返年","初得","首撤","首复","末得","末撤","终派"]:
		if facts.has(key): facts[key] += offset
	if facts.has("段落"):
		facts["段落"] = facts["段落"].duplicate(true)
		for items in facts["段落"]:
			for item in items:
				for key in ["first","year","began"]:
					if item.has(key): item[key] += offset
	if facts.has("换地"):
		facts["换地"] = facts["换地"].duplicate(true)
		for change in facts["换地"]: change["年"] += offset
	return row.merged({"year":row.year+offset,"facts":facts},true)


static func _translate(pair,row,history):
	var pen = pair.specific
	var options = {}
	if pair.has("dates"):
		row = _dated(row,1-pair.dates.founding)
		if pen.params.has("纪年"): options["纪年"] = pair.dates.calendar
	var custom = pair.has("profile") and not Packs.Design.problem(pair.profile)
	if custom and row.kind=="年报":
		var text = Packs.Design.annual(pair.profile,row)
		if text:
			var record = row.merged({"text":text,"events":Core.meaning(row.text),"fields":{},"tags":[]},true)
			return {"text":text,"error":"","original":false,"pen":"自编 · 正文文风","record":record,"refs":row.refs}
	var result = pen.translate(row,history,false,options)
	if not _usable(result):
		pen = pair.general
		var recent = []
		for prior in history:
			recent.append({"text":prior.text,"events":prior.events,"fields":prior.fields,"tags":prior.tags})
		result = pen.translate(row,recent,true)
		# 题材译笔仍须知道之前一年的实际题材。盲测调用前才会删去这些字段。
		if row.kind == "年报":
			for k in ["kind","topic","country","world","home","year","facts","id"]:
				result.record[k] = row[k]
	result.pen = pen.pen.title if _usable(result) else ""
	if custom and result.pen and row.kind in ["国史","国史长篇"]:
		var revised = Packs.Design.history(pair.profile,pair.skill,row,result.text)
		if revised.length()<=4800 and revised.count("\n\n")==result.text.count("\n\n"):
			result.text = revised
			result.record.text = revised
	return result


# 试读和正式史书共用卷题、附帖的归段规则，查证始终指向原段。
static func paragraphs(result,count):
	var parts = result.text.split("\n\n")
	var extra = result.get("record",{}).get("fields",{}).get("附段","")
	if count>0 and parts.size()==count+int("卷题" in extra)+int("回帖" in extra):
		if "卷题" in extra:
			parts[1] = parts[0]+"\n\n"+parts[1]
			parts.remove_at(0)
		if "回帖" in extra:
			parts[-2] += "\n\n"+parts[-1]
			parts.remove_at(parts.size()-1)
	return parts


static func step(pair,row,history,limit=MEMORY):
	var result = render(pair,row,history)
	if not pair: return result
	history.append(result.record)
	while history.size() > clampi(limit,0,10): history.pop_front()
	return result
