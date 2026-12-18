extends SceneTree
const Residents = preload("res://simulation/populations/founding_population.gd")
const Species = Residents.Species
const Habitat = Species.Habitat
const Packs = preload("res://simulation/countries/civilizations.gd")


func _init():
	var table = Habitat.defaults()
	assert(not Habitat.problem(table))
	assert(Packs.SPECIES.size()==8 and not Packs.SPECIES.has("*"))
	var default_row = table.profiles["*"]
	for sid in ["human","dwarf","elf","orc","merfolk","newt","swarm","sign"]:
		var profile = Species.builtin(sid,Packs.SPECIES[sid].name)
		assert(profile.traits==Species.skill_pack.species[sid])
		assert(not Species.problem(profile,Species.key(profile)))
		var resolved = Species.effective(profile)
		assert(resolved==Habitat.effective(table.profiles,sid))
		assert(Habitat.can_live_deep(table.profiles,sid,85)==(sid=="merfolk"))
		assert(resolved.wind==default_row.wind or sid=="sign")
		resolved.heat[0] = 999
		assert(Species.effective(profile).heat[0]!=999)
	assert(Habitat.effective(table.profiles,"human")==default_row)
	assert(Habitat.effective(table.profiles,"dwarf").oxygen[0]==65)
	assert(Habitat.effective(table.profiles,"elf").humidity[0]==47)
	assert(Habitat.effective(table.profiles,"orc").heat[1]==860)
	assert(Habitat.effective(table.profiles,"swarm").heat[0]==450)
	assert(Habitat.effective(table.profiles,"newt").breath=="amphibious")
	assert(Habitat.effective(table.profiles,"sign").breath=="none")
	var old = {"name":"旧族","description":"旧资料","traits":["farming"]}
	var prior = "species_"+JSON.stringify([old.name,old.description,old.traits]).sha256_text().left(24)
	assert(Species.key(old)==prior and Species.effective(old)==default_row)
	var copy = old.duplicate(true)
	copy.habitat = {"deep":false,"pressure_limit":0,"heat":[0,0]}
	var sid = Species.key(copy)
	assert(sid!=prior and not Species.problem(copy,sid))
	var restored = JSON.parse_string(JSON.stringify(copy))
	assert(not Species.problem(restored,sid))
	var roster = {"a":{"custom_species":old,"species":prior},"b":{"population_mix":{"human":5000,sid:5000},"species_profiles":{sid:copy}}}
	var rules = {"format":Habitat.FORMAT,"profiles":{"*":{"deep":true,"pressure_limit":60,"breath":"none"},"dwarf":{"waves":[0,17]}}}
	var rows = Residents.environment(roster,rules).profiles
	assert(Habitat.can_live_deep(rows,prior,60) and not Habitat.can_live_deep(rows,prior,61))
	assert(not Habitat.can_live_deep(rows,sid,1))
	assert(not rows[sid].deep and rows[sid].pressure_limit==0 and rows[sid].heat==[0,0])
	assert(rows.dwarf.waves==[0,17] and rows.dwarf.oxygen==[65.0,100.0])
	rows[sid].heat[1] = 400
	assert(copy.habitat.heat==[0,0] and default_row.pressure_limit==0)
	rules.profiles[sid] = {"deep":true,"pressure_limit":95,"breath":"water"}
	rows = Residents.environment(roster,rules).profiles
	assert(Habitat.can_live_deep(rows,sid,95))
	rows[sid].breath = "air"
	assert(not Habitat.can_live_deep(rows,sid,10))
	rows[sid].breath = "none"
	rows[sid].pressure_limit = 0
	assert(not Habitat.can_live_deep(rows,sid,0))
	for invalid in [{"deep":1},{"pressure_limit":101},{"pressure_limit":-1},{"pressure_limit":0.5},{"pressure_limit":false},{"heat":[2,1]},{"breath":"bad"},{"bogus":true},[]]:
		copy.habitat = invalid
		assert(Species.problem(copy,Species.key(copy)))
	copy.erase("habitat")
	assert(Species.key(copy)==prior)
	print("SPECIES BASE PASS · eight species / overrides / resets / JSON / mixed roster / deep capability")
	quit()
