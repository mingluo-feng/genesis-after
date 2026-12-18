extends "res://tests/home_navigation.gd"
## 从空工坊打开内置素材，另存后用实际读回的地块演化三地。
const Samples = preload("res://game/world/material_samples.gd")
const Library = preload("res://game/world/workshop_library.gd")
const Sim = Records.Sim
const Surface = Sim.SurfaceCycle.SurfaceWorld


func _find_sample(lib,title):
	lib.filter.text = title
	lib.filter.text_changed.emit(title)
	assert(lib.list.item_count and lib.list.get_item_metadata(0).part=="sample",title)
	await _click(lib.action)


func _run():
	if DirAccess.dir_exists_absolute(Library.ROOT) or Records.slots():
		push_error("请在空白隔离目录运行")
		quit(1)
		return
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	await _click(menu.workshop_button)
	await _click(menu.tools["基础地块库"])
	assert(menu.shelf.visible and menu.shelf.kind=="tile")
	menu.shelf.samples.pressed.emit()
	var lib = menu.contents
	var original = Library.list_entries("tile")
	var worlds = Library.list_entries("world")
	assert(not Library.list_entries("base") and not Library.list_entries("surface_feature"))
	assert(lib.list.item_count==original.size()+3 and lib.texture.texture)
	await _shot("samples-all")
	await _click(lib.samples_only)
	var expected = {"tile":3,"surface_feature":5,"base":4}
	for kind in expected:
		lib.open(kind)
		await _click(lib.samples_only)
		await _click(lib.sections[kind])
		assert(lib.list.item_count==expected[kind],kind+str(lib.list.item_count))
		assert(lib.heading.text and lib.detail.get_parsed_text())
		await _shot("samples-"+kind)
	lib.open("tile")
	assert(Library.list_entries("tile")==original)
	for title in Samples.VEGETATION:
		lib.select("tile")
		await _find_sample(lib,title)
		var studio = menu.tile_studio
		assert(studio.current==0 and studio.draft().name==title and studio.features.visible)
		assert(studio._test(),studio.report.text)
		if title=="湿林": await _shot("wet-forest")
		if title=="湿林":
			studio._save()
			assert(lib.visible and Library.list_entries("tile").has(title),studio.notice.text)
		else:
			menu.back()
			assert(lib.visible)
	var wet = Library.list_entries("tile")["湿林"]
	await _click(lib.collect)
	assert("已收录「草原、裸地」" in lib.note.text and "已保留同名作品「湿林」" in lib.note.text,lib.note.text)
	var saved = Library.list_entries("tile")
	assert(saved["湿林"]==wet)
	await _click(lib.collect)
	assert("已收录" not in lib.note.text and Library.list_entries("tile")==saved)
	assert(saved.size()==original.size()+3)
	await _find_sample(lib,"湿林")
	var studio = menu.tile_studio
	studio._save()
	assert(studio.visible and "同名" in studio.notice.text and Library.list_entries("tile")==saved,studio.notice.text)
	menu.back()
	assert(lib.visible)
	_trial(saved)
	lib.open("surface_feature")
	await _find_sample(lib,"草原初值")
	assert(studio.features.visible and Samples.Features.initial(studio.draft())["初始草被"]==750)
	menu.back()
	studio.discard.hide()
	studio.discard.confirmed.emit()
	menu.back()
	lib.open("base")
	await _find_sample(lib,"重峦")
	assert(await _ready_map() and panel.entry=="base" and panel.key_field.text=="重峦" and panel.region_count.value==200)
	panel.watch.pressed.emit()
	panel.presets.name_field.text = "重峦"
	panel.presets.dialog.hide()
	panel.presets.dialog.confirmed.emit()
	assert(Library.list_entries("space").has("重峦"),panel.hint.text)
	menu.back()
	assert(Library.list_entries("world")==worlds and not Library.list_entries("surface_feature"))
	print("MATERIAL SAMPLES PASS")
	quit()


func _trial(saved):
	var map = Sim.RegionWorld.new()
	var rules = Sim.RegionWorld.PartitionMap.P.preset("规则方格")
	rules.overrides = {"1-2":true,"2-3":true,"1-3":false}
	var biomes = {"types":{},"sites":{}}
	for title in ["湿林","草原","裸地"]:
		var tile = saved[title]
		biomes.types[tile.id] = tile
		biomes.sites["区%03d" % (biomes.sites.size()+1)] = tile.id
	Sim.RegionWorld.PartitionMap.build(map,"林草",3,rules,biomes)
	assert(not map.shape_error,map.shape_error)
	var pack = Surface.Native.build(map,true)
	var model = Surface.new(pack,map)
	var before = model.current
	var after = model.trial(before)
	assert(before.state["区001"]["树量"]>0 and before.state["区002"]["树量"]==0 and before.state["区003"]["草量"]==0)
	assert(after.state["区002"]["树量"]>0 and after.state["区003"]["树量"]==0 and after.state["区003"]["草量"]>0)
