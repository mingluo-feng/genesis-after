extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const C = preload("res://game/history/chronicle.gd")
const Records = preload("res://game/history/records.gd")


func _audit(w,n):
	var frame = w.history[n]
	for cid in w.order:
		var entries = w.journal.pages[n][cid]
		if not entries: continue
		var sent = 0
		for e in entries:
			var d = e.data
			var x = e.evidence.inputs
			if e.kind == "expand" and d.success:
				var count = 0
				for people in x.get("residents",{}).values(): count += people
				assert(count == d.check.settlers)
				sent += count
			if e.kind != "settlement": continue
			var local = x.local
			assert(local.after == frame.nations[cid].people)
			assert(local.before == w.history[n-1].nations[cid].people)
			assert(local.sent == local.received+x.loss)
			var totals = {"birth":0,"death":0}
			var gap = 0
			for t in local.sites:
				var site = local.sites[t]
				assert(site.before == w.history[n-1].tiles[t].people and site.after == frame.tiles[t].people)
				gap += site.short
			for v in local.vitals:
				assert(v.place in local.sites and v.species in local.names)
				totals[v.kind] += v.count
			assert(gap == d.short and totals.birth == x.flows.births and totals.death == x.flows.deaths)
		var lead = C.annual(w.journal.pages,cid,n,true)
		if lead.has("facts"): assert(lead.facts["派出"] == sent)


func _init():
	var live = Sim.new()
	live.start("云海")
	for year in range(1,25):
		live.step()
		_audit(live,year)
	# 逐字核对的迁居样例来自未开放近海、未启用营养损伤的云海局。
	var setup = live.world_setup.duplicate(true)
	var old_map = Sim.RegionWorld.new()
	var rules = live.cfg.world_maps.regional
	old_map.build_legacy("云海",int(rules.sea),int(rules.hills),int(rules.default_count),rules)
	setup.regions = old_map.frozen
	setup.erase("deep_rules")
	setup.erase("tile_laws")
	setup.erase("nutrition")
	var w = Sim.new(false)
	assert(w.set_world(setup) and w.configure(live.races,live.order))
	# 当时行动力已统一为 2，四项属性仍是补点前的数值。
	w.use_history_demo_stats()
	for id in w.order:
		w.races[id].stats.ap = 2.0
	w.start_recorded(live.master)
	w.step()
	var first = C.report(w,"tuomatou",1)
	assert("炉边家谱" in first and "仇恨之书" not in first and "炉边家谱" not in C.report(w,"tuomatou",1,true))
	var sea = C.report(w,"leviathan",1)
	assert("潮痕路记" in sea and "联邦海图旁注" in sea)
	var voice = w.reports.leviathan.annals
	var opening = C.volume(w.journal.pages,"leviathan",0,1,voice).species_notes
	assert(opening.size() == 1 and opening[0].title == "鲛人 · 潮痕路记")
	assert(opening[0].refs.size() == 1 and "归入版图" not in opening[0].text)
	for n in range(1,25):
		if n > 1: w.step()
		_audit(w,n)
	var stamp = Records.fingerprint(w)
	var pages = JSON.stringify(w.journal.pages)
	var history = C.volume(w.journal.pages,"leviathan",0,3,voice).species_notes
	assert(history.size() == 2 and history[0].title == opening[0].title)
	assert(history[0].text.begins_with(opening[0].text) and "立约三年，落津归入版图，迁入 50 人，其中鲛人 40 人" in history[0].text)
	var scout = w.journal.pages[1].leviathan.filter(func(e): return e.kind=="explore" and e.data.region=="落津" and not e.data.success)
	var claim = w.journal.pages[3].leviathan.filter(func(e): return e.kind=="expand" and e.data.region=="落津" and e.data.success)
	assert(scout.size()==1 and claim.size()==1)
	assert(history[0].refs == [scout[0].id,claim[0].id])
	assert(history[1].title == "人类 · 炉边家谱" and "雨溪的人类共有 31 人" in history[1].text)
	assert(C.volume(w.journal.pages,"leviathan",0,3,voice,true).species_notes.is_empty())
	assert(C.volume(w.journal.pages,"leviathan",0,1,voice).species_notes == opening)
	assert(C.volume(w.journal.pages,"leviathan",2,3,voice).species_notes == [history[1]])
	var report = C.report(w,"tuomatou",24)
	# 新局统一两次行动后，派人和空地扩张在不同年份出现。
	var moved = C.report(w,"tuomatou",2)
	assert("派去57人" in moved and "境内迁居 57 人" in moved)
	assert("尚未派人迁居" in report and "无人迁居" in report)
	assert(first == C.report(w,"tuomatou",1))
	assert(stamp == Records.fingerprint(w) and pages == JSON.stringify(w.journal.pages))
	var restored = Records.restore(Records.store(w))
	assert(restored and restored.journal.pages == w.journal.pages)
	assert(C.volume(restored.journal.pages,"leviathan",0,3,voice).species_notes == history)
	assert(C.report(restored,"tuomatou",24) == report)
	var fork = Records.branch(w,1)
	assert(first == C.report(fork,"tuomatou",1))
	# 只改下一年的装配，不得追改已封页的当事族或词条。
	var skills = fork.local_state.species.human.growth_skills
	for item in skills:
		if item.id == "hearth_names": item.name = "改名"
	assert(first == C.report(fork,"tuomatou",1))
	assert(C.volume(fork.journal.pages,"tuomatou",0,1).species_notes[0].title == "人类 · 炉边家谱")
	fork = Records.branch(w,1)
	for i in 2: fork.step()
	var branched = C.volume(fork.journal.pages,"leviathan",0,3,voice).species_notes[0]
	assert(branched.text == history[0].text and branched.refs[0] == history[0].refs[0])
	assert(branched.refs[1] != history[0].refs[1] and branched.refs[1] in fork.journal.pages[3].leviathan.map(func(e): return e.id))
	# 旧版封存的五国行动力仍应重现原来的 24 年记录。
	var old = Sim.new()
	old.use_history_demo_stats()
	old.start_recorded("云海")
	for i in 24: old.step()
	var original = C.report(old,"tuomatou",24)
	assert("派去44人" in original and "境内迁居 44 人" in original)
	assert(Records.restore(Records.store(old)).history == old.history)
	print("REGIONAL NEWS PASS")
	quit()
