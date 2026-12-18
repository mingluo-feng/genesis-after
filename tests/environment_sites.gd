extends "res://tests/plant_cycle.gd"
const WorkshopMap = preload("res://game/world/workshop_map.gd")


func _opening(title):
	var map = sample(title)
	var fields = Types.initial_fields(map.frozen.biomes,{"初始林冠":{A:800,B:0,C:0},"初始草被":{A:0,B:750,C:0}})
	var pack = WorkshopMap.bind_fields(Native.build(map,true),map,fields)
	var recipe = WorkshopMap.unbind_fields(pack,map,fields)
	assert(recipe.get("native_layout",false))
	var rebound = WorkshopMap.bind_fields(recipe,map,fields)
	assert(rebound.objects==pack.objects)
	var w = Sim.new(false)
	assert(w.set_world({"regions":map,"surface_cycle":Sim.SurfaceCycle.VERSION,"tile_laws":pack,"capitals":{"tuomatou":A}}))
	assert(w.configure_templates(["tuomatou"]))
	w.start(map.key)
	var frame = w.history[0]
	var forest = Types.inspect(w,frame,A)
	var field = Types.inspect(w,frame,B)
	assert(forest.source==field.source and forest.source.name==title)
	assert(forest.current.label=="森林" and field.current.label=="草地")
	assert(w.supports_site(A,"森林") and not w.supports_site(B,"森林"))
	assert(w.surface_cycle.effects[A].stock>w.surface_cycle.effects[B].stock)
	assert(w.surface_cycle.law_system.current.state[B]["植被"]==75)
	return w


func _initialize():
	var w = _opening("同源")
	var renamed = _opening("改名")
	for i in 4:
		w.step()
		renamed.step()
		var p = w.history.back()
		var q = renamed.history.back()
		assert(p.surface==q.surface)
		assert(p.tiles[A].harvest==q.tiles[A].harvest and p.tiles[A].people==q.tiles[A].people)
		assert(p.nations.tuomatou.food==q.nations.tuomatou.food)
	print("ENVIRONMENT SITES PASS")
	quit()
