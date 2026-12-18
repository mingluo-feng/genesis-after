extends SceneTree
const Scene = preload("res://world.tscn")
const Records = preload("res://game/history/records.gd")
var folder


func _initialize():
	call_deferred("_run")


func _shot(label):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(folder.path_join(label+".png"))==OK)


func _run():
	var args = OS.get_cmdline_user_args()
	folder = args[0] if args.size() else "user://"
	var screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	var settings = screen.menu.settings
	var draft = settings.defaults.merged(settings._preset_plan(0),true)
	draft.bundled = screen.menu.defaults.duplicate(true)
	settings.open("edit",draft)
	preload("res://tests/roster.gd").select_settled(settings)
	while not settings.map_ready: await process_frame
	assert("深海" in settings.map_label.text)
	await _shot("setup")
	var joint = settings.new_world()
	assert(joint and joint.geography.deep.size()==16 and joint.habitat and joint.surface_cycle.entities)
	assert(joint.history[0].entities.types.has("field") and joint.history[0].habitat.conditions.size()==joint.land.size())
	settings.open("edit",draft)
	preload("res://tests/roster.gd").select_settled(settings)
	settings.desk._expand("世界设定",true)
	while not settings.map_ready: await process_frame
	await _shot("defaults")
	settings.desk.buttons["用地与设施"].pressed.emit()
	assert(settings.entity_editor.enabled.button_pressed)
	settings.entity_editor.enabled.button_pressed = false
	settings.entity_editor._apply()
	settings.desk.buttons["环境适应"].pressed.emit()
	assert(settings.habitat_editor.enabled.button_pressed)
	settings.habitat_editor.enabled.button_pressed = false
	settings.habitat_editor._apply()
	var w = settings.new_world()
	assert(w and not w.habitat and not w.surface_cycle.entities and joint.geography.deep == w.geography.deep)
	assert(w.world_setup.has("deep_rules") and not w.world_setup.has("habitat"))
	var restored = Records.restore(Records.store(w))
	assert(restored and not restored.habitat and not restored.surface_cycle.entities)
	settings.open("edit",settings.applied)
	assert(not settings.entity_pack and not settings.habitat_pack)
	settings._fill(settings.defaults)
	assert(settings.entity_pack and settings.habitat_pack)
	settings.hide()
	screen._install(w)
	var ocean = w.geography.deep.keys()[0]
	var center = w.geography.regions[w.geography.index[ocean]].center
	var chart = screen.map.chart
	chart.zoom_at(chart.size/2,2.0)
	screen.map.center(ocean)
	var point = chart.root_map.position+chart.root_map.scale*center
	assert(screen.map.region_at(point)==ocean)
	screen._pick(ocean)
	var panel = screen.game_view.region
	panel.open(true)
	await _shot("deep")
	assert("深海据点" in panel.details.get_parsed_text() and "死亡" in panel.details.get_parsed_text())
	assert("鲛人" in panel.details.get_parsed_text())
	assert(w.take("leviathan"))
	screen._refresh()
	screen._pick(ocean)
	panel.open(true)
	await _shot("hand")
	assert("深海据点" in panel.details.get_parsed_text())
	for i in 10: joint.step()
	restored = Records.restore(Records.store(joint))
	assert(restored and restored.history==joint.history)
	var branch = Records.branch(restored,9)
	branch.step()
	assert(branch.history==joint.history)
	screen._install(joint)
	screen.map.center(ocean)
	screen._pick(ocean)
	panel.open(true)
	await _shot("joint")
	var details = panel.details.get_parsed_text()
	assert("深海据点" in details and "水压" in details and "溶氧" in details)
	print("DEEP UI PASS settings / select / panel / hand / entities + habitat")
	quit()
