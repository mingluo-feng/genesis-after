extends SceneTree

const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")


func _initialize():
	var w = Sim.new(false)
	var terrain = Sim.RegionWorld.new()
	terrain.build("云海",0,58,60,w.cfg.world_maps.regional)
	assert(w.set_world({"regions":terrain,"spacing":3,"stock":{"ore":5,"beast":3,"foodPerPop":4}}))
	assert(w.configure_templates(w.catalog.initial.slice(0,3)))
	w.start("云海")
	print("Regional terrain: ", w.land.values().count("平原")," / ",w.land.values().count("森林")," / ",w.land.values().count("山地"))
	for region in w.land:
		for n in w.near[region]:
			assert(region in w.near[n])
	w.step()
	var mid = Records.restore(Records.store(w))
	assert(mid != null and mid.history == w.history and mid.geography.ids == terrain.ids)
	assert(mid.geography.terrain_image.get_data() == terrain.terrain_image.get_data())
	assert(mid.geography.flow == terrain.flow and mid.near == w.near)
	assert(mid.journal.world == w.journal.world)
	for i in 24:
		w.step()
	var prior = Records.fingerprint(w)
	var restored = Records.restore(Records.store(w))
	assert(restored and w.history == restored.history and w.journal.pages == restored.journal.pages)
	var fork = Records.branch(restored,5)
	assert(fork and fork.history[-1] == w.history[5] and fork.geography.ids == terrain.ids)
	fork.step()
	assert(fork.history[-1] == w.history[6])
	assert(Records.restore(Records.store(fork)) != null and Records.fingerprint(w) == prior)
	var other = Sim.new(false)
	var bad = w.world_setup.duplicate(true)
	bad.regions.locations[0][1] = -1
	assert(not other.set_world(bad))
	assert(other.set_world(w.world_setup))
	assert(not other.set_world({}) and other.geography.ids == terrain.ids)
	assert(_capital_setup(w))
	print("REGION HISTORY PASS")
	quit()


func _capital_setup(w):
	var map = w.geography
	var ids = w.order.duplicate()
	var original = map.sites(w.master,ids.size(),1)
	var a = ids[0]
	var b = ids[1]
	var trial = Sim.new(false)
	for invalid in [[],{a:"不存在的地区"},{a:original[0],b:original[0]}]:
		assert(not trial.set_world({"regions":map,"capitals":invalid}))
	var fixed = {a:original[1]}
	assert(trial.set_world({"regions":map,"spacing":1,"capitals":fixed}))
	assert(not trial.configure_templates(ids.slice(1)))
	assert(trial.configure_templates(ids))
	trial.start(w.master)
	assert(trial.owners.size() == ids.size() and trial.owners[original[1]] == a)
	assert(trial.owners[original[2]] == ids[2])
	trial.step()
	assert(Records.restore(Records.store(trial)).history == trial.history)
	ids.reverse()
	var shuffled = Sim.new(false)
	assert(shuffled.set_world(trial.world_setup) and shuffled.configure_templates(ids))
	shuffled.start(w.master)
	assert(shuffled.nations[a].land == [original[1]])
	# 间距无法满足且每块地都须使用时，仍保证一国一地。
	var full = map.sites(w.master,w.capacity,12,{0:original[1],2:original[0]})
	assert(full[0] == original[1] and full[2] == original[0])
	return full.size() == w.capacity and map.land.keys().all(func(t): return (t in full) == (map.land[t] != "水域"))
