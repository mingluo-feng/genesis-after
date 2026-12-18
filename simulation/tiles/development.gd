extends RefCounted
## 基础地形不变。工程与地力随地块保留，施工、收获只在年末改变下一年状态。

const INITIAL = {"cleared":0, "road":0, "soil":100, "field_age":0, "road_age":0}
const DEFAULTS = {"clear_limit":0, "road_limit":0, "wear":0, "rest":0,
	"field_years":0, "road_years":0, "care_gain":0}
const JOBS = {"clear":0, "road":0, "keep_field":0, "keep_road":0, "care":0}
const REPAIR = 3
const COST = {"workers":1,"materials":0}


static func _valid(table, fields: Dictionary) -> bool:
	if not table is Dictionary:
		return false
	for key in fields:
		var n = table.get(key, fields[key])
		if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(n) or n < 0 or n != int(n):
			return false
	return true


static func problem(tile: Dictionary, project, population: int) -> String:
	if not _valid(tile, {"materials":0}):
		return "物料库存必须是非负整数"
	if not project is Dictionary:
		return "工程计划必须为字典"
	if not tile.get("land", {}).has("development"):
		if tile.has("land_state") or project != {}:
			return "需要先设置 land.development"
		return ""
	var rules = tile.land.development
	var saved = tile.get("land_state", {})
	if not _valid(rules, DEFAULTS) or not _valid(saved, INITIAL):
		return "土地开发参数和现状必须是非负整数"
	if not _valid(rules, {"food_unit":1}) or rules.get("food_unit",1) < 1 or not _valid(saved, {"wear_left":0}) or saved.get("wear_left",0) >= rules.get("food_unit",1):
		return "地力耗损的粮食单位或余数无效"
	var costs = rules.get("costs", {})
	if not costs is Dictionary:
		return "工程成本必须为字典"
	for job in costs:
		var price = costs[job]
		if job not in JOBS or not _valid(price, COST) or price.get("workers",1) < 1:
			return "工程 %s 的人数或用料无效" % str(job)
		for key in price:
			if key not in COST:
				return "未知成本 %s" % str(key)
	if saved.get("soil", 100) > 100 or saved.get("cleared", 0) > rules.get("clear_limit", 0) or saved.get("road", 0) > rules.get("road_limit", 0):
		return "地力或工程超过地块上限"
	for pair in [["field_age","field_years","cleared"], ["road_age","road_years","road"]]:
		var age = saved.get(pair[0],0)
		if age > 0 and (age >= rules.get(pair[1],0) or saved.get(pair[2],0) == 0):
			return "失修年数与现有等级或损耗周期不符"
	if project.has("priority"):
		if project.size() != 1 or project.priority not in ["road","farm"]:
			return "选定养地或道路优先时无需另派人手"
		return ""
	if not _valid(project, JOBS) or not project.get("fallow", false) is bool:
		return "工程人数必须是非负整数"
	var workers = 0
	for key in project:
		if key == "fallow":
			continue
		if key not in JOBS:
			return "未知工程 %s" % str(key)
		workers += int(project[key])
	if workers > population:
		return "工程人数超过当地居民"
	if project.get("care", 0) > 0 and rules.get("care_gain", 0) == 0:
		return "施肥前需配置 care_gain"
	return ""


static func _automatic(priority: String, before: Dictionary, rules: Dictionary, stock: int, population: int) -> Dictionary:
	# 每年只安排一项。养地足够时修路，路况良好时养地。
	var job = ""
	if rules.road_years > 0 and before.road > 0 and before.road_age >= mini(REPAIR, rules.road_years) - 1:
		job = "keep_road"
	elif before.road < rules.road_limit:
		job = "road"
	var farm = "care" if rules.care_gain > 0 and before.soil < 100 else ""
	var choices = [farm,job] if priority == "farm" else [job,farm]
	var first = {}
	for key in choices:
		if key == "":
			continue
		var price = rules.get("costs", {}).get(key, {})
		var crew = int(price.get("workers", 1))
		if first.is_empty():
			first[key] = crew
		if crew <= population and price.get("materials", 0) <= stock:
			return {key:crew}
	# 两项都做不了时，保留第一选择，便于结算解释停工原因。
	return first


static func begin(tile: Dictionary, project: Dictionary, population: int, construction=0) -> Dictionary:
	if not tile.get("land", {}).has("development"):
		return {}
	var before = tile.get("land_state", {}).duplicate(true)
	before.merge(INITIAL)
	for key in INITIAL:
		before[key] = int(before[key])
	var rules = tile.land.development.duplicate(true)
	rules.merge(DEFAULTS)
	for key in DEFAULTS:
		rules[key] = int(rules[key])
	# JSON 回读后工程数值可能是浮点数，事件中的成本与指派统一用整数。
	for price in rules.get("costs", {}).values():
		for key in price:
			price[key] = int(price[key])
	if construction:
		for job in ["clear","road"]:
			var price = rules.get_or_add("costs",{}).get_or_add(job,{})
			var crew = price.get("workers",1)
			price.workers = crew + roundi(crew*construction/100.0)
	var assigned = project.duplicate()
	for key in assigned:
		if key in JOBS:
			assigned[key] = int(assigned[key])
	var stock = int(tile.get("materials", 0))
	var order = _automatic(project.priority, before, rules, stock, population) if project.has("priority") else project
	if tile.get("inundated",false): order = {}
	var jobs = {}
	var spent = 0
	var workers = 0
	var limits = {"clear":rules.clear_limit - before.cleared, "road":rules.road_limit - before.road,
		"keep_field":_keepers(population, before.cleared, before.field_age, rules.field_years),
		"keep_road":_keepers(population, before.road, before.road_age, rules.road_years), "care":population}
	# 旧指令中的人数仍是预算。按固定顺序结算完整工班，余下人员回去生产。
	for key in ["keep_road","keep_field","care","road","clear"]:
		var requested = int(order.get(key, 0))
		if requested == 0:
			continue
		var price = rules.get("costs", {}).get(key, {})
		var crew = int(price.get("workers", 1))
		var cost = int(price.get("materials", 0))
		@warning_ignore("integer_division")
		var count = mini(limits[key], mini(requested, population - workers) / crew)
		var blocked = ""
		if requested < crew or population - workers < crew:
			blocked = "labor"
		elif count == 0:
			blocked = "limit"
		elif cost > 0 and count * cost > stock - spent:
			@warning_ignore("integer_division")
			count = (stock - spent) / cost
			blocked = "materials"
		workers += count * crew
		spent += count * cost
		jobs[key] = {"units":count,"workers":count * crew,"materials":count * cost,"blocked":blocked}
	var fallow = project.get("fallow", false)
	var plan = {"before":before, "rules":rules, "assigned":assigned,
		"jobs":jobs,"materials_used":spent,
		"fallow":fallow, "workers":workers, "farmers":0 if fallow else population - workers,
		"population":population}
	for key in JOBS:
		plan[key] = jobs.get(key, {}).get("units", 0)
	return plan


# 工业、成长和已有地块工程先分配。只有可完整施工的设施才扣人手和材料。
static func facilities(tile, plan, orders):
	plan.facilities = orders.duplicate(true)
	for id in plan.facilities:
		var job = plan.facilities[id]
		job.paid = job.workers <= plan.farmers and job.materials <= tile.get("materials",0)-plan.materials_used
		job.owner = tile.owner
		if job.paid:
			plan.workers += int(job.workers)
			plan.farmers -= int(job.workers)
			plan.materials_used += int(job.materials)


# 一人每年最多消除三年失修，含当年。空地不能预存养护，已经损失的等级要重建。
static func _keepers(assigned: int, level: int, age: int, period: int) -> int:
	if level == 0 or period == 0:
		return 0
	@warning_ignore("integer_division")
	return mini(assigned, (age + REPAIR) / REPAIR)


static func _decay(level: int, age: int, period: int, keepers: int, cultivated: bool) -> Dictionary:
	if period == 0 or level == 0:
		return {"lost":0, "age":0}
	# 实际收获也能抑制杂草，通车本身不等于修路。
	var pending = maxi(0, age + (-1 if cultivated else 1) - keepers * REPAIR)
	if pending >= period:
		return {"lost":1, "age":0}
	return {"lost":0, "age":pending}


static func finish(tile: Dictionary, plan: Dictionary, harvest: int):
	if plan.is_empty():
		return
	var after = plan.before.duplicate(true)
	var field = _decay(after.cleared, after.field_age, plan.rules.field_years, plan.keep_field, harvest > 0)
	var road = _decay(after.road, after.road_age, plan.rules.road_years, plan.keep_road, false)
	plan.field_lost = field.lost
	plan.road_lost = road.lost
	after.field_age = field.age
	after.road_age = road.age
	after.cleared += plan.clear - field.lost
	after.road += plan.road - road.lost
	var unit = int(plan.rules.get("food_unit",1))
	var wear = harvest * plan.rules.wear + int(after.get("wear_left",0))
	@warning_ignore("integer_division")
	plan.depletion = mini(after.soil, wear / unit)
	if unit > 1:
		after.wear_left = wear % unit
	after.soil -= plan.depletion
	plan.natural_gain = mini(100 - after.soil, plan.rules.rest) if harvest == 0 else 0
	if harvest > 0 and plan.rules.get("renew",false):
		# 有耕作时仅恢复一部分，地力损失越大，恢复量越接近当地休耕速度。
		@warning_ignore("integer_division")
		plan.natural_gain = mini(plan.rules.rest,(100 - after.soil) * (1 + plan.rules.rest) / 16)
	after.soil += plan.natural_gain
	plan.care_gain = mini(100 - after.soil, plan.care * plan.rules.care_gain)
	after.soil += plan.care_gain
	plan.soil_delta = after.soil - plan.before.soil
	if tile.get("inundated",false):
		plan.road_lost += after.road
		plan.field_lost += after.cleared
		after.merge({"road":0,"road_age":0,"cleared":0,"field_age":0},true)
	plan.after = after.duplicate(true)
	tile.land_state = after
