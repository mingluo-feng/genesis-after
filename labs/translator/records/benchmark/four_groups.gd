extends RefCounted
## 同一封页上的两次独立实验。先比较选事，再固定底稿比较表达。
const Editions = preload("res://text_core/editions.gd")
const Writing = Editions.Writing
const Manuscript = Writing.Manuscript
const GROUPS = {"A":"基础","B":"仅种族","C":"仅国家","D":"共同"}
const PRIORITY = {"fall":100,"famine":90,"founded":80,"retreat":8,"claim":7,"discovery":6,
	"effective":5,"repulse":4,"explore":3,"settlement":2,"invest":1,"plan":0}


const Nominations = preload("res://game/history/compilation/nominations.gd")


static func _pick(rows,species,nation):
	var best = null
	var high = -1
	for r in rows:
		# 每个候选在每层至多得一票。存亡与饥荒优先，其他同票按中性题材顺序与封页序号。
		var votes = int(species and not r.species.is_empty())+int(nation and not r.nation.is_empty())
		var score = PRIORITY.get(r.kind,2)+10*votes
		if score>high or (score==high and r.seq<best.seq):
			high = score
			best = r
	return best.get("id",best.ref)


static func _decision(rows,picks):
	var winner = rows[picks.D]
	if winner.kind in ["fall","famine","founded"]: return "优先记载解体、饥荒或建国。"
	if winner.species and winner.nation: return "双方提名了同一条记录，合计两票。"
	if rows[picks.B].species and rows[picks.C].nation and picks.B!=picks.C:
		return "双方各有一票，按基础顺序选了%s组的记录。"%("种族" if picks.D==picks.B else "国家")
	if winner.species: return "只收到种族提名。"
	if winner.nation: return "只收到国家提名。"
	return "没有提名，沿用基础顺序。"


static func select_years(entries):
	var years = {}
	var rows = {}
	for e in entries.values():
		var r = Nominations.candidate(e)
		if not r: continue
		rows[r.ref] = r
		years.get_or_add(r.year,[]).append(r)
	var order = years.keys()
	order.sort()
	var results = []
	for n in order:
		var picks = {}
		for key in GROUPS:
			picks[key] = _pick(years[n],key in ["B","D"],key in ["C","D"])
		results.append({"year":n,"picks":picks,"decision":_decision(rows,picks),
			"refs":years[n].map(func(r):return r.ref)})
		if rows[picks.A].kind=="fall": break
	return {"years":results,"candidates":rows}


# 在相同的优先顺序下，只改变提名可指向的粒度。国家提名仍属于整条事件。
static func select_materials(packet):
	if not packet: return {}
	var candidates = Nominations.candidates_for(packet)
	if not candidates: return {}
	var picks = {}
	for key in GROUPS:
		picks[key] = _pick(candidates.values(),key in ["B","D"],key in ["C","D"])
	return {"picks":picks,"candidates":candidates,"decision":_decision(candidates,picks)}


static func run(article,study):
	if article.get("observation",false): return {}
	var context = study.context
	var selection = select_years(study.original)
	var neutral = Manuscript.start(article,study.original)
	var writing = Writing.new(neutral,context.reader)
	var mixed = writing.draft()
	var pair = Editions.for_reader(context.reader,context.national_pen)
	# 固定本篇，不读往年译笔记忆、临时改稿、旁注或处境对白。
	var base = article.duplicate()
	base.erase("manuscript")
	var country = Editions.render(pair,base.duplicate(true),[])
	var joint = country
	if mixed.species!=neutral.species:
		joint = Editions.compose(pair,writing,[]) if pair else {"text":mixed.species.text,"pen":""}
	var texts = {"A":article.text,"B":mixed.species.text,"C":country.text,"D":joint.text}
	var checks = Manuscript.check_lines(mixed,joint.get("direct",joint.text),joint.text)
	var refs = Manuscript.references(mixed)
	for id in selection.candidates:
		if id not in refs: refs.append(id)
	return {"version":"four-groups-1","selection":selection,"texts":texts,"skill":context.national_pen,
		"pens":{"C":country.pen,"D":joint.pen},"keep":mixed.species.keep,"checks":checks,
		"plan":mixed.species.plan,"population":writing.population,"names":writing.names,
		"sources":mixed.sources,"refs":refs,"same_as_official":texts.D==study.comparison.official}
