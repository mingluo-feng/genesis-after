extends RefCounted
## 使用人口组的实时五国配置，只有实验快照接收默认技能。
const Population = preload("res://simulation/populations/model.gd")
const Scenarios = preload("res://simulation/populations/scenarios.gd")
const Traits = preload("res://simulation/growth/traits.gd")


static func create(variant: String) -> Dictionary:
	var world := Scenarios.preset_draft(variant)
	if world.is_empty():
		return {"ok":false, "error":"invalid_five_presets"}
	var scenario = JSON.parse_string(FileAccess.get_file_as_string(Scenarios.PRESETS))
	var skills = JSON.parse_string(FileAccess.get_file_as_string("res://simulation/growth/skills.json"))
	world.people_per_point = int(scenario.people_per_point)
	# 试算沿用当前人口构成，能力初值来自正在测试的词条包。
	for country in world.countries.values():
		for stat in Traits.National.LEVELS:
			country.erase(stat)
	return Population.create(Traits.attach(world, skills))
