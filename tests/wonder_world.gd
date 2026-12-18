extends SceneTree
const Records = preload("res://game/history/records.gd")
const Sim = Records.Sim
const W = Sim.Wonders


func _initialize():
	var base = Sim.new()
	base.start("奇观")
	var setup = base.world_setup.duplicate(true)
	assert(not base.snapshot().has("wonders"))
	var data = W.blank()
	data.definitions = W.examples()
	W.place(data,"originium_storm",base.geography.land.keys()[0])
	setup.wonders = data
	for roster in [{},base.races]:
		var world = Sim.new(false)
		assert(world.set_world(setup) and world.configure(roster))
		world.start("奇观")
		var before = Records.fingerprint(world)
		var start = world.history[0].duplicate(true)
		assert(start.wonders.instances.w1.age==0 and Records.fingerprint(world)==before)
		world.step()
		world.step()
		assert(world.history[0]==start and world.history[2].wonders.instances.w1.age==2)
		var fork = Records.branch(world,1)
		fork.step()
		assert(fork.history==world.history)
		var copy = Records.restore(Records.store(world))
		assert(copy and copy.history==world.history)
		print("WONDER WORLD PASS ",roster.size())
	quit()