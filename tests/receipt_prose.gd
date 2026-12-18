extends SceneTree
const C = preload("res://game/history/chronicle.gd")
const R = C.Receipts
const S = preload("res://tests/decision_samples.gd")
const T = preload("res://tests/action_templates.gd")
const P = preload("res://tests/world_production.gd")
const Trial = preload("res://game/world/supply_trial.gd")
const CID = "tuomatou"


func check(w,n,expected):
	var pages = w.journal.reports
	var stamp = S.Records.fingerprint(w)
	var frozen = JSON.stringify([w.journal.pages,pages,w.decision_reports,w.dice])
	var a = C.Article.annual(w,CID,n)
	var v = C.Article.volume(w,CID,0,n)
	print(a.text," | ",v.text)
	for row in [a,v]:
		for word in expected: assert(word in row.text,word+" "+row.text)
		for ref in row.refs: assert(int(ref.get_slice("/",1))<=n)
		var voices = {}
		for reader in ["tuomatou","leviathan","chong","niciyuan","mingmingming"]:
			var pair = C.Editions.for_reader(reader)
			var result = C.Editions.render(pair,row)
			assert(result.pen==pair.specific.pen.title and not result.error,result.text)
			for word in expected: assert(word in result.text,reader+word+result.text)
			if row==v: assert(C.Editions.paragraphs(result,v.passages.size()).size()==v.passages.size())
			voices[result.text] = true
		assert(voices.size()==5)
		assert(row.refs and row.text.count("掷出")==0)
	for i in 2:
		C.report(w,CID,n)
		C.volume(pages,CID,0,n,C.national_voice(w,CID,n))
	assert(frozen==JSON.stringify([w.journal.pages,pages,w.decision_reports,w.dice]))
	assert(stamp==S.Records.fingerprint(w))


func _limits(w):
	var p = w.journal.reports
	var fresh = R.collect(p[2][CID])
	assert(fresh.reason and fresh.text.count("原估")==1)
	for fault in ["actor","event","site","need","origin","missing","request","advice","specified","rejected","old"]:
		var entries = p[2][CID].duplicate(true)
		var e = entries.filter(R.is_action).front()
		var r = entries.filter(func(x): return x.kind=="settlement").front()
		var s = r.evidence.decision.supply
		match fault:
			"actor": e.actor = "player"
			"event": s.event = r.id
			"site": e.data.region = "另一地"
			"need": s.selected.success.food.need += 1
			"origin": e.branch = "elsewhere"
			"missing": s.erase("projection")
			"request": s.request[1] = "不符"
			"advice": r.evidence.inputs.advice = s
			"specified": s.control.specified = "expand"
			"rejected": s.rejected = "被拒"
			"old":
				e.evidence.decision.clear()
				r.evidence.decision.clear()
		var row = R.collect(entries)
		assert(not row.reason and "拓地未果" in row.text and "缺128" in row.text,fault)
	var fork = S.Records.intervene(w,w.journal.pages[2][CID].filter(R.is_action).front())
	assert(fork and fork.hand)
	fork.hand.finish(fork)
	assert("原估" not in C.report(fork,CID,2) and R.collect(p[2][CID])==fresh)


func _worlds():
	for mode in ["suggest","apply"]:
		var data = S.Model.defaults()
		data.decision = S.Model.Supply.defaults()
		data.decision.mode = mode
		data.templates.clear()
		var w = S.harbor(data)
		w.nations.tuomatou.shares = [0,0,100]
		w.step()
		var text = C.Article.annual(w,CID,1).text
		print(mode," ",text)
		if mode=="suggest": assert("预计" not in text and "原估" not in text)
		else: assert("按原分配预计缺粮297" in text and text.count("产业分配")==1)
	for chance in [0,100]:
		var data = S.Model.defaults()
		data.templates.explore.name = "巡岸"
		data.templates.explore.mode = "chance"
		data.templates.explore.chance = chance
		var w = S.Case.make(data)
		var c = w.nations.tuomatou
		assert(w.take(CID))
		var target = w.near[c.land.front()].filter(func(t): return not w.hand.problem(w,"explore",t)).front()
		assert(w.hand.act(w,["explore",target]))
		w.hand.finish(w)
		check(w,1,["巡岸","探明" if chance else "未成"])


func _initialize():
	_worlds()
	var data = T.example()
	var w = S.Case.make(data)
	assert(w.take(CID))
	assert(w.hand.act(w,["act_gold",w.nations.tuomatou.land.front()]))
	w.hand.finish(w)
	check(w,1,["「炼金」","粮食6","矿产1","金币3"])
	data = S.Case.rules()
	w = S.Case.make(data)
	assert(w.take(CID) and w.hand.act(w,["invest","custom_spirit"]))
	w.hand.finish(w)
	check(w,1,["灵性由1增至2","魔力"])
	w = P.make(P.PACK,P.PREFS)
	assert(w.take(CID) and w.hand.act(w,["shares",[50,20,20,10]]))
	w.hand.finish(w)
	check(w,1,["造船","20%","船只","产业产出3","贝币"])
	var parts = S.workshop()
	parts[0].decision = parts[1]
	w = S.Case.make(parts[0])
	w.step()
	check(w,1,["签约","盐晶","工坊用料100","缺潮露60","加工产出200","实耗60","结存141"])
	assert("新归辖下" not in C.report(w,CID,1))
	var sample = "本年晴岳的灵蕴由40升至60，霁晶产量由12份增至18份。"
	var readings = C.Article.Core.meaning(sample)[0].readings
	assert(readings.size()==2 and readings[0].before==40 and readings[0].after==60)
	assert(readings[1].before==12 and readings[1].after==18 and readings[1].unit=="份")
	for pair in C.Editions.catalog().values():
		var result = pair.specific.translate({"kind":"年报","text":sample,"facts":{"回执":true,"当年":1}})
		assert(sample in result.text,result.text)
	w = Trial.create()
	check(w,1,["探明","星谷","榆关"])
	var first = C.Article.annual(w,CID,1)
	w.step()
	check(w,2,["星谷","缺粮126","降至4","拓地未果","消耗粮食2","需粮309","实食181","缺128"])
	_limits(w)
	assert(first==C.Article.annual(w,CID,1))
	var replay = S.Records.restore(S.Records.store(w))
	assert(replay and C.report(replay,CID,2)==C.report(w,CID,2))
	print("RECEIPT PROSE PASS")
	quit()
