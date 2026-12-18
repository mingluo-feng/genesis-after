extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Maps = preload("res://game/world/workshop_map.gd")
const Fit = preload("res://game/world/opening_compatibility.gd")
const Species = Sim.Packs.Species
const Rules = Sim.Habitat.Responses


func _init():
	var rules = [
		{"field":"潮能","sign":">=","threshold":100,"effect":"birth","amount":20},
		{"field":"潮能","sign":"<","threshold":100,"effect":"work","amount":-25},
		{"field":"灰烬","sign":"=","threshold":0,"effect":"mortality","amount":8},
		{"field":"未知","sign":"<=","threshold":0,"effect":"mortality","amount":100},
		{"field":"辉光","sign":">","threshold":49,"effect":"work","amount":10}]
	for bad in [{"field":"错 名"},{"amount":0},{"effect":"foo"},{"sign":"!"},{"threshold":INF}]:
		assert(Rules.problem([rules[0].merged(bad,true)]))
	var attributes = {"attr_1":{"name":"蓄潮灵力","initial":60,"min":0,"max":100,"carry":true},
		"attr_2":{"name":"感知","initial":15,"min":-50,"max":100,"carry":false}}
	for bad in [{"name":"劳动效率"},{"name":"感知"},{"carry":0},{"min":65},{"max":-1},{"initial":INF}]:
		assert(Rules.attribute_problem(attributes.merged({"attr_1":attributes.attr_1.merged(bad,true)},true)))
	rules.append_array([
		{"field":"潮能","sign":">=","threshold":100,"effect":"attr_1","amount":70},
		{"field":"潮能","sign":">=","threshold":100,"effect":"attr_1","amount":-15},
		{"field":"潮能","sign":"<","threshold":40,"effect":"attr_1","amount":-10},
		{"field":"潮能","sign":">=","threshold":0,"effect":"attr_2","amount":5},
		{"source":"species","field":"attr_1","sign":">=","threshold":100,"effect":"attr_2","amount":5},
		{"source":"species","field":"attr_2","sign":">=","threshold":25,"effect":"attr_1","amount":5},
		{"source":"species","field":"birth","sign":">=","threshold":120,"effect":"work","amount":1}])
	for bad in [{"source":"unknown"},{"field":"attr_9"},{"field":"潮能"},{"extra":true}]:
		assert(Rules.problem([rules.back().merged(bad,true)],attributes))
	assert(Rules.problem(rules) and not Rules.problem(rules,attributes))
	var local_only = {"birth":100,"work":0,"mortality":0}
	Rules.apply_to(local_only,rules.slice(9),{"attr_1":100,"birth":120},attributes)
	assert(not local_only.has("responses") and local_only.attributes.attr_2.value==15)
	Rules.apply_to(local_only,rules.slice(9),{},attributes,{"attr_1":100})
	assert(local_only.attributes.attr_2.value==20)
	var energy = {"field":"灵气","sign":">=","threshold":80}
	var level = {"source":"species","field":"attr_1","sign":">=","threshold":100}
	var combined = {"conditions":[energy,level],"effect":"work","amount":7}
	for bad in [null,[],[level],[energy,{}],[level,level.merged({"field":"attr_9"},true)],[energy,level.merged({"amount":1})]]:
		assert(Rules.problem([combined.merged({"conditions":bad},true)],attributes))
	assert(not Rules.problem([combined],attributes))
	for sample in [[80,100,7],[80,99,0],[79,100,0],[0,0,0],[null,100,0]]:
		var one = {"work":0}
		var observed = {} if sample[0]==null else {"灵气":sample[0]}
		Rules.apply_to(one,[combined],observed,attributes,{"attr_1":sample[1]})
		assert(one.work==sample[2] and one.get("responses",[]).size()==int(sample[2]>0))
	var window = {"conditions":[energy,{"field":"灵气","sign":"<","threshold":90}],"effect":"attr_1","amount":40}
	var paired = {"conditions":[level,{"source":"species","field":"attr_2","sign":"=","threshold":15}],"effect":"attr_2","amount":2}
	var staged = {"work":0}
	Rules.apply_to(staged,[paired,combined,window],{"灵气":80},attributes)
	assert(staged.attributes.attr_1.value==100 and staged.work==7 and staged.attributes.attr_2.value==17)
	assert(not Rules.evaluate(window,{"灵气":90},{}).met)
	rules.append(combined)
	rules.append({"conditions":[level,{"field":"未知","sign":"=","threshold":0}],"effect":"work","amount":60})
	var profile = {"name":"潮灵","description":"","traits":[],"habitat":{"attributes":attributes,"responses":rules,"consumption":{"潮能":50}}}
	var sid = Species.key(profile)
	assert(not Species.problem(profile,sid))
	var country = Sim.Packs.builtin("tuomatou")
	country.id = "user_1234567890abcdef12345678"
	country.stats.pop = 2
	country.population_mix = {sid:10000}
	country.species_profiles = {sid:profile}
	var w = Sim.new(false)
	var map = Sim.RegionWorld.new()
	map.build("潮声",0,58,40,w.cfg.world_maps.regional)
	map.enable_waters(Sim.RegionWorld.Deep.VERSION)
	var t = map.frozen.locations.front()[0]
	var other = map.frozen.locations[1][0]
	var fields = {"潮能":{t:100},"灰烬":{t:0},"灵气":{t:80}}
	var habitat = Sim.Habitat.defaults()
	habitat.profiles["*"] = {"breath":"air"}
	var setup = {"regions":map,"capitals":{country.id:t},"habitat":habitat,"resource_mode":"zero",
		"tile_laws":Maps.bind_fields({},map,fields),"resource_links":{"辉光":{"source":"潮能","ratio":0.5}}}
	var countries = {country.id:country}
	assert(w.set_world(setup) and w.configure(countries))
	var fit = Fit.resolve(w,countries,map.key)
	assert(fit.responses.size()==rules.size() and fit.needs.size()==1)
	w.start(map.key)
	var stamp = Records.fingerprint(w)
	var h = w.habitat
	var q = h.assess(sid,h.current[t])
	assert(q.birth==120 and q.work==18 and q.mortality==8 and q.responses.size()==9,str(q))
	var readings = q.responses.back().values
	assert(readings.size()==2 and readings[0]==80 and readings[1]==100 and h.watched.has("灵气"),str(readings))
	assert(not h.watched.has("attr_1") and not h.watched.has("birth"))
	assert(q.attributes.attr_1=={"name":"蓄潮灵力","before":60,"requested":55,"value":100})
	assert(q.species_readings=={"attr_1":100,"attr_2":20,"birth":120})
	assert(q.attributes.attr_2.after_tile==20 and q.attributes.attr_2.value==25)
	var reversed = rules.duplicate()
	reversed.reverse()
	var check = {"birth":100,"work":0,"mortality":0}
	Rules.apply_to(check,reversed,h.current[t].observed,attributes)
	assert(check.attributes==q.attributes and check.work==q.work)
	assert(not h.assess(sid,h.current[other]).has("responses"))
	assert(not h.assess("elf",h.current[t]).has("responses"))
	var summary = Fit.describe(w,fit,fields)
	assert("蓄潮灵力" in summary and "合计 60 → 100" in summary)
	assert("自身 · 蓄潮灵力不低于100，感知 +5　读数 100 · 触发" in summary,str(summary))
	assert("自身 · 感知不低于25，蓄潮灵力 +5　读数 20 · 未触发" in summary,str(summary))
	assert("地块灵气 80、自身蓄潮灵力 100 · 触发" in summary,str(summary))
	assert("地块未知 无读数 · 跳过" in summary,str(summary))
	assert("触发" in summary and "当地无读数" in summary and "未触发" in summary)
	var trial = w.Regional.run(w)
	assert(trial.ok and trial.resource_bill.after[t]["图_潮能"]==0)
	assert(stamp==Records.fingerprint(w))
	w.step()
	var first = w.history[1].habitat
	assert(first.conditions[t].observed["潮能"]==100)
	assert(first.regions[t].groups[sid].responses==q.responses)
	assert(first.regions[t].groups[sid].attributes==q.attributes)
	var details = "\n".join(Sim.Habitat.describe(first.conditions[t],first.regions[t].groups,{sid:profile}))
	assert("感知　15 → 地块 20 → 本族 25" in details and "自身 · 蓄潮灵力" in details)
	assert("地块 · 灵气不低于80 且 自身 · 蓄潮灵力不低于100" in details)
	assert(h.assess(sid,h.opening[t]).attributes==q.attributes)
	assert(h.assess(sid,h.current[other]).attributes.attr_1.value==60)
	for i in 2:
		var next = h.assess(sid,h.current[t])
		assert(next.attributes.attr_1.before==100 and next.attributes.attr_1.value==90,str(next))
		assert(next.attributes.attr_2.before==15 and next.attributes.attr_2.value==20)
	assert(h.current[t].observed["潮能"]==0)
	assert(h.assess(sid,h.current[t]).responses[0].rule.effect=="work")
	w.step()
	assert(w.history[2].habitat.regions[t].groups[sid].attributes.attr_1.value==90)
	var replay = Records.restore(Records.store(w))
	assert(replay and replay.history==w.history)
	var branch = Records.branch(w,1)
	branch.step()
	assert(branch.history==w.history)
	print("SPECIES RESPONSES PASS")
	quit()
