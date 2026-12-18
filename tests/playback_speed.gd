extends "res://tests/workshop.gd"
const Library = preload("res://game/world/workshop_library.gd")


func _run():
	assert(not DirAccess.dir_exists_absolute(Library.ROOT))
	var source = JSON.parse_string(FileAccess.get_file_as_string("res://data/worlds/无名之地.json")).data
	assert(not Library.Openings.unpack(source))
	assert(DirAccess.make_dir_recursive_absolute(Library.ROOT+"world")==OK)
	var before = {}
	for value in [1,2,4,8,16]:
		var title = "旧世界"+str(value)
		var data = source.duplicate(true)
		data.profile.name = title
		data.speed = float(value)
		data.collection = {"trial":{"旧名单":{"roster":[],"spacing":6.0}},"rules":{"无效旧方案":{}}}
		var path = Library.ROOT+"world/"+title.sha256_text()+".json"
		assert(not Library._write(path,{"version":2,"title":title,"data":data,"id":title.sha256_text().left(32)}))
		before[title] = FileAccess.get_file_as_string(path)
	var first = "初版"
	var original = source.duplicate(true)
	original.erase("collection")
	original.profile.name = first
	var first_path = Library.ROOT+"world/"+first.sha256_text()+".json"
	assert(not Library._write(first_path,{"version":1,"title":first,"data":original}))
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	assert(not menu.conversion_notice,menu.conversion_notice)
	var browser = menu.worlds
	assert(browser.worlds[first].collection.opening["默认开局"].default)
	assert(JSON.parse_string(FileAccess.get_file_as_string(first_path)).version==Library.WORLD_VERSION)
	for title in before:
		var path = Library.ROOT+"world/"+title.sha256_text()+".json"
		var expected = JSON.parse_string(before[title])
		var after = JSON.parse_string(FileAccess.get_file_as_string(path))
		assert(after.version==3 and after.id==expected.id and browser.ids[title]==expected.id)
		assert(after.data.collection.keys()==["opening"] and after.data.collection.opening["旧名单"].spacing==6)
		assert(not Library.Openings.RUNTIME_FIELDS.any(func(k):return after.data.has(k)))
		assert(not panel.presets.world_problem(browser.worlds[title]))
		assert(FileAccess.get_file_as_string(Library.ROOT+"originals/world/"+before[title].sha256_text()+".json")==before[title])
	assert(not preload("res://game/world/world_upgrade.gd").upgrade_worlds(menu))
	# 一个坏方案不能阻止其余作品转换，也不能覆盖原稿。
	var broken = JSON.parse_string(before["旧世界1"])
	broken.title = "缺失国家"
	broken.data.collection.trial["旧名单"].roster = ["lost"]
	var path_bad = Library.ROOT+"world/"+broken.title.sha256_text()+".json"
	assert(not Library._write(path_bad,broken))
	var digest = FileAccess.get_sha256(path_bad)
	var restored = Library.ROOT+"world/"+"旧世界1".sha256_text()+".json"
	assert(not Library._write(restored,JSON.parse_string(before["旧世界1"])))
	assert(broken.title in preload("res://game/world/world_upgrade.gd").upgrade_worlds(menu))
	assert(FileAccess.get_sha256(path_bad)==digest and Library.list_entries("world").has("旧世界1"))
	assert(_select("world","旧世界16") and await _ready_map())
	assert(panel.speed.item_count==3 and panel.speed.selected==0 and panel.frozen_draft().speed==1)
	panel.speed.select(2)
	panel.watch.pressed.emit()
	assert(screen.rate==4 and is_equal_approx(screen.timer.wait_time,.25))
	print("PLAYBACK SPEED PASS")
	quit()
