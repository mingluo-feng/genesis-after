extends RefCounted
## 正式接口只在此处读取。实验只收到所选区间内的事实副本。
const C = preload("res://game/history/chronicle.gd")
const Materials = preload("res://game/history/compilation/materials.gd")
const Trials = preload("res://labs/translator/records/trials.gd")
const KINDS = {"entity":"实体活动","founded":"建国","plan":"分工","invest":"投入","explore":"探索","expand":"扩张",
	"retreat":"撤出","settlement":"结算","growth":"新生","famine":"饥荒","overflow":"满仓",
	"discovery":"研究","effective":"施行","hold":"守土","fall":"灭国","custom":"扩展"}
var context = {}
var rows = {}
var facts = []
var original = {}
var comparison = {}
var national = {}
var triggered = {}


func matches_article(world,cid,kind,first,last):
	return context.world==world and context.country==cid and context.kind==kind and context.first==first and context.last==last


# reports 中地区可能已换成读者看到的地名。跨年关联只用同一编号的原始封页。
func receipts(world,through):
	if world.journal.world!=context.world or through>context.last or through>=world.journal.pages.size(): return {}
	var entries = {}
	for year in range(context.first,through+1):
		for e in world.journal.pages[year].get(context.country,[]):
			if not original.has(e.id): return {}
			entries[e.id] = e if e.is_read_only() else e.duplicate(true)
	return Materials.Manuscript.lock(entries)


func materials(world,n):
	if world.journal.world!=context.world or n<context.first or n>context.last: return {}
	var source = Materials.collect(world,context.country,n)
	if not source or not source.entries.keys().all(func(id):return original.has(id)): return {}
	return Materials.project(source)


func load_article(world,cid,article,scenario):
	var pages = C.Entities.pages_for(world,cid)
	national = C.Entities.national_skills(world,cid)
	triggered.clear()
	var annual = article.kind == "年报"
	var first = article.year if annual else article.first
	var last = article.year
	var voice = world.reports.get(cid,{}).get("annals",{})
	var edition = C.annual(pages,cid,last) if annual else C.volume(pages,cid,first,last,voice)
	var pen = pages[0][cid][0].evidence.inputs.get("national_pen","")
	if pen and edition.get("pen","") and pen in national: triggered[pen] = national[pen]
	context = {"scenario":scenario,"world":world.journal.world,"country":cid,"name":article.country,
		"reader":pages[0][cid][0].civilization,"national_pen":pen,
		"kind":article.kind,"first":first,"last":last,"rules":pages[0][cid][0].evidence.version}
	comparison = {"base":article.text,"official":edition.text,"topic":article.topic,
		"refs":article.refs.duplicate(),"notes":[] if annual else C.Regional.reading_notes(edition).duplicate(true)}
	rows.clear()
	original.clear()
	facts.clear()
	var passages = {}
	for i in article.get("passages",[]).size():
		for id in article.passages[i].sources:
			passages.get_or_add(id,[]).append(i+1)
	var cited = {}
	for id in article.refs: cited[id] = true
	for year in range(first,last+1):
		var seen = {}
		for e in pages[year][cid]:
			var region = e.data.get("region","")
			var text = Materials.fall_text(e) if e.kind=="fall" else C.describe(e)
			var entities = e.evidence.inputs.get("entities",[])
			if e.kind!="entity":
				for entity in entities: text += "　"+C.Entities.annual(entity,false)
			for v in e.evidence.get("narrators",{}).values():
				if not v.species: triggered[v.id] = v.title
			for entity in entities: triggered.merge(entity.styles)
			var note = "" if e.kind=="entity" else C.Regional.notes(e,seen,edition.get("species_lines",[]) if annual else [])
			var kind = KINDS.get(e.kind,e.kind)
			var no = C.ref_no(e)
			var fact = {"id":e.id,"year":year,"kind":e.kind,"region":region,"text":text,"entities":entities}
			if e.kind == "settlement": fact.population = e.data.after.pop
			if e.kind == "founded": fact.population = e.data.pop
			if e.kind == "expand": fact.success = e.data.success
			facts.append(fact)
			original[e.id] = e.duplicate(true)
			rows[e.id] = {"id":e.id,"no":no,"year":year,"kind":kind,"region":region,"text":text,
				"note":note,"cited":cited.has(e.id),"passages":passages.get(e.id,[]),
				"search":" ".join([no,kind,region,text,note,e.id])}
	return self


func find_rows(query="",kind="",usage=0):
	var result = []
	var terms = Array(query.strip_edges().split(" ",false))
	for row in rows.values():
		if kind and kind != row.kind: continue
		if usage == 1 and not row.cited or usage == 2 and row.cited: continue
		if terms.all(func(term): return row.search.containsn(term)): result.append(row)
	return result


func experiment(mode,id):
	if not rows.has(id): return {}
	var result = Trials.run(mode,facts.duplicate(true),rows[id].region)
	for ref in result.refs:
		if not rows.has(ref):
			return {"text":"实验引用了所选范围以外的事件，已停止展示。","refs":[]}
	return result


func export_case(mode,id):
	if not rows.has(id): return {}
	var trial = experiment(mode,id) if mode>=0 else {"text":"","refs":[]}
	var proof = {id:original[id]}
	for ref in trial.refs: proof[ref] = original[ref]
	if original[id].kind=="entity":
		var scope = context.merged({"kind":"观测记录"},true)
		return {"schema":"record-lab-1","context":scope,"selected":id,"observation":comparison.official,
			"national":national,"triggered":triggered,"trial":trial,"evidence":proof}.duplicate(true)
	return {"schema":"record-lab-1","context":context,"selected":id,"comparison":comparison,
		"experiment":Trials.MODES[mode] if mode>=0 else "","trial":trial,"evidence":proof}.duplicate(true)
