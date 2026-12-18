extends SceneTree
const S = preload("decision_samples.gd")


func _initialize():
	var world = preload("res://game/world/supply_trial.gd").create()
	assert(world)
	var c = world.nations.tuomatou
	print("DEMO ",c.explored," ",c.pop," ",c.food," ",c.moves)
	assert(c.explored.size()==2 and c.food==3)
	world.step()
	var report = world.decision_reports.tuomatou
	print("DEMO choice ",report.selected.site," ",report.baseline.needs," ",report.selected.success," ",report.selected.failure," actual ",c.balance.short)
	assert(report.selected.site)
	var replay = S.Records.restore(S.Records.store(world))
	assert(replay and replay.history==world.history and replay.journal.pages==world.journal.pages)
	print("DECISION DEMO PASS")
	quit()
