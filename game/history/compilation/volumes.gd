extends RefCounted
## 一国一条时间线。只在当年落笔以后编选。逐年返回新版本，旧卷只以编号关联。
const Charter = preload("charter.gd")
const Manuscript = preload("res://text_core/records/manuscript.gd")
const Mix = preload("res://text_core/records/mix.gd")
const Synopsis = preload("synopsis.gd")
const VERSION = "volumes-2"
const REASONS = ["必记","旧事有下文","本国所重","多份记录相合","族录独载","年鉴选记"]
var _first = -1
var _due = -1
var _number = 0
var _pool = {}
var _drafts = {}
var _open_years = {}
var _volumes = {}
var _latest = {}
var _titles = {}
var _census = {}
var _styles = {}
var _names = {}


# 仅用正式传稿接口取得当年的人口和文风证据。快照、旁注、正式文章均不送入。
func _voices(packet):
	var entries = {}
	var refs = packet.evidence.keys()
	refs.sort()
	for ref in refs:
		var e = packet.evidence[ref]
		if e.has("evidence") and (e.kind=="settlement" or e.evidence.get("narrators")):
			entries[ref] = e
	var facts = Manuscript.start({"refs":[],"kind":"国史","facts":{},"text":""},entries).facts
	_census.merge(facts.population)
	_styles.merge(facts.styles)
	_names.merge(facts.names,true)


func _collect(page,packet):
	var n = page.context.year
	for d in page.decisions.values():
		if "待续" in d.tags: _open_years[d.id] = n
		if not d.chosen and not d.species: continue
		# 等待落笔的内容只供到期提取。族录单独入卷时用本笔中性事实，族语另列原文。
		_drafts[d.id] = {"year":n,"id":d.id,"no":d.no,"kind":d.kind,"reason":d.reason,
			"fact":Synopsis.extract(packet.rows[d.id],packet,d),
			"base":packet.rows[d.id].text,"national":d.text,"refs":d.refs,"species":d.species}
	var waiting = {}
	for item in page.waiting: waiting[item.id] = true
	var records = []
	for item in page.written:
		var draft = _drafts[item.id]
		var local = not item.sid.is_empty()
		var note = draft.species[item.sid] if local else {}
		records.append({"id":draft.id,"no":draft.no,"kind":draft.kind,"year":item.year,"written":n,
			"sid":item.sid,"fact":draft.fact,"reason":"族录" if local else draft.reason,
			"source":note.title if local else "年鉴","quote":note.text if local else draft.national,
			"base":draft.base if local else draft.national,"refs":[item.id] if local else draft.refs})
	for item in page.written:
		if not waiting.has(item.id): _drafts.erase(item.id)
	return records


static func _include(pool,record):
	var row = pool.get_or_add(record.id,{"id":record.id,"year":record.year,"no":record.no,
		"kind":record.kind,"fact":record.fact,"base":record.base,"refs":record.refs,"sources":[],"reason":record.reason})
	row.sources.append(record)
	if not record.sid:
		row.base = record.base
		row.refs = record.refs
		row.reason = record.reason


static func _rank(row,rule):
	if row.reason=="必记": return 0
	if row.refs.size()>1: return 1
	if Charter.matches(rule,row.kind) or row.reason=="本国偏好": return 2
	if row.sources.size()>1: return 3
	if row.reason=="族录": return 4
	return 5


static func _earlier(a,b):
	if a.year!=b.year: return a.year<b.year
	if a.no!=b.no: return a.no.naturalnocasecmp_to(b.no)<0
	return a.id<b.id


static func _select(pool,rule):
	var rows = pool.values()
	rows.sort_custom(func(a,b):
		var x = _rank(a,rule)
		var y = _rank(b,rule)
		return x<y if x!=y else _earlier(a,b))
	var count = rows.filter(func(row):return row.reason=="必记").size()
	var selected = rows.slice(0,count+rule.limit)
	var omitted = []
	for i in rows.size():
		var row = rows[i]
		var basis = REASONS[_rank(row,rule)]
		if i<selected.size(): row.basis = basis
		else: omitted.append({"id":row.id,"basis":basis,"no":row.no})
	selected.sort_custom(_earlier)
	return {"lines":selected,"omitted":omitted}


func _render(lines):
	var population = {}
	var total = 0
	for census in _census.values():
		for sid in census:
			if census[sid]<=0: continue
			population[sid] = population.get(sid,0)+census[sid]
			total += census[sid]
	# 只在同年互换题材，不动正式算法给各族的份额，也不改呈现次序。
	var ordered = lines.duplicate()
	if total:
		var slots = Mix._schedule(population,total,lines.size())
		for i in ordered.size():
			var sid = slots[i].id
			if ordered[i].sources.any(func(r):return r.sid==sid): continue
			for j in ordered.size():
				if j==i or ordered[j].year!=ordered[i].year: continue
				if ordered[j].sources.any(func(r):return r.sid==slots[j].id): continue
				if not ordered[j].sources.any(func(r):return r.sid==sid): continue
				var swap = ordered[i]
				ordered[i] = ordered[j]
				ordered[j] = swap
				break
	var passages = ordered.map(func(line):return {"text":line.base})
	var plan = Mix.history({"facts":{"styles":_styles},"base":{"passages":passages}},population,total)
	for i in ordered.size():
		var line = ordered[i]
		line.text = plan[i].text if plan else line.base
		line.voice = plan[i] if plan else {}
	return {"population":population,"census":_census.keys(),"names":_names}


func _edition(page,number,first,last,cause,pool):
	var pick = _select(pool,page.policy.charter.nation)
	var lines = pick.lines
	var prev = _latest.get(number,{})
	var data = {"schema":VERSION,"volume":number,"version":prev.get("version",0)+1,
		"parent":prev.get("id",""),"first":first,"last":last,"year":page.context.year,
		"context":page.context,"cause":cause,"lines":lines,"available":pool.size(),"omitted":pick.omitted}
	if not prev: data.voice = _render(lines)
	else:
		# 追记逐字引用后出的稿件，原卷口吻与篇内人口不重新计算。
		for line in lines: line.text = line.sources.front().quote
	var facts = Synopsis.merge(prev.get("facts",{}),lines)
	data.synopsis = Synopsis.compose(facts,page.policy.charter.nation)
	# 同国后卷同题时，以本卷起年区分。早已成书的标题不受影响。
	var name = data.synopsis.title
	if _titles.has(name) and _titles[name]!=number:
		data.synopsis.title = Synopsis._year(first)+" · "+name
	else: _titles[name] = number
	data.id = JSON.stringify([page.policy.charter.nation,data], "",true).sha256_text()
	_latest[number] = {"id":data.id,"version":data.version,"first":first,"last":last,"facts":facts}
	return data


func append_year(page,packet):
	var rule = page.policy.charter.nation
	var n = page.context.year
	if _first<0:
		_first = n
		_due = maxi(1,n)+rule.span-1
	_voices(packet)
	var changes = []
	var additions = {}
	for record in _collect(page,packet):
		var targets = {}
		var earlier = _volumes.get(record.year,0)
		if rule.revise:
			if earlier: targets[earlier] = true
			for ref in record.refs:
				var old = _volumes.get(_open_years.get(ref,-1),0)
				if old: targets[old] = true
		for number in targets: _include(additions.get_or_add(number,{}),record)
		if not earlier or not rule.revise: _include(_pool,record)
	for number in additions:
		var old = _latest[number]
		changes.append(_edition(page,number,old.first,old.last,"追补",additions[number]))
	# 没有写入的年份不会单独生成空卷。观察者翻到篇末不构成封卷理由。
	if _pool and (n>=_due or page.stopped):
		_number += 1
		var cause = "解体封卷" if page.stopped else "定期成卷"
		changes.append(_edition(page,_number,_first,n,cause,_pool))
		for y in range(_first,n+1): _volumes[y] = _number
		_first = n+1
		_due = n+rule.span
		_pool = {}
		_census = {}
		_styles = {}
		_names = {}
	for id in _open_years.keys():
		if _open_years[id]+rule.memory+rule.interval<n: _open_years.erase(id)
	return {"editions":changes,"next":_due,"first":_first,"candidates":_pool.size()}
