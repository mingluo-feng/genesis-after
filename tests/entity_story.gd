extends SceneTree
const Demo = preload("res://labs/translator/records/entity_demo.gd")
const Story = preload("res://text_core/records/entity_story.gd")
const Records = preload("res://game/history/records.gd")
const C = preload("res://game/history/chronicle.gd")
const Adapter = preload("res://text_core/game_article.gd")


func _init():
	var w = Demo.world()
	assert(w)
	var before = Records.fingerprint(w)
	var preview = w.Regional.run(w,"tuomatou",w.nations.tuomatou.shares)
	assert(before==Records.fingerprint(w))
	for row in preview.entity_countries:
		var trace = preview.entity_traces[row.id]
		var d = Story.extract(w,row,trace,row.id)
		print(row.name," ",Story.observation([d],true))
		assert(d.focus and d.objective)
		assert(d.routes.is_empty() if row.id=="originium" else not d.routes.is_empty())
		var no_focus = d.merged({"focus":false},true)
		var no_objective = d.merged({"objective":false},true)
		assert("路径样本" not in Story.observation([no_focus],true) and "最高覆盖率" in Story.observation([no_focus],true))
		assert("最高覆盖率" not in Story.observation([no_objective],true))
		for route in d.routes:
			for i in range(1,route.via.size()):
				assert(route.via[i] in w.near[route.via[i-1]])
		if row.id=="originium":
			var other = Story.extract(w,row,trace,"tuomatou")
			print("托码头 ",Story.annual(other,false))
			assert(other.converted>0 and other.converted<=d.converted and other.routes.is_empty())
			assert(d.people.all(func(x): return x.species!="human"))
			assert(d.inside==d.converted and d.units==row.pop)
		else:
			assert(not d.people and not d.losses and d.routes.all(func(r): return r.via.size()==1))
	w.step()
	var pages = w.journal.entity_pages
	var d = pages[1].originium[0].evidence.inputs.entities[0]
	assert(not d.losses and not d.routes and not d.births and d.inside>0)
	var first = C.report(w,"originium",1)
	print(first.left(330))
	assert("消散" not in first and "最后的净土" in first and "覆盖率" in first)
	assert("观测记录" in first and "战报" not in first and first==C.report(w,"originium",1,true))
	var article = Adapter.annual(w,"originium",1)
	assert(article.tags=="【实体叙事】＋【客观记录】" and not article.has("manuscript"))
	for cid in Story.countries(w):
		var source = Story.pages_for(w,cid)
		var a = C.annual(source,cid,1)
		var v = C.volume(source,cid,0,1)
		var neutral = Adapter.annual(w,cid,1)
		if cid in w.order:
			var pair = C.Editions.for_reader(cid)
			var history = []
			C.Editions.step(pair,Adapter.annual(w,cid,0),history)
			assert(C.Editions.render(pair,neutral,history).text==a.text)
			assert(C.Editions.render(pair,Adapter.volume(w,cid,0,1)).text==v.text)
		if cid=="tuomatou":
			print(a.text)
			print(v.text)
			assert("失控源石" in a.text and "失控源石" in v.text and "最后的净土" not in a.text)
			var packet = C.Editions.render(C.Editions.for_reader(cid),neutral).packet
			assert(packet.species.keep.all(func(line): return not line.species.is_empty()))
			assert(not d.styles.is_empty() and source[1][cid].filter(func(e): return e.kind=="settlement").front().evidence.inputs.entities[0].styles.is_empty())
			assert("失控源石" in neutral.text and a.text.count("45人因源石感染转化")==1)
			var receipt = source[1][cid].filter(func(e):return e.kind=="settlement").front()
			assert(receipt.evidence.accounts.pop.flows["实体转化"]==-45)
			assert("实体转化 45 人" in C.report(w,cid,1))
			assert("自然死亡 46 人" not in C.report(w,cid,1))
	w.step()
	assert(first==C.report(w,"originium",1))
	assert(Records.restore(Records.store(w)).journal.entity_pages==pages)
	var branch = Records.branch(w,1)
	assert(branch.journal.entity_pages==pages.slice(0,2))
	assert(branch.journal.pages==w.journal.pages.slice(0,2))
	var later = pages[2].originium[0].evidence.inputs.entities[0]
	assert(later.inside==later.converted+d.inside)
	assert(later.routes.all(func(r): return r.day>365 and r.end<=730))
	assert(not Story.extract(w,preview.entity_countries[0],preview.entity_traces.originium,"unaffected"))
	assert(_mixed(w))
	print("ENTITY STORY PASS")
	quit()


# 有国土的国家也能选择实体叙事，客观记录同样只由国家提供。
func _mixed(original):
	var sim = Demo.Scenario.Sim.new(false)
	var p = sim.Packs.builtin("tuomatou")
	p.id = "user_1234567890abcdef12345678"
	var profile = {"name":"观测者","description":"","traits":[]}
	var sid = sim.Packs.Species.key(profile)
	p.population_mix = {"human":6000,sid:4000}
	p.species_profiles = {sid:profile}
	p.entity_rules = sim.Packs.Behavior.component(Demo.Scenario.example(1))
	p.entity_rules.traits.erase("landless")
	var setup = original.world_setup.duplicate(true)
	setup.erase("entity_countries")
	if not sim.set_world(setup) or not sim.configure({p.id:p}): return false
	sim.start(original.master)
	sim.step()
	var a = C.annual(sim.journal.pages,p.id,1)
	var b = C.annual(sim.journal.pages,p.id,1,true)
	return "霜花" in b.text and "覆盖率" in a.text and "覆盖率" not in b.text
