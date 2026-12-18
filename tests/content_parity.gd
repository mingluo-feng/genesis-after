extends "res://tests/workshop.gd"
const L = preload("res://game/world/workshop_library.gd")
const Traits = preload("res://simulation/growth/traits.gd")
const Fixture = preload("res://tests/roster.gd")
const Institutions = preload("res://simulation/countries/country_institutions.gd")
var issues = 0


func _diff(a,b,path):
	if a==null or b==null:
		if a==b: return
	elif a is Dictionary and b is Dictionary:
		for k in a: _diff(a[k],b.get(k),path+"/"+k)
		for k in b:
			if not a.has(k) and not (k in ["field_preferences","national_pen"] and not b[k]): _diff(null,b[k],path+"/"+k)
		return
	elif a is Array and b is Array and a.size()==b.size():
		for i in a.size(): _diff(a[i],b[i],path+"/"+str(i))
		return
	elif typeof(a)==typeof(b) and a==b: return
	elif (a is float or a is int) and (b is float or b is int) and is_equal_approx(a,b): return
	issues += 1
	print("DIFF ",path," ",str(a).left(65)," => ",str(b).left(65))


func _run():
	if DirAccess.dir_exists_absolute(L.ROOT):
		quit(1)
		return
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	assert(not menu.conversion_notice,menu.conversion_notice)
	assert(_select("world","无名之地",true) and await _ready_map())
	Fixture.select_settled(panel)
	var world = panel.prepare_world(panel.frozen_draft())
	assert(world,panel.hint.text)
	assert(_check_effects(world))
	world.step()
	assert(Records.fingerprint(Records.restore(Records.store(world)))==Records.fingerprint(world))
	panel.cancel()
	menu.edit_tile()
	menu.tile_studio.hide()
	var totals = [0,0,0]
	var worlds = L.list_entries("world")
	assert(worlds.size()==5)
	for title in worlds:
		print("WORLD ",title)
		var plan = worlds[title].duplicate(true)
		assert(not panel.presets.world_definition_problem(plan),title)
		var tags = []
		for tile in plan.world_tiles.values(): tags.append_array(tile.params.skills)
		menu._edit(false,menu.open,plan)
		var editor = menu.editor
		for c in plan.bundled.values():
			totals[0] += 1
			if c.id in menu.originals: assert(menu.originals[c.id]==c,c.name)
			for rule in c.country_base["规律"].values():
				if not rule.has("国技"): continue
				var skill = Institutions.resolve(rule)
				assert(skill and skill.get("hook","") in ["","innovation","demand","stock"],c.name)
				if skill.get("when")=="terrain":
					assert(skill.terrain.any(func(t):return t in tags),c.name+" · "+skill.name)
			editor._switch(c.id)
			if c.has("entity_rules"):
				var form = editor.trait_editor.form
				form.set_residents(editor.species_profiles)
				form.read(menu.Packs.Behavior.from_country(c))
				_diff(c.entity_rules,form.draft(),c.name+"/实体")
			if c.id=="niciyuan":
				editor._tab(editor.Step.STORY)
				await _shot("country-review")
			_diff(_expanded(c),_expanded(editor._pack()),c.name)
		var sub = editor.species_editor
		sub.world_mode = true
		for row in plan.world_species.values():
			totals[1] += 1
			var p = row.profile
			for id in p.traits:
				assert(L.Species.resolve(p,id).get("hook","") in ["","abandon"],p.name+" · "+id)
			sub.open(p.duplicate(true),editor.species_profiles)
			_diff(p,sub.draft_profile(),p.name)
		for tile in plan.world_tiles.values():
			totals[2] += 1
			menu.tile_studio._load(0,tile.duplicate(true))
			_diff(tile,menu.tile_studio.draft(),tile.name)
		await process_frame
	assert(totals==[27,39,25],str(totals))
	assert(not issues,str(issues))
	print("CONTENT PARITY PASS ",totals)
	quit()


func _expanded(c):
	var v = c.duplicate(true)
	v.population_mix = L.WorldSpecies.Residents.weights(c)
	v.species_profiles = L.WorldSpecies.Residents.profiles(c)
	v.erase("species")
	v.erase("custom_species")
	return v


# 取正式开局的国家和居民，在独立截面上对照地形、相邻居民和人数。
func _check_effects(world):
	var state = world.local_state.duplicate(true)
	var home = world.capital_site("tuomatou")
	var sea = world.capital_site("leviathan")
	var tower = world.capital_site("chong")
	var hall = world.capital_site("niciyuan")
	var signs = world.capital_site("mingmingming")
	var main = world.races.niciyuan.required_primary
	var swarm = world.races.chong.species
	var sign_id = world.races.mingmingming.species
	assert(state.tiles[hall].people[main]==200 and state.tiles[hall].people.size()==2)
	assert(Traits.project(state,home).national.jury.delta.retreat_reduction_pct>0)
	state.tiles[sea].land.skills = ["marsh"]
	var port = Traits.project(state,sea)
	assert(port.national.pier.delta.work==1 and port.national.chart.delta.study_yield>0)
	state.tiles[sea].land.skills = ["plain"]
	assert(not Traits.project(state,sea).national.pier.active and not Traits.project(state,sea).national.chart.active)
	state.tiles[tower].near = []
	state.tiles[hall].near = []
	var isolated = Traits.project(state,tower)
	assert(isolated.groups[swarm].skills.spread.delta.natural_pct==25 and not isolated.national.fair.active)
	assert(not Traits.project(state,hall).national.frontier.active)
	state.tiles[tower].near = [hall]
	state.tiles[hall].near = [tower]
	assert(Traits.project(state,tower).national.fair.delta.production_pct==15)
	var assembly = Traits.project(state,hall)
	assert(assembly.national.frontier.delta.retreat_reduction_pct>0 and assembly.national.crops.delta.production_pct==10)
	assert(assembly.groups[main].skills.fluid.delta.capacity==1)
	state.tiles[signs].people[sign_id] = 100
	state.tiles[signs].near = [tower]
	state.tiles[tower].near = [signs]
	state.tiles[tower].people[sign_id] = 1
	var group = Traits.project(state,signs).groups[sign_id]
	assert(group.skills.keepers.delta.study_yield==1 and group.skills.nursery.delta.natural_pct==50 and not group.food_need)
	return true
