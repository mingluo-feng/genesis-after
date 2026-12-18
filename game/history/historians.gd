extends RefCounted
## 编者只拿到一国一年的记录，依序取证。评语不进入世界、事件表或存档。
const C = preload("res://game/history/chronicle.gd")
const TITLES = {
	"founded":"定都", "gain":"拓地成功", "blocked":"拓地受阻", "loss":"探索折损",
	"costly":"折损后拓地", "hunger":"缺粮减员", "last":"人口归零", "growth":"人口增长", "discovery":"农法改良"
}


static func subjects(entries):
	var result = []
	var losses = {}
	for event in entries:
		var d = event.data
		var tag = event.kind
		var prior = null
		var fields = {}
		match event.kind:
			"founded":
				fields = {"terrain":d.terrain, "pop":int(d.pop), "food":C.num(d.food)}
			"explore":
				losses.erase(d.region)
				if d.before.pop <= d.after.pop: continue
				tag = "loss"
				losses[d.region] = event
				fields = {"terrain":d.terrain, "lost":int(d.before.pop-d.after.pop)}
			"expand":
				tag = "gain" if d.success else "blocked"
				fields = {"terrain":d.terrain, "cost":C.num(C.Ledger.expansion_food(d)),
					"sent":int(C.Ledger.dispatched(d)), "food":C.num(d.after.food)}
				if d.success and losses.has(d.region):
					prior = losses[d.region]
					tag = "costly"
					fields.lost = int(prior.data.before.pop-prior.data.after.pop)
					losses.erase(d.region)
			"famine":
				tag = "last" if d.after == 0 else "hunger"
				fields = {"short":C.num(d.short), "lost":int(d.lost), "pop":int(d.after)}
			"growth":
				fields = {"born":int(d.born), "pop":int(d.after)}
			"discovery":
				fields = {"level":int(d.after)}
			_:
				continue
		result.append({"event":event, "prior":prior, "tag":tag, "title":TITLES[tag], "fields":fields})
	return result


static func facts(subject):
	var e = subject.event
	var prefix = ""
	if subject.prior:
		var scout = subject.prior
		prefix = "〔%s〕探索%s%s，损失 %d 人。\n" % [C.ref_no(scout),scout.data.region,scout.data.terrain,subject.fields.lost]
	var line = C.describe(e)
	if e.kind == "expand" and e.data.success:
		line = "将%s%s纳入疆域，用粮 %s，外派 %d 人，余粮 %s。" % [
			e.data.region,e.data.terrain,subject.fields.cost,subject.fields.sent,subject.fields.food]
	return prefix+"〔"+C.ref_no(e)+"〕"+line


static func read_as(subject,voice):
	var historian = voice.get("historian",{})
	var entry = historian.get("readings",{}).get(subject.tag)
	if not entry:
		return {"value":"未设立场", "verdict":"存录", "text":"仅录上列史实，暂无史评。"}
	return {"value":historian.value, "verdict":entry.verdict, "text":entry.text.format(subject.fields)}


static func margin_note(entries,anchor,voice):
	if not voice.has("historian"): return ""
	for item in subjects(entries):
		if item.event.id == anchor.id:
			var note = read_as(item,voice)
			if note.value == "未设立场": return ""
			var ref = "〔"+C.ref_no(item.prior)+"〕" if item.prior else ""
			return "史评 · "+note.verdict+"　"+note.text+ref
	return ""
