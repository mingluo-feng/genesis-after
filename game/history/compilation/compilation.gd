extends RefCounted
## 一个实例只接续一国的一条时间线。只接收已封存的年度史料，不持有世界、原始证据或 UI。
const Materials = preload("materials.gd")
const Writing = preload("res://text_core/records/writing.gd")
const Nominations = preload("nominations.gd")
const Charter = preload("charter.gd")
const VERSION = "compilation-1"
const REQUIRED = ["founded","fall","released","famine"]
const PRIORITIES = [
	["续事","国家","族录","变动","待续"],
	["续事","族录","国家","变动","待续"]
]
const WEIGHTS = {"discovery":6,"effective":5,"expand":4,"retreat":4,"explore":3,"feedback":2}
var _policy
var _last = {}
var _open = {}
var _previous = {}
var stopped = false
var _rules = {}
var _waiting = []
var _shelf = preload("volumes.gd").new()


func _init(prefer_species=false,slots=2):
	_policy = Materials.Manuscript.lock({"version":VERSION,"slots":maxi(0,slots),
		"priority":PRIORITIES[int(prefer_species)],"required":REQUIRED,"weights":WEIGHTS})


# 只允许首次封页前载入。旧的两种优先顺序保持为独立基准。
func configure(raw):
	if _last: return false
	var valid = Charter.validate(raw)
	if not valid: return false
	_rules = Materials.Manuscript.lock(valid)
	_policy = Materials.Manuscript.lock({"version":"compilation-2","slots":valid.nation.slots,
		"priority":["续事","本国偏好","国家","族录","变动","待续"],"required":REQUIRED,"weights":WEIGHTS,
		"charter":_rules})
	return true


func _custom(sid):
	return _rules.species.get(sid,_rules.species.default)


func _expire(page):
	var year = page.context.year
	for key in _open.keys():
		var items = _open[key]
		while items and year-items.front().year>_rules.nation.memory:
			page.expired.append(items.pop_front().id)
		if not items: _open.erase(key)
	for key in _previous.keys():
		if _previous[key].until<year:
			page.expired.append(_previous[key].id)
			_previous.erase(key)


func _accepts(ctx,branches):
	if stopped: return false
	if not _last: return true
	return continues(_last,ctx,branches)


static func continues(previous,ctx,branches):
	for key in ["world","country","rules"]:
		if ctx[key]!=previous[key]: return false
	if ctx.year!=previous.year+1: return false
	var branch = ctx.branch
	var seen = {}
	while branch!=previous.branch:
		if seen.has(branch) or not branches.has(branch): return false
		seen[branch] = true
		var fork = branches[branch]
		if fork.after!=previous.year: return false
		branch = fork.parent
	return true


# 只关联能从当期直接判定的结果。不同地点、行为、来源、资源方向不能串联。
static func _thread(r,proof):
	var v = r.values
	match r.kind:
		"expand":
			if r.place and v.get("success") is bool:
				return [[r.kind,r.place],v.success,"拓地"]
		"discovery": return [["discovery",r.id],false,"研究"]
		"effective":
			if proof.get("source"): return [["discovery",proof.source],true,"研究"]
		"feedback":
			if v.op in ["减少属性","转移资源"] and v.requested>0 and v.actual>=0:
				return [[r.kind,r.place,v.kind,v.id,v.rule,v.op,v.field,v.to],
					v.actual>=v.requested or is_equal_approx(v.actual,v.requested),"申请"]
	return []


func _follow(d,r,proof):
	var link = _thread(r,proof)
	if not link: return
	var key = JSON.stringify(link[0])
	var prior = _open.get(key,[])
	if link[1]:
		if not prior: return
		d.tags.append("续事")
		d.refs = prior.map(func(p):return p.id)+[d.id]
		match link[2]:
			"拓地": d.text = "此前%d次拓地未成，本年%s"%[prior.size(),r.text]
			"研究": d.text = "第%d年达标，本年%s"%[prior.front().year,r.text]
			"申请": d.text = "此前%d次未足额，本次已足额。%s"%[prior.size(),r.text]
		if _rules and link[2] in ["拓地","申请"]: d.text = "据旧录，"+d.text
		_open.erase(key)
	else:
		d.tags.append("待续")
		_open.get_or_add(key,[]).append({"id":r.id,"year":d.year,"text":r.text})


func _record(d,sid,title,topic,place,skill,line=""):
	if d.species.has(sid): return
	if _rules:
		var rule = _custom(sid)
		if rule.focus!="提名" and not Charter.matches(rule,d.kind):
			d.omitted[sid] = title+" · 只记"+rule.focus
			return
	var key = JSON.stringify([sid,skill,topic,place])
	var prior = _previous.get(key,{})
	d.species[sid] = {"title":title,"skill":skill,"previous":prior,"text":line if line else d.text}
	_previous[key] = {"id":d.id,"year":d.year}
	if _rules: _previous[key].until = d.year+_custom(sid).memory


func _consider(r,packet,notes):
	var d = {"id":r.id,"year":packet.context.year,"no":r.no,"text":r.text,"refs":[r.id],
		"kind":r.kind,"nation":[],"species":{},"tags":[],"chosen":false,"reason":""}
	if _rules: d.omitted = {}
	if r.kind=="discovery":
		d.text = "农业改良达到%d级。"%r.values.after
	_follow(d,r,packet.evidence[r.ref])
	var excerpts = []
	for note in notes.get("nation",[]):
		d.nation.append({"id":note.id,"title":note.title,"topic":note.topic})
		if r.kind!="settlement": continue
		var data = packet.evidence[r.ref].data
		if note.topic=="study" and data.has("study"):
			excerpts.append("本年研究新增%s。"%Materials.C.num(data.study))
		if note.topic=="stores" and data.after.has("food") and data.has("short"):
			excerpts.append("年末余粮%s，当年缺口%s。"%[Materials.C.num(data.after.food),Materials.C.num(data.short)])
	if excerpts: d.text = "".join(excerpts)
	# 多笔同数的结算提名不能认作某一族的确切经历。
	if r.kind!="settlement":
		for note in notes.get("species",[]):
			var aliases = packet.get("aliases",{})
			var actor = note.duplicate()
			actor.place = aliases.get(note.place,note.place)
			var event = {"region":aliases.get(r.place,r.place),"kind":r.kind}
			var line = Writing._sentence(event,actor) if r.kind!="conversion" else ""
			var subject = [note.place,r.place,r.kind]
			_record(d,note.sid,note.name+" · "+note.feature,note.topic,subject,note.id,line)
	# 有稳定族号的人口明细可直接留存。没有匹配的叙事技能时只用原文。
	if _rules and r.kind in ["birth","death","conversion"] and r.values.count>0:
		var sid = r.values.species
		var rule = _custom(sid)
		if rule.focus!="提名" and not d.species.has(sid):
			var local = packet.evidence[r.ref].evidence.inputs.local
			var title = local.names.get(sid,sid)+" · 直录"
			if not d.omitted.has(sid): _record(d,sid,title,r.kind,r.place,"")
	if r.kind=="feedback":
		var v = r.values
		if v.kind=="种族":
			var topic = JSON.stringify([v.op,v.field,v.to])
			var key = JSON.stringify([v.id,v.rule,topic,r.place])
			var request = _thread(r,{})
			# 国家可能已忘掉上次申请。按本族记忆判断是否要记本次足额。
			var take = not d.tags.is_empty()
			if _rules: take = request and (not request[1] or _previous.has(key))
			if take:
				_record(d,v.id,v.source+" · "+v.rule,topic,r.place,v.rule,r.text if _rules else "")
				if _rules and request[1]: _previous.erase(key)
		elif d.tags and v.kind=="国家": d.tags.append("国家")
	if d.nation and (r.kind!="settlement" or excerpts): d.tags.append("国家")
	if d.species: d.tags.append("族录")
	if r.kind in ["discovery","effective","retreat"] or (r.kind in ["explore","expand"] and r.values.get("success")):
		d.tags.append("变动")
	if _rules:
		var focus = _rules.nation
		var chosen_topic = excerpts and d.nation.any(func(v):return Charter.matches(focus,v.topic))
		if chosen_topic or (Charter.matches(focus,r.kind) and (r.kind!="feedback" or d.tags)):
			d.tags.append("本国偏好")
	if r.kind in _policy.required:
		d.chosen = true
		d.reason = "必记"
	elif d.tags:
		for tag in _policy.priority:
			if tag in d.tags:
				d.reason = tag
				break
	elif r.kind=="settlement" and (d.nation or notes.get("species")):
		d.reason = "提名只到整单，不以总人数代指具体事项"
	else:
		d.reason = "仅备查"
	return d


func _higher(a,b):
	var x = _policy.priority.find(a.reason)
	var y = _policy.priority.find(b.reason)
	if x!=y: return x<y
	if a.reason=="本国偏好":
		for tag in ["国家","族录","变动"]:
			if (tag in a.tags)!=(tag in b.tags): return tag in a.tags
	return _policy.weights.get(a.kind,0)>_policy.weights.get(b.kind,0)


# 每年独立选材，按制度在约定年份写入。队列只留出处和日期，必记立刻写入。
func _schedule(page):
	var n = page.context.year
	for d in page.decisions.values():
		if d.chosen:
			var period = 1 if d.kind in REQUIRED else _rules.nation.interval
			_waiting.append({"id":d.id,"sid":"","year":n,"due":Charter.due(n,period)})
		for sid in d.species:
			_waiting.append({"id":d.id,"sid":sid,"year":n,"due":Charter.due(n,_custom(sid).interval)})
	var rest = []
	for item in _waiting:
		if item.due<=n or stopped: page.written.append(item)
		else: rest.append(item)
	_waiting = rest
	page.waiting = rest.duplicate()


func append_year(packet,branches={}):
	if packet.get("schema")!=Materials.VERSION or not _accepts(packet.context,branches): return {}
	var ctx = packet.context
	var notes = Nominations.candidates_for(packet)
	var facts = packet.rows.values()
	facts.sort_custom(func(a,b):
		if a.seq!=b.seq: return a.seq<b.seq
		return a.no.naturalnocasecmp_to(b.no)<0 if a.no!=b.no else a.id<b.id)
	var page = {"context":ctx,"policy":_policy,"decisions":{},"entries":[],"pending":[],"stopped":false}
	if _rules:
		page.expired = []
		page.written = []
		page.residents = {}
		_expire(page)
		for e in packet.evidence.values():
			if e.get("kind")!="settlement": continue
			var local = e.evidence.inputs.get("local",{})
			if not local: continue
			for census in [local.before,local.after]:
				for sid in census:
					if census[sid]>0: page.residents[sid] = local.names.get(sid,sid)
			for v in local.vitals:
				page.residents[v.species] = local.names.get(v.species,v.species)
	var ranked = []
	for r in facts:
		var d = _consider(r,packet,notes.get(r.id,{}))
		page.decisions[d.id] = d
		if r.kind=="fall": stopped = true
		if d.tags and not d.chosen: ranked.append(d)
	# 稳定插入，仅保留有限名额。同档同权沿用封页序号及完整编号。
	var shortlist = []
	for d in ranked:
		var i = 0
		while i<shortlist.size() and not _higher(d,shortlist[i]): i += 1
		if i<_policy.slots:
			shortlist.insert(i,d)
			if shortlist.size()>_policy.slots: shortlist.pop_back()
	for d in shortlist: d.chosen = true
	for d in page.decisions.values():
		if d.chosen: page.entries.append(d.id)
		elif d.tags: d.reason += " · 名额已满"
	for items in _open.values():
		page.pending.append({"first":items.front().year,"last":items.back(),"count":items.size()})
	page.stopped = stopped
	if _rules:
		_schedule(page)
		page.books = _shelf.append_year(page,packet)
	_last = ctx
	return Materials.Manuscript.lock(page)
