extends "res://tests/workshop.gd"
## 不同世界允许各自保存同号的私有属性。导入不写入其他库。
const W = preload("res://game/world/works.gd")
const L = W.L
const P = W.K.Pack
const T = preload("res://game/ui/work_transfer.gd")
const Package = preload("res://game/world/world_package.gd")


func _personal():
	var result = {}
	for kind in L.SHARED:
		if kind=="world": continue
		var folder = L.ROOT+kind
		if not DirAccess.dir_exists_absolute(folder): continue
		for file in DirAccess.get_files_at(folder):
			result[kind+"/"+file] = FileAccess.get_sha256(folder.path_join(file))
	return result


func _run():
	if DirAccess.dir_exists_absolute(L.ROOT) or Records.slots():
		push_error("请使用空白隔离目录")
		quit(1)
		return
	# 模拟上一批演示已经安装，玩家删除了旧种族，并自己创作了一件同名作品。
	var local_profile = {"name":"我的月精灵","description":"自编","traits":[]}
	assert(not L.save("people","月精灵",local_profile))
	assert(not L.write_text(preload("res://game/world/workshop_samples.gd").MARKER,""))
	# 既有工坊中允许保留不同名的同一份定义、同名的自创作品。
	var catalog = W.facilities(W.S.EntityCatalog.defaults())
	assert(not L.save("facility","我的农田",catalog.front()))
	var own = catalog.front().duplicate(true)
	own.definitions.front().pace = 16.0
	assert(not L.save("facility","牧场",own))
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	assert(not menu.conversion_notice,menu.conversion_notice)
	var people = L.list_entries("people")
	assert(people["月精灵"]==local_profile and not people.has("人类") and people.has("集群智械"))
	assert(L.list_entries("tile").has("微光原"))
	var installed = L.list_entries("facility")
	assert(installed.size()==8 and not installed.has("农田"))
	assert(installed["我的农田"]==catalog.front() and installed["牧场"]==own)
	assert(not L.list_entries("nation").has("托码头"))
	assert(L.list_entries("nation").size()==20)
	var before = _personal()
	var draft = preload("res://game/world/world_templates.gd").create(panel.defaults,"")
	draft.profile = {"name":"访客世界","description":"封闭世界包"}
	var person = {"name":"访客族","traits":[],"description":"只在本世界使用"}
	assert(not L.WorldSpecies.put(draft,"",person).has("error"))
	var tile = W.G.Types.natural().front()
	tile.name = "访客林"
	tile.id = W.G.Types.identity(tile.name)
	draft.world_tiles = {tile.id:tile}
	var p = P.blank()
	var id = W.K.A.define(p.defs,{"name":"包内光照","type":"int","base":null})
	var key = "species/"+L.Species.key(person)
	p.objects[key] = {"kind":"species","initial":{id:83}}
	draft.genesis = p
	panel.open("create",draft)
	var issue = Package.export_world("user://guest.world",panel)
	assert(not issue,str(issue))
	panel.cancel()
	menu.open_workshop()
	var shelf = menu.shelf
	shelf.open("世界库")
	shelf.transfer.choose("world")
	shelf.transfer.hide()
	shelf.transfer._selected("user://guest.world")
	assert(panel.transfer.confirm.visible,shelf.note.text)
	await _shot("sealed-import")
	panel.transfer.confirm.hide()
	panel.transfer.apply()
	menu.worlds.name_dialog.hide()
	menu.worlds._save_copy()
	assert(shelf.works.has("访客世界"),menu.worlds.name_error.text)
	var original = shelf.works["访客世界"].duplicate(true)
	assert(original.genesis.objects[key].initial[id]==83)
	var other = original.duplicate(true)
	other.genesis.defs[id].base = 7
	var batch = T.encode("world",{"同号异义的另一世界":other})
	shelf.transfer.read_pack("world",batch)
	assert(shelf.works.has("同号异义的另一世界"),shelf.note.text)
	assert(not preload("res://game/world/world_install.gd").install(menu))
	assert(_personal()==before)
	var local = P.blank()
	local.defs[id] = {"name":"本地光照","type":"int","base":100}
	assert(not shelf.transfer.inspect("trait_pack",T.encode("trait_pack",{"独立灯":local})))
	shelf.close()
	shelf.open("通用特性库")
	# 此工坊只有地块特性，需先切回通用特性再检查属性引用。
	var tab = shelf.categories["通用特性库"].keys().find("trait_pack")
	shelf.subtype.select(tab)
	shelf._kind(tab)
	assert(shelf.kind=="trait_pack" and shelf._parse().has("units"))
	shelf._manage()
	var list = shelf.manager.library
	for i in list.item_count: assert(list.get_item_metadata(i)[0]!=id)
	shelf.manager.hide()
	shelf.close()
	shelf.open("世界库")
	shelf._locate("访客世界")
	shelf.extract.pressed.emit()
	var window = shelf.collection
	assert(window.visible)
	var pos = window.entries.find_custom(func(e):return e.kind=="people" and e.label=="访客族")
	assert(pos>=0)
	window.select(pos)
	await _shot("extract-only")
	window.hide()
	assert(_personal()==before)
	shelf.extract.pressed.emit()
	window.select(pos)
	window.save_copy()
	var saved = L.list_entries("people")["访客族"]
	assert(saved.genesis.objects[key].initial[id]==83)
	assert(not L.list_entries("tile").has("访客林") and _personal().size()==before.size()+1)
	assert(L.list_entries("world")["访客世界"]==original)
	window.select(window.entries.find_custom(func(e):return e.kind=="tile" and e.label=="访客林"))
	window.save_copy()
	var saved_tile = L.list_entries("tile")["访客林"]
	assert(saved_tile==original.world_tiles[tile.id])
	assert(_personal().size()==before.size()+2)
	assert(not L.delete_work("tile","访客林",saved_tile))
	window.hide()
	assert(not L.delete_work("people","访客族",saved))
	assert(_personal()==before)
	print("WORLD ISOLATION PASS")
	quit()
