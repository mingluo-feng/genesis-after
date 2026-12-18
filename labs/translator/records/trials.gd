extends RefCounted
## 研究入口。只用本篇投影出的事实，不接收世界、译笔或存档对象。
const MODES = ["同地沿革","人口变化","实体路径与影响"]
const Entities = preload("res://text_core/records/entity_story.gd")


static func run(mode,facts,region):
	match mode:
		0: return _place(facts,region)
		1: return _population(facts)
		2: return _entities(facts)
	return {"text":"尚未选择实验。","refs":[]}


static func _entities(facts):
	var lines = []
	var refs = []
	for f in facts:
		if not f.get("entities"): continue
		refs.append(f.id)
		for d in f.entities:
			lines.append("%s　%s　%s"%[Entities.date(f.year),d.name,"本国活动" if d.own else "境内影响"])
			for route in d.routes: lines.append(Entities.path_text(d.entity,route))
			lines.append(Entities.details(d))
	return {"text":"\n".join(lines) if lines else "本篇未记载实体活动或影响。","refs":refs}


static func _place(facts,region):
	if not region:
		return {"text":"请在左侧选一条有地名的建国、探索、扩张或撤出记录。","refs":[]}
	var events = facts.filter(func(f): return f.region == region and f.kind in ["founded","explore","expand","retreat"])
	if not events: return {"text":"本段没有该地的建置记录。","refs":[]}
	var lines = []
	var attempts = 0
	var gains = 0
	var retreats = 0
	var first_gain = null
	var failed_before = 0
	for f in events:
		if f.kind == "expand":
			attempts += 1
			if f.success:
				gains += 1
				if not first_gain: first_gain = f
			elif not first_gain: failed_before += 1
		if f.kind == "retreat": retreats += 1
		lines.append(("第 %d 年"%f.year if f.year else "建国之初")+"　"+f.text)
	var lead = "%s　·　共 %d 条记录，扩张 %d 次，成功 %d 次，撤出 %d 次。" % [region,events.size(),attempts,gains,retreats]
	var draft = ""
	if first_gain:
		draft = "第 %d 年，%s纳入辖境。"%[first_gain.year,region]
		if failed_before: draft = "向%s扩张 %d 次未果，直到第 %d 年才取得此地。"%[region,failed_before,first_gain.year]
		if retreats and events.back().kind=="retreat":
			draft += "第 %d 年，又从此地撤出。"%events.back().year
	elif attempts:
		draft = "这一时期，向%s扩张 %d 次，均未成功。"%[region,attempts]
	if draft: lead += "\n\n"+draft
	return {"text":lead+"\n\n"+"\n".join(lines),"refs":events.map(func(f): return f.id)}


static func _population(facts):
	var points = facts.filter(func(f): return f.has("population"))
	if not points: return {"text":"范围内没有建国或年末人口记录。","refs":[]}
	var peak = points.front()
	var previous = peak
	var lines = []
	for p in points:
		if p.population > peak.population: peak = p
		var date = "第 %d 年末"%p.year if p.year else "建国之初"
		var delta = ""
		if p.year == previous.year+1: delta = "　%+d"%(p.population-previous.population)
		lines.append("%s　%d 人%s"%[date,p.population,delta])
		previous = p
	var heading = "所选范围内，人口最高为 %d 人，首次见于%s。" % [peak.population,"第 %d 年末"%peak.year if peak.year else "建国之初"]
	return {"text":heading+"\n\n"+"\n".join(lines),"refs":points.map(func(p): return p.id)}
