extends SceneTree
const Records = preload("res://game/history/records.gd")
const Sim = Records.Sim
const Base = Sim.Packs.Base
const Species = Sim.Packs.Species
const Behavior = Sim.Packs.Behavior
const C = Species.Composition
const T = C.Traits
const W = Sim.Wonders


func _initialize():
	var local = {"name":"林灵","description":"","traits":["concept"],"habitat":{"attributes":{
		"attr_1":{"name":"灵力","initial":1,"min":0,"max":100,"carry":true},
		"attr_2":{"name":"感知","initial":2,"min":0,"max":100,"carry":true}},
		"responses":[{"source":"species","field":"attr_2","sign":">=","threshold":1,"effect":"attr_1","amount":3}]}}
	var data = T.package(C.flat(local),"蕴灵",["attr_1"],["响应1","技能_concept"]).data
	var profile = C.unpack(local,data).data
	var sid = Species.key(profile)
	assert(not Species.problem(profile,sid))
	assert(Species.key(JSON.parse_string(JSON.stringify(profile)))==sid)
	assert(Species.key(C.unpack(profile,T.remove(data,"蕴灵",false).data).data)==Species.key(local))
	var off = profile.duplicate(true)
	off["组合"]["特性"]["蕴灵"] = false
	assert(not Species.skills(off) and not C.environment(off).responses and C.environment(off).attributes.size()==2)
	assert(Species.skills(profile) and sid!=Species.key(off))
	var malformed = profile.duplicate(true)
	malformed["组合"]["响应"] = ["悬空"]
	assert(Species.problem(malformed,Species.key(malformed)))
	var item = JSON.parse_string(JSON.stringify(T.compose("species",data,true).items["蕴灵"]))
	var target = Species.blank()
	target.name = "海灵"
	target.habitat = {"attributes":{"attr_1":local.habitat.attributes.attr_2}}
	assert(not T.attach("species",C.flat(Species.blank()),item).ok)
	var imported = T.attach("species",C.flat(target),item)
	assert(imported.ok,str(imported))
	var copy = C.unpack(target,imported.data).data
	assert(not Species.problem(copy,Species.key(copy)))
	assert(copy.habitat.responses[0].field=="attr_1" and copy.habitat.responses[0].effect=="attr_2")
	assert(copy.habitat.attributes.attr_2.name=="灵力" and target.habitat.attributes.size()==1)
	var incoming = item.duplicate(true)
	incoming.rules.erase("技能_concept")
	var gap = C.flat(target)
	gap["规律"]["响应2"] = {"响应":{"field":"温度","sign":">","threshold":1,"effect":"work","amount":1}}
	var appended = T.attach("species",gap,incoming)
	assert(appended.ok and appended.data["规律"].size()==2)
	print("SPECIES TRAIT LINKS PASS")
	var setup = Sim.new(false)
	var map = Sim.RegionWorld.new()
	map.build("共生",0,58,40,setup.cfg.world_maps.regional)
	var home = map.frozen.locations.front()[0]
	var country = Sim.Packs.builtin("tuomatou").duplicate(true)
	country.id = Sim.Packs.new_id()
	country.population_mix = {sid:10000}
	country.species_profiles = {sid:profile}
	var irrigation = Base.sample()
	irrigation["属性"]["渠长"] = {"类型":"存量","初值":10}
	country.country_base = T.package(irrigation,"兴修水利",["水利","渠长"],[],true).data
	country.country_base["互斥"] = {"兴修水利":"灌溉方式"}
	assert(not T.remove(country.country_base,"兴修水利",true).ok)
	var canal = Base.reuse(Base.blank(),country.country_base,"特性","兴修水利").data
	assert(canal["归属"]==country.country_base["归属"] and canal["互斥"]==country.country_base["互斥"])
	assert(canal["属性"]["渠长"]["初值"]==10)
	var swarm = Behavior.fireflies()
	swarm.entity_base = T.package(swarm.entity_base,"蓄光",["余辉"],[],true).data
	assert(Behavior.Base.reuse(Behavior.Base.blank(),swarm.entity_base,"特性","蓄光").data["归属"]["余辉"]=="蓄光")
	country.entity_rules = Behavior.attach({},swarm)
	var wonders = W.blank()
	wonders.definitions["world_tree"] = T.package(W.examples().world_tree,"萌发",["树冠"],[],true).data
	W.place(wonders,"world_tree",home)
	var options = {"regions":map,"capitals":{country.id:home},"wonders":wonders,"habitat":Sim.Habitat.defaults()}
	var roster = {country.id:country}
	assert(setup.set_world(options),str([W.problem(wonders,map.land),Sim.Habitat.problem(options.habitat),home,map.land.get(home)]))
	assert(setup.configure(roster),str(Sim.Packs.problem(country,setup.catalog.templates.keys())))
	setup.start(map.key)
	var stamp = Records.fingerprint(setup)
	var trial = setup.Regional.run(setup)
	assert(trial.ok and Records.fingerprint(setup)==stamp)
	assert(trial.country_base[country.id].effects["产出率"]==6)
	setup.step()
	assert(setup.history[1].habitat.regions[home].groups[sid].attributes.attr_1.value==4)
	assert(setup.history[1].wonders.instances.w1.values["树冠"]>1)
	assert(setup.entity_countries[0].sites[home].attributes["余辉"]>0)
	setup.step()
	var replay = Records.restore(Records.store(setup))
	assert(replay and replay.history==setup.history)
	var fork = Records.branch(setup,1)
	fork.step()
	assert(fork.history==setup.history)
	print("TEMPLATE TRAITS WORLD / REPLAY / BRANCH PASS")
	quit()
