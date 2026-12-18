extends SceneTree
## 同一套地图、居民和自动演化参数，切换国家法则。核对迁居只执行一次。
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Maps = preload("res://game/world/workshop_map.gd")
const F = Sim.Foundation.F


func _initialize():
	var base = Sim.new(false)
	var ids = base.catalog.initial.slice(0,2)
	var map = Sim.RegionWorld.new()
	map.build("合流",0,58,60,base.cfg.world_maps.regional)
	map.enable_waters(Sim.RegionWorld.Deep.VERSION)
	var caps = {}
	for t in map.land:
		if map.land[t]=="水域": continue
		for n in map.near[t]:
			if map.land[n]=="水域": continue
			caps = {ids[0]:t,ids[1]:n}
			break
		if caps: break
	var home = caps[ids[0]]
	var dest = caps[ids[1]]
	var habitat = Sim.Habitat.defaults()
	habitat.profiles["*"] = {"breath":"air","heat":[0,1000],"oxygen":[0,100],"wind":[0,100],"humidity":[0,100]}
	for sid in habitat.profiles:
		if sid!="*": habitat.profiles[sid] = {"minimums":{"魔力":300}}
	var params = Sim.Automatic.defaults()
	params.migration_pct = 100
	params.ore_target = 23
	var options = {"regions":map,"capitals":caps,"variant":"ruling","habitat":habitat,
		"auto_policy":params,"tile_laws":Maps.bind_fields({},map,{"魔力":{dest:600}})}
	var custom = F.blank()
	custom["规则群"]["往来"] = true
	custom["规律"]["限迁"] = F._rule("迁居","往来","迁出","1")
	var legacy = F.blank()
	legacy.format = F.LEGACY
	for pack in [{},custom,F.blank(),legacy]:
		var setup = options.duplicate()
		if pack: setup.civil_laws = pack
		var w = Sim.new(false)
		assert(w.set_world(setup) and w.configure_templates(ids))
		w.start(map.key)
		var sid = w.local_state.tiles[home].people.keys().front()
		assert(w.habitat.assess(sid,w.habitat.current[home]).stress==100)
		assert(w.habitat.assess("无需求",w.habitat.current[home]).stress==0)
		var before = Records.fingerprint(w)
		var trial = w.Regional.run(w)
		assert(trial.ok and before==Records.fingerprint(w))
		var moves = trial.events.filter(func(e):return e.kind=="migration")
		print(pack.get("format","auto"), " ", trial.world.migrants, " ", moves.map(func(e):return e.data.reason))
		if not pack:
			assert(moves.any(func(e):return e.data.reason=="habitat" and e.data.count>1))
		elif pack==custom:
			assert(moves and moves.all(func(e):return e.data.reason=="civil_law" and e.data.count==1))
		else:
			assert(not moves)
		w.step()
		if pack: assert(w.annual.migrants==trial.world.migrants)
		w.step()
		var slot = Records.store(w)
		var replay = Records.restore(slot)
		assert(replay,slot)
		assert(replay.world_setup.auto_policy==w.world_setup.auto_policy)
		assert(replay.history==w.history)
		var branch = Records.branch(replay,1)
		branch.step()
		assert(branch.history==w.history)
	print("COMBINED EVOLUTION PASS")
	quit()
