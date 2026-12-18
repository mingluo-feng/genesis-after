extends SceneTree

const Sim = preload("res://simulation/core/simulation.gd")

func _init():
	var args = OS.get_cmdline_user_args()
	var w = Sim.new()
	w.start(args[1] if args.size() > 1 else "t152")
	for i in 100:
		w.step()
		assert(w.turn == i+2 and w.history.size() == w.turn)
		for cid in w.order:
			var c = w.nations[cid]
			assert(w.economy.valid(c.target) and w.economy.valid(c.shares))
			assert(c.food >= 0 and c.ore >= 0 and c.pop >= 0)
			var b = c.balance
			assert(b.idle >= 0 and is_equal_approx(b.active[0]+b.active[1]+b.active[2]+b.idle,b.power))
			assert(not w.history.back().has("workers"))
			for t in c.land:
				assert(w.owners[t] == cid)
	if args.size():
		var out = FileAccess.open(args[0],FileAccess.WRITE)
		out.store_string(JSON.stringify(w.history))
		out.close()
	print("SIM PASS")
	quit()
