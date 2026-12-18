extends RefCounted
## 每国一条按年演变的史观记录。与选卷、选题无关，不修改国家模板、年鉴或世界。
const Source = preload("aftermath.gd")
const WINDOW = 8
const MARGIN = 10
const YEARS = 2
# 同年同类经历只算一次。分数是试读时的比较值，不写回 0 至 100 的原权重。
const EVENTS = {
	"loss":["burden",20,"探路折损"],
	"settle":["bond",15,"拓地迁居"],
	"withdraw":["yield",20,"撤出且年末储粮少于在册人数"],
	"empty":["yield",10,"年末存粮为零"],
	"failed":["choice",5,"拓地未果"],
	"held":["ranks",15,"守住一地"],
	"discovery":["credit",10,"农业改良达标"],
	"applied":["craft",20,"新法施行"]}


static func _note(rows,kind,ref,extra=""):
	if rows.has(kind): return
	var rule = EVENTS[kind]
	var refs = [ref]
	if extra: refs.append(extra)
	rows[kind] = {"kind":kind,"axis":rule[0],"points":rule[1],"label":rule[2],"refs":refs}


static func _experience(page,entries):
	var rows = {}
	var left = ""
	var ledger = {}
	var events = []
	for d in page.decisions.values():
		if d.kind not in ["settlement","retreat","explore","expand","hold","discovery","effective"]: continue
		var e = Source._receipt(d,page.context,entries)
		if not e: return null
		events.append(e)
	events.sort_custom(func(a,b):return a.seq<b.seq)
	for e in events:
		match e.kind:
			"settlement": ledger = e
			"retreat":
				if not left: left = e.id
			"explore":
				if Source.Book.Materials.C.Ledger.dispatched(e.data)>0: _note(rows,"loss",e.id)
			"expand":
				if not e.data.success: _note(rows,"failed",e.id)
				elif e.data.get("check",{}).get("settlers",0)>0: _note(rows,"settle",e.id)
			"hold": _note(rows,"held",e.id)
			"discovery": _note(rows,"discovery",e.id)
			"effective": _note(rows,"applied",e.id)
	if ledger:
		var end = ledger.data.after
		if end.pop>0 and end.food==0: _note(rows,"empty",ledger.id)
		if left and end.food<end.pop: _note(rows,"withdraw",left,ledger.id)
	return rows.values()


static func _leader(scores):
	var keys = scores.keys()
	keys.sort()
	var leader = keys.front()
	for key in keys:
		if scores[key]>scores[leader]: leader = key
	return leader


# 前后两年都要由同一价值轴领先，达到门槛才换。落回门槛内即取消等待。
static func _advance(year,base,samples,prior):
	var scores = base.duplicate()
	var causes = {}
	for i in range(maxi(0,samples.size()-WINDOW),samples.size()):
		for note in samples[i].events:
			if not scores.has(note.axis): continue
			scores[note.axis] += note.points
			causes[note.kind] = causes.get(note.kind,0)+1
	var current = prior.get("axis",_leader(base))
	var best = _leader(scores)
	var pending = ""
	var streak = 0
	if scores[best]-scores[current]>=MARGIN:
		pending = best
		streak = 1
		if prior.get("pending")==best: streak += prior.streak
	var axis = best if streak>=YEARS else current
	return {"year":year,"axis":axis,"previous":current,"scores":scores,"counts":causes,
		"pending":pending if current==axis else "","streak":streak if current==axis else 0}


static func build(profile,pages,entries,branches={},learning=true):
	if not pages or not profile.get("weights"): return {}
	var start = pages.front().context
	var base = profile.weights.duplicate()
	var samples = []
	var years = []
	var prior = {}
	var prev = {}
	var editions = {}
	for page in pages:
		var ctx = page.context
		if prior and (prior.stopped or not Source.Book.continues(prior.context,ctx,branches)): return {}
		var events = _experience(page,entries)
		if events==null: return {}
		samples.append({"year":ctx.year,"events":events})
		for book in page.books.editions:
			if book.context!=ctx: return {}
			editions[book.id] = ctx.year
		prev = _advance(ctx.year,base,samples if learning else [],prev)
		years.append(prev)
		prior = page
	return Source.Manuscript.lock({"schema":"outlook-1","country":start.country,"world":start.world,
		"first":start.year,"as_of":prior.context.year,"branch":prior.context.branch,"editions":editions,
		"base":base,"learning":learning,"window":WINDOW,"margin":MARGIN,"threshold":YEARS,
		"years":years,"samples":samples})
