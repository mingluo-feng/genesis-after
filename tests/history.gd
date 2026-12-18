extends SceneTree
## 切在已结算的轮末，不把旧时间线下一轮的自动行动带到新分支。

const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")


func _init():
	var world = Sim.new()
	var original_order = world.order.duplicate()
	assert(not world.configure({}))
	assert(not world.configure(world.races,original_order.slice(1)))
	assert(not world.configure(world.races,original_order.slice(1)+[original_order.back()]))
	assert(world.order == original_order)
	var pair = Sim.new(false)
	var first_id = original_order.front()
	var last_id = original_order.back()
	var roster = {first_id:world.races[first_id],last_id:world.races[last_id]}
	assert(pair.configure(roster,[last_id,first_id]))
	pair.start("custom-order")
	var reversed = Sim.new(false)
	assert(reversed.configure(roster,[first_id,last_id]))
	reversed.start("custom-order")
	assert(pair.geography.ids == reversed.geography.ids and pair.land == reversed.land)
	assert(pair.journal.world != reversed.journal.world)
	pair.step()
	assert(Records.branch(pair,1).order == [last_id,first_id])
	world.start("genesis-evolution")
	for i in 4:
		world.step()
	assert(world.geography.key == "genesis-evolution" and world.capacity == world.cfg.world_maps.regional.default_count)
	assert(world.commands == [["step"],["step"],["step"],["step"]])
	var slot = Records.store(world)
	assert(Records.restore(slot).history == world.history)
	var data = Records.read_slot(slot)
	assert(world.cfg.rules_version == Records.VERSION)
	for version in ["evolution-3","evolution-4","evolution-5","evolution-6",Sim.LEGACY,"evolution-7"]:
		data.rules = version
		assert(Records.restore_data(data) == null)
	var obsolete = Sim.new()
	obsolete.cfg.rules_version = "evolution-7"
	assert(Records.store(obsolete).is_empty())
	# 即使将旧版存档改名，也不能绕过版本检查。
	var invalid = Records.store(world)
	var payload = JSON.stringify(data)
	var file = FileAccess.open("user://"+invalid,FileAccess.WRITE)
	file.store_line(payload.sha256_text())
	file.store_string(payload)
	file.close()
	assert(Records.read_slot(invalid) == null and Records.restore(invalid) == null)
	var old_name = "evolution-7-"+Records.slot_key(invalid)+Records.EXT
	assert(not FileAccess.file_exists("user://"+old_name))
	assert(DirAccess.rename_absolute("user://"+invalid,"user://"+old_name) == OK)
	assert(old_name not in Records.slots() and Records.restore(old_name) == null)
	assert(DirAccess.remove_absolute("user://"+old_name) == OK)
	var sample = Sim.new()
	sample.start_history_demo()
	var sample_name = Records.store(sample)
	assert(sample_name.begins_with(Records.SAMPLE_PREFIX) and Records.restore(sample_name))
	var disguised = Records.PREFIX+Records.slot_key(sample_name)+Records.EXT
	assert(not FileAccess.file_exists("user://"+disguised))
	assert(DirAccess.rename_absolute("user://"+sample_name,"user://"+disguised) == OK)
	assert(Records.read_slot(disguised) == null and Records.restore(disguised) == null)
	assert(DirAccess.remove_absolute("user://"+disguised) == OK)
	assert(Records.restore("world-2000-01-01T00-00-00-1-0.replay") == null)
	assert(Records._replay(Sim.new(),"legacy",[["take",first_id]]) == null)
	var before = Records.fingerprint(world)
	for n in world.history.size():
		var fork = Records.branch(world,n)
		assert(fork != null and fork.turn == n+1 and fork.journal.line != world.journal.line)
		assert(fork.history == world.history.slice(0,n+1))
		fork.step()
		assert(Records.fingerprint(world) == before)
		assert(Records.restore(Records.store(fork)).journal.pages == fork.journal.pages)
		assert(Records.branch(fork,n+1).history == fork.history)
	assert(Records.branch(world,-1) == null and Records.branch(world,world.turn) == null)
	var hands_off = Records.branch(world,3)
	hands_off.step()
	assert(hands_off.history.back() == world.history.back())
	_custom_world(roster)
	print("HISTORY PASS")
	quit()


func _custom_world(roster):
	var w = Sim.new(false)
	var data = Sim.RegionWorld.new()
	data.build("风",8,50,40,w.cfg.world_maps.regional)
	for invalid in [null,{},{"regions":null},{"regions":{}},{"regions":data,"spacing":0},
			{"regions":data,"stock":{}},{"regions":data,"unexpected":true}]:
		assert(not w.set_world(invalid))
	var options = {"regions":data,
		"stock":{"foodPerPop":4,"ore":7,"beast":3},"spacing":6}
	assert(w.set_world(options) and w.configure(roster))
	w.start("风")
	assert(not w.set_world({}))
	for nation in w.nations.values():
		assert(nation.food == nation.pop*4 and nation.ore == 7 and nation.beast == 3)
		assert(data.index.has(nation.land[0]))
	var other = Sim.new(false)
	options.spacing = 2
	assert(other.set_world(options) and other.configure(roster))
	other.start("风")
	assert(other.journal.world != w.journal.world and w.world_setup.spacing == 6)
	for i in 5:
		w.step()
	var stamp = Records.fingerprint(w)
	var restored = Records.restore(Records.store(w))
	assert(restored and restored.land == w.land and restored.journal.pages == w.journal.pages)
	var fork = Records.branch(restored,2)
	assert(fork and fork.land == w.land and fork.world_setup == w.world_setup)
	fork.step()
	assert(fork.history == w.history.slice(0,4) and Records.fingerprint(w) == stamp)
