extends SceneTree
const World = preload("res://simulation/core/world.gd")

func _initialize():
	var args = OS.get_cmdline_user_args()
	var mode = args[0] if args else "points"
	var variant = args[1] if args.size() > 1 else "single"
	var years = int(args[2]) if args.size() > 2 else 100
	for world_seed in [20261215,42,314159,7,1009]:
		var first = World.create({"mode":mode,"variant":variant,"seed":world_seed})
		assert(first.ok)
		var state = first.state
		var need = 0
		var gap = 0
		var migrants = 0
		for year in range(1,years+1):
			var result = World.run(state)
			if not result.ok:
				print("FAIL ",year,result.stage,result.error)
				quit(1)
				return
			state = result.state
			var w = result.world
			need += w.need
			gap += w.shortage
			migrants += w.migrants
			if year == years or (world_seed==20261215 and year in [1,10,30,60,100]):
				var counts = []
				for cid in ["tuomatou","leviathan","chong","mingmingming","niciyuan"]:
					counts.append(result.countries[cid].population.after.total)
				print("%s %s %d y%d pop %d %s sign %d harvest %d need %d stock %d gap %d cumulative %.2f%% migrants %d" % [
					mode,variant,world_seed,year,w.pop_after,str(counts),result.species.sign.total,w.harvest,w.need,w.food_after,w.shortage,100.0*gap/need,migrants])
	print("BALANCE PASS")
	quit()
