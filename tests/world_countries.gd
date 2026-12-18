extends "res://tests/workshop.gd"
const Packs = preload("res://simulation/countries/civilizations.gd")
const Catalog = preload("res://game/world/world_species.gd")


func _run():
	if FileAccess.file_exists(Packs.ROSTER) or Records.slots():
		push_error("请在隔离目录测试世界国家库")
		quit(1)
		return
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	panel.entry = "create"
	var original = menu.races.duplicate(true)
	var profile = {"name":"朝云","description":"随风而行。","traits":[]}
	var sid = Packs.Species.key(profile)
	var nation = Packs.builtin("tuomatou").duplicate(true)
	nation.id = Packs.new_id()
	nation.name = "山海"
	nation.erase("species")
	nation.population_mix = {"human":2500,sid:7500}
	nation.species_profiles = {sid:profile}
	var world = {"bundled":{nation.id:nation},"roster":[nation.id],"player":nation.id,"manual":true}
	assert(not Catalog.collect(world,world.bundled))
	menu._edit(false,Callable(),world)
	var editor = menu.editor
	assert(editor.roster.has(nation.id) and editor.world_draft==world)
	await _shot("world-countries")
	var local_id = world.world_species.keys().filter(func(id): return world.world_species[id].profile.name=="朝云").front()
	var edited = profile.merged({"name":"暮云"},true)
	assert(not Catalog.put(world,local_id,edited).has("error"))
	var new_sid = Packs.Species.key(edited)
	var human = Packs.Species.key(Packs.Species.builtin("human","人类"))
	assert(world.bundled[nation.id].population_mix=={human:2500,new_sid:7500})
	var conflict = edited.merged({"description":"不同定义"},true)
	assert(Catalog.put(world,"",conflict).has("error"))
	menu.back()
	assert(not FileAccess.file_exists(Packs.ROSTER))
	menu.workshop_button.pressed.emit()
	menu.tools["世界模板"].pressed.emit()
	assert(menu.worlds.template_dialog.visible)
	menu.worlds.starts["铜海机境"].pressed.emit()
	panel.desk.buttons["国家"].pressed.emit()
	assert(editor.visible and editor.world_draft.profile.name=="铜海机境")
	assert(not editor.roster.has(nation.id) and not editor.species_profiles.has(new_sid))
	var original_species_count = editor.world_draft.world_species.size()
	assert(editor._apply_roster({nation.id:nation},nation.id))
	assert(editor.world_draft.world_species.size()==original_species_count+1)
	assert(editor.roster[nation.id].population_mix[sid]==7500)
	assert(menu.races==original and not FileAccess.file_exists(Packs.ROSTER))
	menu.back()
	assert(await _ready_map())
	assert(panel.world_species.size()==original_species_count+1 and panel.candidates.has(nation.id))
	assert(world.bundled[nation.id].population_mix[new_sid]==7500)
	panel.open("create",panel.desk.Templates.create(panel.defaults,""))
	panel.desk.buttons["国家"].pressed.emit()
	editor._request("")
	editor.title.text = "云国"
	editor._tab(editor.Step.SPECIES)
	editor._open_species(true)
	editor.species_editor.species_name.text = "云民"
	editor.species_editor.confirm_button.pressed.emit()
	assert(editor.population_mix.size()==1 and editor.species_profiles.size()==1)
	editor._tab(editor.Step.REVIEW)
	editor._save()
	assert(editor.world_draft.world_species.size()==1 and editor.world_draft.world_species.values()[0].profile.name=="云民")
	print("WORLD COUNTRIES PASS")
	quit()
