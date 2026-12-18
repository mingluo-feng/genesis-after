extends "res://tests/workshop.gd"
const Views = preload("res://map/view_library.gd")
const Metrics = Views.Metrics


func _pick_view(tools,title):
	tools.reload_views()
	var i = tools.entries.keys().find(title)
	assert(i>=0)
	tools.picker.select(i)
	tools.picker.item_selected.emit(i)


func _run():
	for item in Views.presets().values(): assert(Views.valid(item))
	var subject = Views.presets()["实体活动"]
	for bad in [{},{"target":"wonder/","mode":"activity"},{"target":"country/","mode":"distribution"},
			{"target":"wonder/tree","mode":"deposits"},{"target":"auto","mode":"invalid"}]:
		assert(not Views.valid(subject.merged({"subject":bad},true)))
	assert(Views.valid(subject.merged({"rows":[Metrics.preset("people")]},true)))
	assert(not Views.valid(subject.merged({"original":true},true)))
	for key in ["nation/unknown","entity/nope","feature/","feature/a/","feature/a/b/c","wonder/..",null,88]:
		assert(not Metrics.valid(Metrics.preset("people").merged({"source":key},true)))
	# 不含地块或地表快照的旧帧也可读取国家和实体。两个国家投放的实体在同一区累加。
	var partial = {"nations":{"a":{"pop":10,"land":["甲","乙"]},"b":{"awaiting":"丙","land":[]}},
		"owners":{"甲":"a","乙":"a","丙":"b"},
		"entity_countries":[{"sites":{"乙":{"strength":2,"energy":500}}},{"sites":{"乙":{"strength":3,"energy":800}}}],
		"wonders":{"instances":{"w1":{"region":"甲","entity":"tree","values":{"树冠":2}},
			"w2":{"region":"甲","entity":"tree","values":{"树冠":5}}}}}
	var sample = Metrics.project(partial,["nation/pop","entity/strength","entity/energy","wonder/tree/树冠","cover"].map(Metrics.preset),null)
	assert(Metrics.nation_values(partial,"nation/pop")=={"a":10})
	assert(sample["nation/pop"]=={"甲":10,"乙":10} and not sample.cover)
	assert(sample["entity/strength"]=={"乙":5} and is_equal_approx(sample["entity/energy"]["乙"],1.3))
	assert(sample["wonder/tree/树冠"]=={"甲":7})
	partial.tiles = {"甲":{"people":{"human":20,"elf":5}},"乙":{"people":{"elf":5}},"丙":{"people":{}}}
	partial.habitat = {"regions":{"甲":{"groups":{"human":{"stress":13}}}}}
	partial.annual = {"transfers":[{"kind":"migration","to":"乙","species":"human","count":3}]}
	var metrics = ["count","share","fitness","incoming"].map(func(x):return Metrics.preset("species/human/"+x))
	var readings = Metrics.project(partial,metrics,null,{"human":"人类"})
	assert(readings["species/human/count"]=={"甲":20,"乙":0,"丙":0})
	assert(readings["species/human/share"]=={"甲":80.0,"乙":0.0})
	assert(readings["species/human/fitness"]=={"甲":87})
	assert(readings["species/human/incoming"]["乙"]==3)
	assert(not Metrics.project(partial,metrics,null,{})["species/human/count"])
	var draft = Views.presets()["农业观察"]
	assert(not draft.has("visibility") and Views.valid(draft))
	for bad in [{"rivers":-1},{"fields":101},{"capitals":55},{"invalid":10},{"feature/":80},{"features":true},[]]:
		assert(not Views.valid(draft.merged({"visibility":bad})))
	assert(not Views.valid(draft.merged({"mask":"yes"},true)))
	draft.rows[1].start = draft.rows[1].end
	assert(not Views.valid(draft))
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	menu.workshop_button.pressed.emit()
	await _shot("workshop")
	await _shot("materials")
	menu.tools["基础地块库"].pressed.emit()
	assert(menu.shelf.visible and menu.shelf.kind=="tile")
	menu.shelf.samples.pressed.emit()
	menu.contents.select("base")
	menu.contents.create.pressed.emit()
	assert(await _ready_map(),panel.hint.text)
	assert(panel.heading.text=="母图编辑器" and panel.entry=="base")
	assert(panel.relief_button.is_visible_in_tree() and not panel.layers.is_visible_in_tree())
	assert(not panel.frozen_draft().roster)
	await _shot("relief")
	panel.cancel()
	assert(not menu.tools.has("皮肤图层") and not panel.visible)
	var title = "水土与聚落"+tag.right(3)
	assert(menu.workshop.visible and not menu.home.visible and not panel.visible)
	menu.back()
	assert(_select("world","无名之地",true))
	assert(await _ready_map())
	preload("res://tests/roster.gd").select_settled(panel)
	assert(panel.frozen_draft().roster)
	panel._open_section(3)
	var tools = panel.layers
	tools.edit_view()
	var dialog = tools.editor
	dialog.controls.rivers.slider.value = 37
	dialog.controls.activity.check.button_pressed = false
	dialog.tabs[2].pressed.emit()
	dialog.marks.mask.button_pressed = false
	assert(not panel.preview.chart.show_nations)
	dialog.marks.mask.button_pressed = true
	dialog.tint.value = 33
	assert(panel.preview.strength==33 and panel.preview.chart.show_nations)
	await _shot("labels")
	dialog.tabs[1].pressed.emit()
	dialog.source.select(5)
	dialog.add.pressed.emit()
	assert(panel.preview.frame.has("surface") and panel.preview.chart.shader.get_shader_parameter("show_tiles"))
	dialog.finish.value = 0
	assert("起止值" in dialog.note.text)
	dialog.finish.value = 50
	dialog.opacity.value = 44
	dialog.layer_name.text = title
	dialog.save_layer.pressed.emit()
	assert("已保存" in dialog.note.text)
	dialog.category.item_selected.emit(0)
	dialog.source.select(2)
	dialog.add.pressed.emit()
	dialog.opacity.value = 85
	dialog.marks.places.button_pressed = true
	dialog.marks.labels.button_pressed = false
	dialog.up.pressed.emit()
	assert(dialog.draft.rows[0].source=="water")
	dialog.view_name.text = title
	dialog.save.pressed.emit()
	assert("已保存" in dialog.note.text,dialog.note.text)
	await _shot("view")
	dialog.apply.pressed.emit()
	assert(not preload("res://game/world/workshop_library.gd").list_entries("view").has(title))
	var saved = tools.local_views.view[title]
	assert(saved.rows.size()==2 and saved.rows[0].opacity==85 and saved.rows[1].end==50)
	assert(not saved.has("style") and saved.places and not saved.labels)
	assert(saved.strength==33)
	assert(Views.signature(saved.visibility)==Views.signature({"rivers":37,"activity":0}))
	var base = preload("res://game/world/works.gd").complete_map(panel.frozen_draft(),panel.sample)
	assert(not base.has("surface") and not base.has("local_views") and not base.has("view_layers"))
	panel.open("edit",panel.frozen_draft())
	assert(await _ready_map())
	panel._open_section(3)
	_pick_view(tools,"国家人口")
	for site in panel.preview.frame.owners:
		var nation = panel.preview.frame.nations[panel.preview.frame.owners[site]]
		assert(panel.preview.chart.ground.columns["nation/pop"][site]==nation.pop)
	_pick_view(tools,title)
	assert(panel.preview.show_places and not panel.preview.labels)
	await _shot("setup")
	panel.watch.pressed.emit()
	panel.open("play",panel.frozen_draft())
	preload("res://tests/roster.gd").select_settled(panel)
	assert(panel.frozen_draft().roster)
	panel.watch.pressed.emit()
	await process_frame
	assert(not menu.visible)
	var hud = screen.game_view
	var live = screen.terrain_tools
	var chart = screen.map.chart
	assert(live.picker.text==title and chart.ground.mode==chart.ground.CUSTOM)
	assert(screen.map.show_places and hud.place_button.button_pressed)
	assert(is_equal_approx(chart.strokes.rivers.self_modulate.a,.37))
	assert(hud.quick_layers.rivers.button_pressed and not hud.country_toggle.button_pressed)
	for i in 2: screen._step()
	var stamp = Records.fingerprint(screen.sim)
	var future = screen.sim.history.duplicate(true)
	hud.layers_button.pressed.emit()
	await _shot("hud")
	live.adjust.pressed.emit()
	assert(screen.timer.paused)
	live.editor.controls.rivers.check.button_pressed = false
	assert(not chart.strokes.rivers.visible and not hud.quick_layers.rivers.button_pressed)
	live.editor.controls.settlements.slider.value = 85
	assert(chart.settlements.visible and chart.shader.get_shader_parameter("show_tiles"))
	live.editor.controls.textures.slider.value = 45
	assert(is_equal_approx(chart.shader.get_shader_parameter("texture_opacity"),.45))
	live.editor.reset_layers.pressed.emit()
	assert(not live.snapshot().has("visibility") and not chart.settlements.visible)
	live.editor.tabs[1].pressed.emit()
	live.editor.remove.pressed.emit()
	live.editor.cancel.pressed.emit()
	assert(not screen.timer.paused and live.picker.text==title)
	assert(chart.ground.rows().size()==2)
	assert(chart.strokes.rivers.visible and not chart.settlements.visible and live.snapshot().visibility==saved.visibility)
	_pick_view(live,"自然景观")
	assert(not chart.show_nations and not chart.shader.get_shader_parameter("show_tiles"))
	assert(not live.snapshot().has("visibility") and chart.strokes.rivers.visible)
	assert(not chart.settlements.visible)
	chart.zoom_at(chart.size/2,2)
	assert(chart.settlements.visible)
	chart.reset()
	# 分区图可以没有河道。临时给绘图节点装入带水系的样图，检查开关只改变可见性。
	var river_map = preload("res://map/geography.gd").new()
	river_map.generate("云海",0,58,60)
	chart.strokes.install(river_map)
	var river_mesh = chart.strokes.rivers.mesh
	assert(river_mesh and chart.strokes.paths and chart.strokes.rivers.visible)
	hud.quick_layers.rivers.button_pressed = false
	assert(not chart.strokes.rivers.visible and chart.strokes.rivers.mesh==river_mesh and chart.strokes.paths)
	_pick_view(live,"水文观察")
	assert(chart.strokes.rivers.visible and chart.strokes.rivers.self_modulate.a==1.)
	assert(chart.strokes.rivers.mesh==river_mesh and chart.strokes.paths)
	chart.strokes.install(chart.world)
	_pick_view(live,"农业观察")
	assert(not chart.strokes.rivers.visible and not chart.settlements.visible)
	assert(chart.shader.get_shader_parameter("show_tiles"))
	hud.close()
	_pick_view(live,"国家人口")
	assert(not hud.quick_layers.features.button_pressed and not chart.show_nations)
	assert(hud.metric_key.visible and hud.metric_label.text=="全国人口",str([hud.metric_key.visible,hud.metric_label.text,screen.frame.owners.size(),screen.frame.nations.size()]))
	for site in screen.frame.owners:
		var nation = screen.frame.nations[screen.frame.owners[site]]
		assert(chart.ground.columns["nation/pop"][site]==nation.pop)
	var site_hover = screen.frame.owners.keys()[0]
	screen._inspect(site_hover)
	assert("全国人口" in hud.hover.text and "无记录" not in hud.hover.text)
	await process_frame
	screen._inspect(site_hover)
	await _shot("country-theme")
	screen._inspect("")
	screen._scrub(0)
	for site in screen.frame.owners:
		assert(chart.ground.columns["nation/pop"][site]==screen.frame.nations[screen.frame.owners[site]].pop)
	assert(chart.ground.last_surface==screen.sim.history[0].surface)
	_pick_view(live,title)
	screen.latest.pressed.emit()
	assert(screen.sim.history==future and Records.fingerprint(screen.sim)==stamp)
	assert(chart.ground.last_surface==screen.frame.surface)
	var routes = {}
	var keys = chart.world.index.keys()
	for i in range(1,mini(keys.size(),9)):
		routes[str(i)] = {"kind":"relation","edge":"补给","from":"tile/"+keys[0],"to":"tile/"+keys[i]}
	var example = {"genesis":{"objects":routes}}
	var layer = {"enabled":true,"edge":"补给","color":"ff9590","opacity":100,"blend":"screen"}
	assert(Views.Settings.valid_relation(layer))
	assert(not Views.Settings.valid_relation(layer.merged({"blend":"bad"},true)))
	var samples = []
	for mode in ["screen","multiply"]:
		layer.blend = mode
		chart._project_relations(example,[layer])
		assert(chart.relations.get_child_count()==1)
		await _shot("links-"+mode)
		if DisplayServer.get_name()!="headless": samples.append(root.get_texture().get_image().get_data())
	if samples: assert(samples[0]!=samples[1])
	layer.enabled = false
	chart._project_relations(example,[layer])
	assert(not chart.relations.get_child_count() and Records.fingerprint(screen.sim)==stamp)
	var layered = Views.presets()["农业观察"]
	layer.enabled = true
	layered.rows[0].opacity = 45
	layered.labels = true
	layered.places = true
	layered.relations = [layer]
	layered.lettering = {"enabled":true,"opacity":80,"blend":"screen"}
	layered.stack = "RMLM"
	assert(Views.valid(layered))
	assert(not Views.valid(layered.merged({"stack":"RML"},true)))
	live.apply_view(layered)
	assert(live.snapshot().stack==layered.stack)
	chart._project_relations(example,[layer])
	assert(chart.relations.get_child_count()==2 and chart.above_names.get_child_count()==1)
	await _shot("stacked")
	var layered_image = root.get_texture().get_image() if DisplayServer.get_name()!="headless" else null
	layered.stack = "MMLR"
	live.apply_view(layered)
	chart._project_relations(example,[layer])
	assert(not chart.relations.get_child_count() and chart.above_names.get_child_count()==1)
	await _shot("reordered")
	if layered_image: assert(layered_image.get_data()!=root.get_texture().get_image().get_data())
	assert(screen.sim.history==future and Records.fingerprint(screen.sim)==stamp)
	print("MAP VIEWS PASS")
	quit()
