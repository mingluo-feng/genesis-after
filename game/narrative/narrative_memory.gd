extends RefCounted
## 每次重提都要有一个早年出处和一条较晚的实录。只向后追加，不给旧年份回填结局。
const C = preload("res://game/history/chronicle.gd")
const Packs = preload("res://simulation/countries/civilizations.gd")
const Views = preload("res://game/narrative/narrative_perspective.gd")
static var PATH = preload("res://game/game_files.gd").path("data/history/memories.json")
const FIELDS = {
	"return":["region","times"],"scar":["region"],"alternative":["old","region","preference"],
	"balance":["old","region"],"surpass":["region"],"burden":["region"],
	"recover":[],"remember":[],"apply":["level"],"sequel":["level","wait"],
	"boundary":["region","target","absence"],"revisit":["region","target","absence"],"custom":[]}
var _book
var _views
var _data
var _states = {}
var _years = []


func _init(views=null):
	_views = views
	if not views:
		_views = Views.new()
		_views.load_defaults()
	var error = configure(JSON.parse_string(FileAccess.get_file_as_string(PATH)))
	if error: push_error(error)


static func _plain(s):
	if not s is String or s.strip_edges().is_empty() or s.length() > 160: return false
	for mark in ["〔","〕","←","\n","\r","\t","[","]"]:
		if s.contains(mark): return false
	return true


static func _valid(key,pair):
	if key not in FIELDS or not pair is Array or pair.size() < 2 or pair.size() > 17: return false
	for i in pair.size():
		var line = pair[i]
		if not _plain(line): return false
		# 题名绑定旧事，不能随间隔年数或新地点改变。
		var rest = line.replace("{gap}","") if i > 0 else line
		var allowed = ["old"] if i == 0 and key == "balance" else FIELDS[key]
		for name in allowed: rest = rest.replace("{"+name+"}","")
		if rest.contains("{") or rest.contains("}"): return false
	return true


# 改变周年设置时重算索引。无效的局部包不能破坏已有记忆。
func configure(data):
	if not data is Dictionary or data.size() != 5 or data.get("schema") != 1 or not data.get("anniversaries") is Array:
		return "记忆库版本或周年表无效"
	for field in ["rules","profiles","custom"]:
		if not data.get(field) is Dictionary: return "缺少记忆库字段 "+field
	var prior = 0
	for n in data.anniversaries:
		if not (n is int or n is float) or not is_finite(n) or n <= prior or n != int(n):
			return "周年须为递增正整数"
		prior = n
	var weights = _views.profile("neutral").weights
	if data.rules.size() != FIELDS.size(): return "记忆规则数量不匹配"
	for key in FIELDS:
		var rule = data.rules.get(key)
		if not rule is Dictionary or not weights.has(rule.get("axis")) or not Views._number(rule.get("base")):
			return "记忆权重无效 "+key
		if not _valid(key,[rule.get("name"),rule.get("text")]): return "题名或典故无效 "+key
	for id in data.profiles:
		if not _plain(id) or not data.profiles[id] is Dictionary: return "文明记忆包无效"
		for key in data.profiles[id]:
			if not _valid(key,data.profiles[id][key]): return id+" 的典故无效 "+str(key)
	for key in data.custom:
		if not _plain(key) or not _valid("custom",data.custom[key]): return "扩展规则典故无效"
	_data = data.duplicate(true)
	_data.anniversaries = data.anniversaries.map(func(n): return int(n))
	if _book: build(_book)
	return ""


func build(book):
	_book = book
	_states = {}
	_years = []
	return append_sealed()


func append_sealed():
	if not _data: return self
	for year in range(_years.size(),_book.by_year.size()):
		_years.append([])
		for item in _book.by_year[year]:
			if not _states.has(item.country):
				_states[item.country] = {"losses":{},"choices":{},"custom":{},"borders":{},"counts":{}}
			_observe(item,_states[item.country])
	return self


static func _count(n):
	return "一" if n == 1 else C.year(int(n)).trim_suffix("年")


static func _duration(n):
	return "两年" if n == 2 else _count(n)+"年"


func _pair(key,old,now,fields={},more=[]):
	if not old or old.year >= now.year or old.country != now.country: return
	fields.gap = _duration(now.year-old.year)
	var family = {"remember":"recover","sequel":"apply"}.get(key,key)
	var id = family+"/"+old.anchor
	var counts = _states[now.country].counts
	var occurrence = counts.get(key,0)
	counts[key] = occurrence+1
	_years[now.year].append({"key":key,"id":id,"origin":old,"current":now,"pieces":[old]+more+[now],
		"fields":fields,"world":now.actor != now.country,"occurrence":occurrence})


func _prior(item,topic):
	for id in item.sources:
		var e = _book.graph.entries[id]
		for old in _book.by_year[e.round]:
			if old.anchor == id and old.country == item.country and old.topic == topic: return old
	return {}


func _observe(x,s):
	var f = x.facts
	match x.topic:
		"founding": s.founding = x
		"scout_loss":
			s.losses[f.region] = x
			if f.fraction == 0.5 and not s.has("half"): s.half = x
		"last_ration":
			if s.has("half"): _pair("burden",s.half,x,{"region":s.half.facts.region})
			s.end = x
		"return_claim":
			_pair("return",_prior(x,"repulse"),x,{"region":f.region,"times":"两" if f.failures == 2 else _count(f.failures)})
		"costly_claim":
			var loss = _prior(x,"scout_loss")
			_pair("scar",loss,x,{"region":f.region})
			if loss and loss.year == x.year and not s.has("scar"): s.scar = x
		"population_peak":
			if s.has("scar") and s.has("founding") and not s.has("peak") and f.old == s.founding.facts.pop:
				_pair("surpass",s.scar,x,{"region":s.scar.facts.region},[s.founding])
			s.peak = x
		"choice_claim":
			# alternative 是试算中本来会选的地方。只有后来实际取得，才有后半句。
			if not s.choices.has(f.alternative): s.choices[f.alternative] = x
		"claim":
			var prior = s.choices.get(f.region)
			if prior:
				var p = prior.facts
				_pair("alternative",prior,x,{"old":p.region,"region":f.region,
					"preference":Packs.PREFERENCES.get(p.preference,p.preference)})
				s.choices.erase(f.region)
		"unchanged_population":
			if f.lost or f.sent <= 0: return
			var claim = _prior(x,"claim")
			if not claim: return
			if not s.has("balance"):
				s.balance = x
				s.site = claim
			elif (x.year-s.balance.year) in _data.anniversaries:
				_pair("balance",s.balance,x,{"old":s.site.facts.region,"region":claim.facts.region},[s.site,claim])
		"famine":
			if not s.has("hunger") or s.hunger.year < x.year-1:
				s.hunger = x
				s.erase("recovery")
		"empty_stores":
			var e = _book.graph.entries[x.anchor]
			if not s.has("hunger") or s.hunger.year < f.start or e.data.short != 0 or e.data.eat <= 0: return
			if not s.has("recovery"):
				s.recovery = x
				_pair("recover",s.hunger,x)
			elif (x.year-s.hunger.year) in _data.anniversaries:
				_pair("remember",s.hunger,x,{},[s.recovery])
		"first_use":
			var start = _prior(x,"discovery")
			if start and start.year < x.year:
				_pair("apply",start,x,{"level":_count(f.level)})
				s.used = x
				s.start = start
		"discovery":
			if s.has("used") and s.used.facts.level+1 == f.level and s.used.year < x.year:
				_pair("sequel",s.start,x,{"level":_count(s.used.facts.level),
					"wait":_duration(s.used.year-s.start.year)},[s.used])
		"border_legacy":
			if not f.has("since_zero") or not s.has("end") or s.end.year != x.year-f.since_zero: return
			var loss = s.losses.get(f.target)
			var place = {"region":f.region,"target":f.target,"absence":_duration(f.since_zero)}
			if loss and loss.year < s.end.year and not s.borders.has([f.region,f.target]):
				_pair("revisit",loss,x,place,[s.end])
			elif not s.borders.has(f.region):
				_pair("boundary",s.end,x,place)
			s.borders[[f.region,f.target]] = true
			s.borders[f.region] = true
		"custom":
			if not _data.custom.has(f.rule): return
			if not s.custom.has(f.rule): s.custom[f.rule] = x
			elif s.custom[f.rule] and s.custom[f.rule].year < x.year:
				_pair("custom",s.custom[f.rule],x)
				s.custom[f.rule] = null


# 组合选用的都是已成立的素材。默认只保存关键编号，完整核验时展开每年的连续证据。
func _render(row,reader,weights,expand):
	var x = row.current
	var rule = _data.rules[row.key]
	var style = _data.profiles.get(reader,{})
	var pair = style.get(row.key,[rule.name,rule.text])
	var family = row.id.get_slice("/",0)
	var title = style.get(family,[_data.rules[family].name])[0]
	if row.key == "custom":
		pair = _data.custom[x.facts.rule]
		title = pair[0]
	# 战报显示最能核对说法的几个旧编号。完整证据仍保留在 sources。
	var citations = [row.origin.anchor]
	if row.key in ["alternative","surpass"]:
		citations.push_front(row.origin.sources.front())
	elif row.key == "sequel":
		citations.append(row.pieces[1].anchor)
	elif row.key == "balance":
		citations.push_front(row.pieces[1].anchor)
	var proof = {}
	for item in row.pieces:
		if expand:
			for e in _book.evidence(item): proof[e.id] = e
		else:
			for id in item.sources: proof[id] = _book.graph.entries[id]
	if expand and row.key == "surpass":
		# “首次超过开国人数”还需逐年核实此前所有年末的人口。
		for n in range(1,x.year):
			for id in _book.graph.by_year[n]:
				var e = _book.graph.entries[id]
				if e.country == x.country and e.kind == "settlement": proof[id] = e
	var entries = proof.values()
	entries.sort_custom(func(a,b): return a.round < b.round if a.round != b.round else a.seq < b.seq)
	var line = pair[1+row.occurrence % (pair.size()-1)]
	return {"id":row.id,"key":row.key,"name":title.format(row.fields),"text":line.format(row.fields),
		"year":x.year,"anchor":x.anchor,"origin":row.origin.anchor,"start":row.origin.year,
		"country":x.country,"actor":x.actor,"reader":reader,"world":row.world,
		"axis":rule.axis,"score":int(rule.base)+int(weights[rule.axis]),
		"citations":citations,"sources":entries.map(func(e): return e.id)}


func select(country,first,last,reader,expand=false):
	var out = []
	if not _years or first > last: return out
	var weights = _views.profile(reader).weights
	for n in range(maxi(0,first),mini(last+1,_years.size())):
		for row in _years[n]:
			if not country or row.current.country == country:
				out.append(_render(row,reader,weights,expand))
	return out


# 单国战报只链接本国记录。跨国余影响应留给可切换主体的通史。
func recall(country,n,reader):
	if n < 1 or n >= _years.size() or not _years[n]: return {}
	var best = {}
	for story in select(country,n,n,reader):
		if story.world: continue
		# 同一结构连续出现时留给长卷收录，年度正文不连年套用同一典故。
		if _years[n-1].any(func(previous): return previous.current.country == country and previous.key == story.key):
			continue
		if not best or story.score > best.score: best = story
	return best
