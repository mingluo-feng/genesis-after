extends RefCounted
## 语言包只产生引语。字段、预览和条件共用目录，不向模板暴露世界对象。
const Files = preload("res://game/game_files.gd")
static var PRESETS = Files.path("data/voices/")
static var MODS = Files.path("mods/data/voices/")
const MAX_BYTES = 128 * 1024
const DEFAULTS = {"we":"我们","people":"国民"}
static var events = JSON.parse_string(FileAccess.get_file_as_string(Files.path("data/voice_events.json")))
# 旧包可以保留这两项。纯观察不会生成它们，也不在编辑器中新建它们。
const INACTIVE = ["take","release"]


static func variables(key):
	if key in INACTIVE:
		return DEFAULTS.keys()
	var keys = DEFAULTS.keys()+events[key].sample.keys()
	if "region" in keys and "terrain" in keys:
		keys.append("place")
	return keys


static func _plain(value,limit):
	if not value is String or value.strip_edges().is_empty() or value.length() > limit:
		return false
	for ch in value:
		if ch in "〔〕←" or ch.unicode_at(0) < 32:
			return false
	return true


static func problem(pack,secondary=false):
	if not pack is Dictionary or (pack.get("schema") != 1 and pack.get("schema") != 2) or not pack.get("lines") is Dictionary:
		return "需要第 1 或 2 版语言包和 lines 句式表。"
	for key in pack:
		if pack.schema == 2 and key in ["keywords","mix"]:
			continue
		if key not in ["schema","name","we","people","lines"]:
			return "未知语言包字段 "+str(key).left(24)
	var words = pack.get("keywords",[])
	if not words is Array or words.size() > 12:
		return "最多填写 12 个推荐关键词。"
	for word in words:
		if not _plain(word,16) or "，" in word or "," in word:
			return "每个关键词限 1 至 16 字，不能包含逗号。"
	if pack.has("mix"):
		var mix = pack.mix
		if secondary or not mix is Dictionary or mix.size() != 2 or not mix.has("voice"):
			return "副文风需要独立的语言包，不能嵌套混合包。"
		var p = mix.get("percent")
		if typeof(p) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(p) or p != floorf(p) or p < 1 or p > 99:
			return "副文风占比须为 1 至 99 的整数。"
		var error = problem(mix.voice,true)
		if error:
			return "副文风 · "+error
	for key in ["name","we","people"]:
		var value = pack.get(key,DEFAULTS.get(key))
		if not _plain(value,16) or "{" in value or "}" in value:
			return "名称和称谓限 1 至 16 字，不能含花括号或引用标记。"
	for key in pack.lines:
		if (not events.has(key) and key not in INACTIVE) or (pack.schema == 1 and key.begins_with("annals.")):
			return "未知事件 "+str(key).left(24)
		var lines = pack.lines[key]
		var label = key if key in INACTIVE else events[key].label
		if not lines is Array or lines.is_empty() or lines.size() > 12:
			return label+"需要 1 至 12 句。"
		for line in lines:
			if not _plain(line,120):
				return label+"每句限 1 至 120 字，不能含换行、制表符或史料引用标记。"
			var rest = line.replace("{tile}","{region}")
			for field in variables(key):
				rest = rest.replace("{"+field+"}","")
			if "{" in rest or "}" in rest:
				return label+"含未知变量或不成对的花括号。"
	if pack.schema == 2 and JSON.stringify(pack,"  ").to_utf8_buffer().size() > MAX_BYTES:
		return "合并后超过 128 KiB，请精简句式。"
	return ""


static func read_file(path):
	var file = FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length() > MAX_BYTES:
		return {"error":"无法读取文件，语言包上限 128 KiB。"}
	var json = JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return {"error":"JSON 格式错误，请检查第 %d 行。" % json.get_error_line()}
	var error = problem(json.data)
	return {"error":error} if error else {"pack":json.data}


static func _matches(spec,data):
	for field in spec.get("when",{}):
		if not data.has(field) or data[field] != spec.when[field]:
			return false
	return true


static func matches(pack,story):
	var hits = []
	for word in pack.get("keywords",[]):
		if story.findn(word) >= 0 and word not in hits:
			hits.append(word)
	return hits


static func _key(pack,kind,data):
	# 特殊情形优先。没有对应句式时尝试同一事件的一般句式。
	for key in events:
		if key.begins_with(kind+".") and pack.lines.has(key) and _matches(events[key],data):
			return key
	return kind if events.has(kind) and pack.lines.has(kind) else ""


static func _line(pack,selected,data,index):
	if selected == "":
		return ""
	var fields = {}
	for key in DEFAULTS:
		fields[key] = pack.get(key,DEFAULTS[key])
	for field in events[selected].sample:
		if not data.has(field):
			return ""
		var value = data[field]
		fields[field] = String.num(value,6).trim_suffix(".0") if value is float else str(value)
	if fields.has("region") and fields.has("terrain"):
		fields.place = data.region+"（"+data.terrain+"）"
	var lines = pack.lines[selected]
	return lines[posmod(index,lines.size())].replace("{tile}","{region}").format(fields)


static func render(pack,kind,data,index):
	return _line(pack,_key(pack,kind,data),data,index)


static func choices(pack,kind,data):
	var first = _key(pack,kind,data)
	var other = pack.mix.voice if pack.has("mix") else null
	var second = _key(other,kind,data) if other else ""
	# 已写的特殊情形胜过另一套中的一般句式。
	if second == "" or (second == kind and first != "" and first != kind):
		return [] if first == "" else [{"pack":pack,"key":first,"percent":100}]
	if first == "" or (first == kind and second != kind):
		return [{"pack":other,"key":second,"percent":100}]
	var weight = int(pack.mix.percent)
	return [{"pack":pack,"key":first,"percent":100-weight},{"pack":other,"key":second,"percent":weight}]


static func pick(pack,kind,data,identity):
	var options = choices(pack,kind,data)
	if options.is_empty():
		return ""
	var choice = options[0]
	if options.size() == 2 and (identity+"#voice").sha256_text().left(8).hex_to_int() % 100 >= choice.percent:
		choice = options[1]
	return _line(choice.pack,choice.key,data,identity.hash())


static func quote(pack,event):
	# 只按事件标识选句。翻页、重放和预览都不消耗模拟随机数。
	return pick(pack,event.kind,event.data,event.id)
