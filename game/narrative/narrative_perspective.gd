extends RefCounted
## 阅读层。用不同的价值权重重排同一批素材，不把意象、提问或分数写回事件。
static var PATH = preload("res://game/game_files.gd").path("data/history/perspectives.json")
const TERMS = ["people","land","food","loss","birth","discovery","scout"]
var _data = {}


static func _text(s):
	if not s is String or s.strip_edges().is_empty() or s.length() > 160: return false
	for mark in ["〔","〕","[","]","\n","\r","\t"]:
		if s.contains(mark): return false
	return true


static func _number(n):
	return (n is int or n is float) and n >= 0 and n <= 100 and n == int(n)


static func _keys(d,keys):
	return d is Dictionary and d.size() == keys.size() and d.has_all(keys)


static func _profile_error(p,axes):
	if not _keys(p,["name","worldview","weights","concepts","motifs"]): return "视角字段不完整或有未知字段"
	if not _text(p.name) or not _text(p.worldview): return "名称或世界观无效"
	if not _keys(p.concepts,TERMS): return "概念键不匹配"
	for key in TERMS:
		if not _text(p.concepts[key]): return "无效概念 "+key
	if not _keys(p.weights,axes) or not _keys(p.motifs,axes): return "权重或意象与价值轴不匹配"
	for key in axes:
		if not _number(p.weights[key]): return "权重应为 0 至 100 的整数 "+key
		var pair = p.motifs[key]
		if not pair is Array or pair.size() != 2 or not _text(pair[0]) or not _text(pair[1]):
			return "意象与提问无效 "+key
	return ""


static func validate(data):
	if not _keys(data,["schema","axes","topics","rules","profiles"]) or not _number(data.schema) or data.schema != 1:
		return "视角库结构或版本错误"
	for field in ["axes","topics","rules","profiles"]:
		if not data[field] is Dictionary: return field+" 应为字典"
	for key in data.axes:
		if not _text(key) or not _text(data.axes[key]): return "价值轴无效"
	if not data.axes.has("credit") or not data.profiles.has("neutral") or not data.topics.has("custom"):
		return "缺少首次权重 credit、默认视角 neutral 或扩展主题 custom"
	for group in ["topics","rules"]:
		for key in data[group]:
			var row = data[group][key]
			if not _text(key) or not row is Array or row.size() != 5 or not _text(row[0]) or not _number(row[1]):
				return group+" 主题格式错误 "+str(key)
			if not row[4] is String or (row[4] and row[4] not in TERMS):
				return group+" 概念无效 "+key
			if not row[2] in data.axes or not row[3] in data.axes or row[2] == row[3]:
				return group+" 主题须指定两条不同的价值轴 "+key
	for id in data.profiles:
		if not _text(id): return "视角编号无效"
		var error = _profile_error(data.profiles[id],data.axes.keys())
		if error: return id+" "+error
	return ""


# 先完整校验，失败时保留上一份可用配置。外部传入的字典在此复制。
func configure(data):
	var error = validate(data)
	if not error: _data = data.duplicate(true)
	return error


func load_defaults():
	return configure(JSON.parse_string(FileAccess.get_file_as_string(PATH)))


func install(id,pack):
	if not _data or not _text(id): return "缺少视角库或编号无效"
	var error = _profile_error(pack,_data.axes.keys())
	if not error: _data.profiles[id] = pack.duplicate(true)
	return error


func _resolve(id):
	return id if _data.profiles.has(id) else "neutral"


func profile(id):
	return _data.profiles[_resolve(id)].duplicate(true)


# 史事本身的分量与叙述者的偏好分列。连续年数封顶，避免多年空账压过新事件。
static func _circumstance(item):
	var f = item.facts
	match item.topic:
		"scout_loss": return roundi(20*f.fraction)
		"return_claim": return mini(12,3*f.failures)
		"border_legacy": return 18 if f.has("since_zero") else 0
		"fallow","research_run","land_run","empty_stores": return mini(10,f.years)
	return 0


func _read(item,reader,position):
	var row = _data.topics.get(item.topic,_data.topics.custom)
	if item.topic == "custom": row = _data.rules.get(item.facts.rule,row)
	var pack = _data.profiles[reader]
	var weights = pack.weights
	var main = row[2]
	var second = row[3]
	var values = {main:roundi(0.4*weights[main]),second:roundi(0.2*weights[second])}
	var focus = main if values[main] >= values[second] else second
	var first = 0
	if item.facts.get("first",false):
		first = 8+roundi(0.1*weights.credit)
	var extra = _circumstance(item)
	var score = int(row[1])+values[main]+values[second]+first+extra
	var pair = pack.motifs[focus]
	return {"material":item,"reader":reader,"label":row[0],"score":score,"position":position,
		"basis":{"base":int(row[1]),"values":values,"first":first,"circumstance":extra},
		"lens":{"axis":focus,"value":_data.axes[focus],"image":pair[0],"question":pair[1],
			"concept":row[4],"term":pack.concepts.get(row[4],"")}}


# 先限制可见年代和史事主体，再排序。同分沿用封存次序，不用随机数或分支编号破平局。
func rank(book,reader,subject="",first=0,last=-1):
	var rows = []
	var id = _resolve(reader)
	for item in book.select(subject,first,last):
		rows.append(_read(item,id,rows.size()))
	rows.sort_custom(func(a,b):
		return a.score > b.score if a.score != b.score else a.position < b.position)
	return rows


# 这里挑选段落主材，所有明细仍在 book。避免同一事件或同一国家同一主题占满版面。
func choose(book,reader,subject="",first=0,last=-1,limit=3):
	var picks = []
	if limit <= 0: return picks
	var anchors = {}
	var topics = {}
	for row in rank(book,reader,subject,first,last):
		var item = row.material
		if not topics.has(item.country): topics[item.country] = {}
		var key = item.topic if item.topic != "custom" else "custom/"+item.facts.rule
		if anchors.has(item.anchor) or topics[item.country].has(key): continue
		anchors[item.anchor] = true
		topics[item.country][key] = true
		picks.append(row)
		if picks.size() >= limit: break
	return picks
