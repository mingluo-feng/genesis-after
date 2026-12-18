extends SceneTree

const Sim = preload("res://simulation/core/simulation.gd")


func _init():
	var w = Sim.new()
	var extinct = 0
	var stalled = 0
	var research = 0
	var peak = 0
	var nations = 0
	for seed_id in 12:
		w.start("industry-%d" % seed_id)
		assert(w.geography.key == w.master and w.world_setup.regions.key == w.master)
		for i in 100:
			w.step()
			for c in w.nations.values():
				var b = c.balance
				assert(b.idle >= 0 and b.power >= 0 and c.pop <= w._cap(c))
				assert(c.ore >= 0 and c.food >= 0 and c.food <= w.economy.p.storagePerPerson*c.pop)
				assert(w.economy.valid(c.shares) and w.economy.valid(c.target))
				assert(b.research == c.research and b.ore == c.ore and b.food == c.food)
				if w.history[i].nations[c.id].pop == 0:
					assert(c.pop == 0)
		for c in w.nations.values():
			nations += 1
			extinct += int(c.pop == 0)
			stalled += int(c.land.size() == 1)
			research += int(c.level > 0)
			peak = maxi(peak,c.pop)
	print("Countries %d | extinct %d | single region %d | discoveries %d | peak end population %d" % [nations,extinct,stalled,research,peak])
	print("INDUSTRIES PASS")
	quit()
