extends SceneTree
const C = preload("res://game/history/chronicle.gd")
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Article = preload("res://text_core/game_article.gd")
const Layers = preload("res://labs/translator/records/layers.gd")
const Study = preload("res://labs/translator/records/study.gd")
const Core = preload("res://text_core/engine.gd")
var errors = 0
var stats = {}


func check(ok,reason):
	if not ok:
		errors += 1
		push_error(reason)


func locked(data):
	if data is Dictionary: return data.is_read_only() and data.values().all(locked)
	if data is Array: return data.is_read_only() and data.all(locked)
	return true


func check_pen(layers,sample):
	var card = Layers.Manuscript.for_pen(sample.packet)
	var pen = Core.new("""// @name 传稿验证
function translate(article, params, memory, api) {
  const p = article.facts.传稿
  return p.facts.summary.终人+"|"+p.base.text+"|"+p.species.text+"|"+p.species.keep[0].text+"|"+p.sources.species[0]
}""")
	var probe = pen.translate(card)
	var expected = "%d|%s|%s|%s|%s"%[layers.neutral.facts.summary["终人"],sample.base,sample.species,sample.choice.line,sample.choice.ref]
	check(not probe.error and probe.text==expected,"题材译笔应读到四类信息 "+probe.error)
	check(pen.translate(card,[],true).error!="","通用盲测不得读取传稿")
	var bad = Core.new("function translate(a,p,m,api){ a.facts.传稿.facts.summary.终人=0; return a.text }")
	var before = JSON.stringify(sample.packet)
	check(bad.translate(card).error!="" and JSON.stringify(sample.packet)==before,"译笔不可写入嵌套事实")
	var other = layers.run(1)
	check(is_same(other.packet.facts,sample.packet.facts) and is_same(other.packet.base,sample.packet.base),"换文风复用同一事实与底稿")
	check(other.packet.sources.species!=sample.packet.sources.species and other.packet.species!=sample.packet.species,"原句与出处同步切换")
	var fallback = sample.duplicate(true)
	fallback.final = sample.choice.line+sample.choice.line
	layers._preserve(fallback,"重复测试")
	check(fallback.final==sample.species,"重复保留时不再拼接")
	var partial = sample.duplicate(true)
	partial.final = sample.species.replace(sample.choices.back().line,"")
	layers._preserve(partial,"漏句测试")
	check(partial.final==sample.species,"只补漏掉的一句，不重复已保留的句子")


func mixed_annual(w):
	# 构造一场两族同行、同年另有无关事件的探路。人数相同的一人也不能按两种特性计两次。
	var a = Article.annual(w,"niciyuan",1)
	var events = Study.new().load_article(w,"niciyuan",a,"云海").original
	var e = events[a.anchor]
	var v = e.evidence.narrators.values().filter(func(x):return x.species=="newt").front()
	var extra = v.merged({"species":"merfolk","name":"鲛人","id":"tide_marks","title":"潮痕路记","count":2},true)
	e.evidence.narrators["synthetic"] = extra
	e.evidence.narrators["second_trait"] = extra.merged({"id":"grudge_book","title":"仇恨之书"},true)
	var unrelated = e.duplicate(true)
	unrelated.id = "unrelated"
	unrelated.evidence.narrators = {"other":extra.merged({"species":"elf","name":"精灵"},true)}
	events[unrelated.id] = unrelated
	a.facts["损失"] = 3
	a.facts["折损"] = 3
	a.text = a.text.replace("折损1人","折损3人")
	var result = Layers.new(a,events,"niciyuan").run()
	check(result.choices.map(func(x):return x.species)==["merfolk","newt"],"战报仅取参与者，每族一笔，人数多者在前")
	check(result.refs==[e.id] and result.checks.size()==2 and result.checks.all(func(c):return c.final==1 and c.refs==[e.id]),"共用出处仍逐句保留")
	check("折损3人" not in result.species and "折了3个" not in result.final,"同一笔折损只替换一次")
	a.facts["损失"] = 4
	a.text = a.text.replace("折损3人","折损4人")
	var partial = Layers.new(a,events,"niciyuan").run()
	check("折损4人" in partial.species and "折了4个" in partial.final,"部分参与者不能覆盖损失合计")


func audit(w,cid,a,prior=[]):
	var study = Study.new().load_article(w,cid,a,"云海")
	var before = JSON.stringify(a)
	var model = Layers.new(a,study.original,w.races[cid].id,prior)
	var r = model.run()
	var key = cid+" "+a.kind+" "+str(a.year)
	check(r.final==study.comparison.official,"正式正文与研究台默认混写不一致 "+key)
	check(r==model.run() and JSON.stringify(a)==before,"重复试写或底稿发生变化 "+key)
	check(r.refs.all(func(id): return study.rows.has(id)),"越界引用 "+key)
	check(locked(r.packet) and not a.facts.is_read_only(),"传稿必须深层只读，原件不被锁定 "+key)
	check(r.packet.sources.base==a.refs and r.packet.base.text==a.text and r.packet.species.text==r.species,"基础稿与出处 "+key)
	check(r.packet.facts.summary["终人"]==a.facts["终人"] and not r.packet.facts.summary.has("种族句"),"事实与改写分离 "+key)
	check(Layers.Manuscript.references(r.packet).all(func(id):return study.rows.has(id) or id in r.packet.sources.outside),"未标记的范围外引用 "+key)
	var counts = stats.get_or_add(a.kind,{"total":0,"hit":0,"direct":0,"protected":0,"mixed":0,"lines":0,"styled":0})
	counts.total += 1
	var plan = r.packet.species.plan
	check(r.style_checks.size()==plan.size(),"逐项核对全文文风 "+key)
	if model.annual: check(plan.is_empty(),"战报不得套用人口权重")
	var voices = {}
	for slot in plan:
		check(slot.text in r.species and slot.original in r.base,"正文没有落实分配 "+key)
		if not slot.trait:
			check(slot.original==slot.text,"无文风份额保持原文")
			continue
		voices[slot.species] = true
		check(study.original[slot.refs[0]].evidence.narrators.values().any(func(v):return v.species==slot.species and v.id==slot.trait),"文风出处 "+key)
		counts.styled += 1
	if plan:
		for sid in model.population:
			var ideal = float(model.population[sid])*plan.size()/model.total
			check(abs(plan.filter(func(x): return x.species==sid).size()-ideal)<1.0,"分配误差过大 "+key)
	if voices.size()>1 or r.choices.size()>1: counts.mixed += 1
	if not r.choice:
		check(not r.packet.species.keep and not r.packet.sources.species and not r.checks,"无特性不应伪造保留句 "+key)
		if not voices: check(r.species==r.base and r.final==model.baseline,"无特性回退 "+key)
		return model
	counts.hit += 1
	check(r.checks.size()==r.choices.size(),"逐句核对 "+key)
	for i in r.choices.size():
		var c = r.choices[i]
		counts.lines += 1
		if c.line in r.direct: counts.direct += 1
		if c.line in r.final: counts.protected += 1
		check(c.line in r.species and r.final.count(c.line)==1,"丢失或重复种族句 "+key)
		check(r.checks[i].final==1 and r.checks[i].refs==[c.ref],"逐句查证 "+key)
		check(study.original[c.ref].evidence.narrators.values().any(func(v): return v.species==c.species and v.id==c.trait),"文风没有依据 "+key)
	return model


func _init():
	var w = Sim.new()
	w.start("云海")
	for i in 3: w.step()
	mixed_annual(w)
	var cid = "leviathan"
	var v = Article.volume(w,cid,0,3)
	var study = Study.new().load_article(w,cid,v,"云海")
	var layers = Layers.new(v,study.original,cid)
	var sample = layers.run()
	check(sample.choice.trait=="tide_marks" and layers.candidates.size()==2,"鲛人与人类两种文风")
	check(sample.choices.size()==2 and sample.packet.species.keep.size()==2,"国史须混用两族原句")
	check(layers.plan.size()==4 and layers.plan.filter(func(x):return x.species=="merfolk").size()==3,"三年短卷应按人口分为三比一")
	check(layers.plan.all(func(s):return s.mark in sample.direct),"全文口吻应传至联邦译笔")
	check_pen(layers,sample)
	check(layers.run(1).choice.trait=="hearth_names" and layers.run()==sample,"对照不污染自动选择")
	check(layers.total==w.history[1].nations[cid].pop+w.history[2].nations[cid].pop+w.history[3].nations[cid].pop,"人口分母")
	var copied = study.original.duplicate(true)
	for e in copied.values():
		if e.kind=="settlement": e.evidence.inputs.local.after={"human":90,"merfolk":10}
	check(Layers.new(v,copied,cid).run().choice.trait=="hearth_names","改变副本人口应改变国史选择")
	var changed = Layers.new(v,copied,cid)
	check(changed.plan.all(func(s):return s.species=="human") and changed.run().species!=sample.species,"人口反转应重写全卷")
	for e in copied.values():
		if e.kind=="settlement": e.evidence.inputs.local.after={"human":50,"unknown":50}
	var half = Layers.new(v,copied,cid)
	check(half.plan.filter(func(s):return not s.trait and s.text==s.original).size()==2,"未触发文风的族群保留中性份额")
	for i in 57: w.step()
	var stamp = Records.fingerprint(w)
	var pages = JSON.stringify(w.journal.pages).sha256_text()
	check(audit(w,cid,Article.volume(w,cid,0,3)).run()==sample,"回看不得读取未来")
	for country in w.order:
		var prior = []
		var last = w.nations[country].get("fell",60)
		for n in last+1:
			var row = Article.annual(w,country,n)
			var model = audit(w,country,row,prior)
			if country=="leviathan" and n==1:
				check(model.run().choice.trait=="tide_marks" and model.run().direct==model.run().final,"直接保留鲛人句")
			if country=="niciyuan" and n==1:
				check(model.run().direct!=model.run().final and "名册" in model.run().final and "折了1个" not in model.run().final and "297" in model.run().final,"字段译笔留句且不重复折损")
			if country=="tuomatou" and n==1:
				check(not model.candidates,"不能用同年人类新生冒充探路者")
			prior.append(row)
		audit(w,country,Article.volume(w,country,0,last))
		for era in C.chapters(w.journal.pages,country,last):
			audit(w,country,Article.volume(w,country,era.start,era.stop))
	check(Records.fingerprint(w)==stamp and JSON.stringify(w.journal.pages).sha256_text()==pages,"试验改变世界")
	print("LAYER STATS ",stats)
	var legacy = Sim.new()
	legacy.start_history_demo()
	for i in 3: legacy.step()
	check(not audit(legacy,cid,Article.volume(legacy,cid,0,3)).candidates,"旧史料不推断族别")
	print("LAYER errors ",errors)
	quit(errors)
