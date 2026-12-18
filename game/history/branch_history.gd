extends RefCounted
## 比较同一开局两份已封存的记录。每侧持有自己的事件，编号只在本侧解析。
const C = preload("res://game/history/chronicle.gd")
const KINDS = preload("res://game/history/history_archive.gd").KINDS
const METRICS = {"pop":"人口","land":"辖地","food":"余粮","ore":"存矿","research":"研究"}
var calendar
var worlds = []
var cutoff = -1
var common = -1
var first = {}
var countries = {}


func build(left,right,through):
	worlds = []
	countries = {}
	first = {}
	common = -1
	cutoff = -1
	if not left or not right or through < 0 or left.journal.world != right.journal.world:
		return false
	worlds = [left,right]
	calendar = preload("res://game/history/world_calendar.gd").from_creation(left.creation)
	cutoff = mini(through,mini(left.journal.pages.size(),right.journal.pages.size())-1)
	if cutoff < 0: return false
	for cid in left.order:
		countries[cid] = {"years":[],"first":-1,"impact":-1,"peak":-1,"gap":0}
	var refs = [{},{}]
	var claims = [{},{}]
	for n in range(cutoff+1):
		var a = left.journal.reports[n]
		var b = right.journal.reports[n]
		if common == n-1 and _line(a) == _line(b): common = n
		for side in 2:
			var page = worlds[side].journal.reports[n]
			for key in page:
				for i in page[key].size():
					var event = page[key][i]
					refs[side][event.id] = [n,key,i]
					if event.kind == "founded" or (event.data.get("operation",event.kind) == "expand" and event.data.success):
						claims[side][event.data.region] = event
		for cid in left.order:
			var track = countries[cid]
			var pair = _difference(a[cid],b[cid],refs)
			var ends = [_end(left,cid,n),_end(right,cid,n)]
			var changes = []
			for key in METRICS:
				if ends[0][key] != ends[1][key]: changes.append(key)
			var unique = [[],[]]
			for side in 2:
				for region in worlds[side].history[n].nations[cid].land:
					if worlds[1-side].history[n].owners.get(region) != cid:
						unique[side].append(claims[side][worlds[side].geography.place_name(region)])
			var row = {"year":n,"pair":pair,"ends":ends,"changes":changes,"unique":unique}
			track.years.append(row)
			if pair and track.first < 0:
				track.first = n
				var seq = pair[0].seq if pair[0] else pair[1].seq
				if not first or (first.year == n and seq < first.seq):
					first = {"year":n,"seq":seq,"country":cid}
			if changes and track.impact < 0: track.impact = n
			var gap = abs(ends[0].pop-ends[1].pop)
			if gap > track.gap:
				track.gap = gap
				track.peak = n
	return true


# 同一国家、同一年，按实际发生顺序找第一处不同。别国增加事件造成的编号平移不算本国行动改变。
static func _difference(a,b,refs):
	for i in mini(a.size(),b.size()):
		var x = a[i]
		var y = b[i]
		if x.kind != y.kind or x.actor != y.actor or x.stage != y.stage or x.data != y.data:
			return [x,y]
		if refs[0].get(x.source,x.source) != refs[1].get(y.source,y.source) or not _same_evidence(x.evidence,y.evidence,refs):
			return [x,y]
	if a.size() > b.size(): return [a[b.size()],null]
	if b.size() > a.size(): return [null,b[a.size()]]
	return []


static func _same_evidence(a,b,refs):
	if not a.has("links") or not b.has("links"): return a == b
	var copies = [a.duplicate(true),b.duplicate(true)]
	for side in 2:
		for edge in copies[side].links: edge.id = refs[side].get(edge.id,edge.id)
	return copies[0] == copies[1]


static func _line(page):
	for entries in page.values():
		if entries: return entries[0].branch
	return ""


static func _end(w,cid,n):
	var c = w.history[n].nations[cid]
	var events = w.journal.reports[c.get("fell",n)][cid]
	if c.has("awaiting"):
		return {"entry":w.journal.reports[0][cid][0],"land":0,"pop":0,"food":0,"ore":0,"research":0}
	if c.has("fell"):
		return {"entry":events.back(),"land":0,"pop":0,"food":c.food,"ore":c.ore,"research":c.research}
	for e in events:
		if e.kind not in ["settlement","founded"]: continue
		var state = e.data.get("after",e.data)
		return {"entry":e,"land":e.data.land,"pop":state.pop,"food":state.food,
			"ore":state.ore,"research":state.get("research",0)}
	return {}


func lineage(side,n):
	var w = worlds[side]
	var line = _line(w.journal.reports[n])
	var label = "原世界" if line == w.journal.world else "分支 "+line.left(8)
	while line != w.journal.world:
		var branch = w.journal.branches[line]
		if branch.has("stream"):
			return label+" · "+calendar.date(branch.after+1)+"起另掷"
		line = branch.parent
	return label+" · 初始骰序"


func introduction():
	var shared = "两卷共同记录截至%s。" % calendar.date(common)
	if first:
		return shared+"最早的记录差异出现在%s，见%s。" % [calendar.date(first.year),worlds[0].races[first.country].name]
	return shared+"在可对照的年份里，未发现实录差异。"


# 每段附可回查的年份。两侧有时间先后不代表它们存在因果关系。
func narrative(cid):
	var track = countries[cid]
	var lines = []
	if track.first < 0:
		return [{"year":cutoff,"text":"截至%s，本国两卷实录相同。分支编号和引语措辞不计入差异。" % calendar.date(cutoff)}]
	var row = track.years[track.first]
	for t in worlds[0].history[cutoff].get("surface",{}):
		var a = worlds[0].history[cutoff].surface[t]
		var b = worlds[1].history[cutoff].get("surface",{}).get(t,{})
		if not a.has("trees") or not b.has("trees") or a.trees==b.trees: continue
		var left = worlds[0].history[cutoff].tiles[t]
		var right = worlds[1].history[cutoff].tiles[t]
		if cid not in [left.owner,right.owner]: continue
		lines.append({"year":cutoff,"text":"%s，%s两卷林冠分别为 %.1f%%、%.1f%%，树量 %d、%d，库存物料 %d、%d。" % [
			calendar.date(cutoff),t,a.canopy*.1,b.canopy*.1,a.trees,b.trees,left.materials,right.materials]})
		break
	lines.append({"year":row.year,"text":_opening(row.pair)})
	if track.impact < 0:
		lines.append({"year":cutoff,"text":"逐年核对，人口、辖地数、余粮、存矿和研究均相同。"})
	else:
		var result = track.years[track.impact]
		var names = result.changes.map(func(key): return METRICS[key])
		lines.append({"year":track.impact,"text":"年末五项首次出现差异，涉及"+"、".join(names)+"。"})
	if track.peak >= 0:
		lines.append({"year":track.peak,"text":"两卷人口相差 %d 人，首次达到本段最大差距。" % track.gap})
		var last = track.years[cutoff].ends
		if last[0].pop == last[1].pop:
			lines.append({"year":cutoff,"text":"到卷末，两卷人口再度相同，均为 %d 人。" % last[0].pop})
	return lines


static func _opening(pair):
	var a = pair[0]
	var b = pair[1]
	if not a or not b: return "本年两卷的记录条数不同。"
	if a.kind != b.kind: return "同一位置，本局记%s，对卷记%s。" % [KINDS[a.kind],KINDS[b.kind]]
	if a.actor != b.actor and "player" in [a.actor,b.actor]:
		return "%s由玩家接手%s。可对照两份记录查看具体选择。" % ["本局" if a.actor == "player" else "对卷",KINDS[a.kind]]
	var x = a.data
	var y = b.data
	if a.kind in ["explore","expand"]:
		var action = KINDS[a.kind]
		if x.region != y.region: return "%s目标不同，本局选%s，对卷选%s。" % [action,x.region,y.region]
		if x.roll != y.roll or x.target != y.target:
			var result = "本局成功，对卷失败" if x.success else "本局失败，对卷成功"
			if x.success == y.success: result = "两卷均成功" if x.success else "两卷均失败"
			return "同在%s%s，本局掷 %d、目标 %d，对卷掷 %d、目标 %d，%s。" % [
				x.region,action,x.roll,x.target,y.roll,y.target,result]
	if a.kind == "settlement":
		var left = a.evidence.inputs.upgrade
		var right = b.evidence.inputs.upgrade
		if left.has("roll") and right.has("roll") and left.roll != right.roll:
			return "年末补充点数的骰面不同，本局掷 %d，对卷掷 %d。" % [left.roll,right.roll]
	return "两卷的%s记录或判定依据出现差异。" % KINDS[a.kind]


static func fact(e):
	if not e: return "本卷无对应记录。"
	var text = ("【手操】" if e.actor == "player" else "")+C.describe(e)
	if e.data.has("check"):
		text += " 掷 %d，目标 %d。" % [e.data.roll,e.data.target]
	elif e.kind == "settlement":
		var extra = e.evidence.inputs.upgrade
		if extra.has("roll"): text += " 年末掷 %d，补充 %d 点。" % [extra.roll,extra.total]
		else: text += " 年末补充 %d 点。" % extra.total
	return text
