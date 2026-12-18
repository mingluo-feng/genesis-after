extends "res://tests/workshop.gd"
const Library = preload("res://game/world/workshop_library.gd")
const Upgrade = preload("res://game/world/world_upgrade.gd")
const Packs = Upgrade.Packs


func _old(kind,title,data):
	var folder = Library.ROOT+kind
	assert(DirAccess.make_dir_recursive_absolute(folder)==OK)
	var path = folder+"/"+title.sha256_text()+".json"
	var file = FileAccess.open(path,FileAccess.WRITE)
	assert(file.store_string(JSON.stringify({"version":1,"title":title,"data":data})))
	file.close()
	return path


func _run():
	assert(not FileAccess.file_exists(Packs.ROSTER) and not DirAccess.dir_exists_absolute(Library.ROOT))
	var tile = Upgrade.Tiles.Types.examples().front()
	tile.attributes["魔力"] = 432
	assert(not Library.save("tile",tile.name,tile))
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	var installed_count = Library.list_entries("world").size()
	assert(Library.list_entries("tile")[tile.name].attributes["魔力"]==432)
	var profile = {"name":"白鹿","description":"林下食露","traits":[],"habitat":{"minimums":{"魔力":15}}}
	var file = _old("species","白鹿",profile)
	var country = Packs.builtin("tuomatou").duplicate(true)
	country.id = Packs.new_id()
	country.name = "白鹿国"
	country.species = Packs.Species.key(profile)
	country.custom_species = profile
	var roster = menu.defaults.merged({country.id:country})
	assert(not Packs._write(Packs.ROSTER,Packs.roster_entries(roster)))
	var local = Library.extract("world",panel.defaults,roster)
	local.erase("bundled")
	local.excluded = []
	local.profile = {"name":"故乡","description":"回到那条河边。"}
	var source = _old("world","故乡",local)
	var original = FileAccess.get_sha256(source)
	var map_file = _old("map","星河图",Library.extract("map",panel.defaults,{}))
	var rules_file = _old("rules","星河律",{"resource_mode":"skip"})
	var part = _old("rules","独立资源",{"partial":true,"resource_mode":"skip"})
	var message = Upgrade.convert(menu)
	assert("工坊原野" in message,str(message))
	assert(FileAccess.get_sha256(Library.ROOT+"originals/world/"+original+".json")==original)
	var converted = FileAccess.get_sha256(source)
	assert(converted and converted!=original)
	assert(not FileAccess.file_exists(file) and not FileAccess.file_exists(Packs.ROSTER))
	var ids = {}
	var worlds = Library.list_entries("world",ids)
	assert(worlds.size()==installed_count+2 and worlds.has("无名之地") and ids["故乡"]=="故乡".sha256_text().left(32))
	assert(worlds["故乡"].profile==local.profile and worlds["工坊原野"].profile.description=="")
	assert(not FileAccess.file_exists(map_file) and worlds["工坊原野"].collection.map.has("星河图"))
	assert(FileAccess.file_exists(rules_file) and FileAccess.file_exists(part))
	assert(not worlds["工坊原野"].collection.has("rules"))
	assert(worlds["无名之地"].collection.opening["默认开局"].default)
	for plan in [worlds["故乡"],worlds["工坊原野"]]:
		assert(plan.bundled[country.id].custom_species==JSON.parse_string(JSON.stringify(profile)))
		assert(plan.world_species.size()==10 and not plan.has("excluded"))
		assert(not plan.bundled.has("originium"))
		assert(not panel.presets.world_problem(plan))
	assert(worlds["工坊原野"].world_tiles.has(tile.id))
	assert(not Upgrade.convert(menu) and Library.list_entries("world")==worlds)
	assert(FileAccess.get_sha256(source)==converted)
	var broken = _old("map","残图",{"key":"烂尾"})
	assert("残图" in Upgrade.convert(menu) and FileAccess.file_exists(broken))
	assert(Library.list_entries("world")==worlds)
	assert(DirAccess.remove_absolute(broken)==OK)
	var invalid = _old("species","错稿",{"name":"错稿"})
	assert(Upgrade.convert(menu) and FileAccess.file_exists(invalid))
	assert(Library.list_entries("world")==worlds)
	# 单独升级旧世界时保留已有编号，损坏的编号不能当成缺省值。
	var first = {"version":1,"title":"旧港","data":Library.extract("world",panel.defaults,{}),"id":"损坏"}
	var path = Library.ROOT+"world/"+first.title.sha256_text()+".json"
	assert(not Library._write(path,first))
	var digest = FileAccess.get_sha256(path)
	assert("世界编号无效" in Upgrade.upgrade_worlds(menu))
	assert(FileAccess.get_sha256(path)==digest)
	first.id = "原有编号".sha256_text().left(32)
	assert(not Library._write(path,first))
	assert(not Upgrade.upgrade_worlds(menu))
	var saved = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(saved.version==Library.WORLD_VERSION and saved.id==first.id)
	print("WORLD UPGRADE PASS")
	quit()
