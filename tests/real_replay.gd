extends "res://tests/real_view.gd"
const Sim = Records.Sim

func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	var prior
	var old = ""
	for i in 2:
		var d = sample_world()
		var main = d.real_view.main
		assert(main!=old)
		old = main
		var w = Sim.new(false)
		var m = Sim.RegionWorld.new()
		Sim.RegionWorld.PartitionMap.prepare(m,"回放"+str(i),d.regions,d.relief.partition,d.generator)
		assert(w.set_world({"regions":m,"genesis":d.genesis}))
		assert(w.configure_templates(w.catalog.initial))
		w.start(m.key)
		var topic = R.layer()
		topic.mode = "own"
		topic.recipe = d.real_view.duplicate(true)
		topic.enabled = false
		var view = W.Layers.defaults()
		view.draws = [topic.duplicate(true)]
		w.creation = {"format":P.FORMAT,"data":{"view_layers":view,"real_view":d.real_view,"mask":false,"strength":50.}}
		w.step()
		var fingerprint = Records.fingerprint(w)
		var original = w.history.duplicate(true)
		var restored = Records.restore(Records.store(w))
		assert(restored and Records.fingerprint(restored)==fingerprint)
		var tools = screen.terrain_tools
		tools.restore_plan(restored.creation.data)
		var atlas = screen.map
		atlas.setup(restored)
		atlas.frame = restored.history[0]
		atlas.refresh_view()
		var r = atlas.chart.reality
		var f = r.field
		var pixels = f.surface.duplicate()
		var zones = f.domains.duplicate()
		assert(f and f!=prior and Array(pixels).max()>90)
		atlas.refresh_view()
		assert(r.field==f and f.surface==pixels and f.domains==zones)
		var year = restored.history.back()
		var draft = year.duplicate(true)
		var tid = m.index.keys().front()
		var row = draft.genesis.objects["tile/"+tid]
		F.A.erase_value(row,main)
		r.present(atlas.chart,draft)
		var p = r.field.ids.find(m.index[tid])
		assert(is_nan(r.field.surface[p]) and r.field.domains[p]==0)
		r.present(atlas.chart,year)
		assert(r.field.surface==pixels)
		r.bind({},d.genesis)
		topic.enabled = true
		r.set_layers([topic])
		r.present(atlas.chart,year)
		assert(r.overlays[0].field.surface==pixels)
		assert(w.history==original and Records.fingerprint(restored)==fingerprint)
		r.bind(d.real_view,d.genesis)
		r.set_layers(view.draws)
		prior = r.field
		if i==1:
			screen._install(restored)
			tools.restore_plan(restored.creation.data)
			tools.edit_view()
			var editor = tools.editor
			editor._tab(4)
			await _shot("topics")
			editor.draft.draws[0].enabled = true
			editor._preview()
			assert(r.overlays[0].active)
			editor._cancel()
			assert(not r.overlays[0].options.enabled)
			assert(not editor.visible and Records.fingerprint(restored)==fingerprint)
	print("REAL REPLAY PASS")
	quit()
