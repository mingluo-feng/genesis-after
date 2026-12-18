extends RefCounted
## 一次调用只处理本年。以传入的人口截面预测需求与能力，人口、粮食只读。

const Traits = preload("traits.gd")
const Narrative = preload("narrative.gd")
const PORT_VERSION := 1
const Originals = preload("originals.gd")
const LIMIT := 10
const BANK := 3
const EXPERIENCE := 6
const ACTIONS := ["rule", "tech", "culture", "housing", "study"]
const JOBS := {"rule":"survey", "tech":"study", "culture":"festival", "housing":"construction"}


static func _ids(table: Dictionary) -> Array:
	var ids := table.keys()
	ids.sort()
	return ids


static func _fail(state: Dictionary, reason: String) -> Dictionary:
	return {"ok":false, "state":state.duplicate(true), "events":[], "error":reason}


static func _level(value,cap=LIMIT) -> bool:
	return (value is float or value is int) and value >= 0 and value <= cap and value == int(value)


static func _population(tile: Dictionary) -> int:
	var count := 0
	for n in tile.people.values():
		count += int(n)
	return count


static func _living(state: Dictionary, cid: String) -> bool:
	if state.countries[cid].has("fallen_year"):
		return false
	for tile in state.tiles.values():
		if tile.get("owner") == cid and _population(tile) > 0:
			return true
	return false


# 种族点是建局配置。缺省空表表示未指定，绝不从国策、经验或身份写回。
static func _species_skills(state: Dictionary) -> Dictionary:
	var fixed := {}
	for sid in _ids(state.species):
		var group: Dictionary = state.species[sid]
		if group.has("growth_skills"):
			fixed[sid] = Traits.species_skills(group).duplicate(true)
		else:
			fixed[sid] = group.get("growth_skill", {}).duplicate(true)
	return fixed


static func _check(state: Dictionary, options: Dictionary) -> String:
	for table in ["countries","species","tiles"]:
		if not state.get(table) is Dictionary:
			return "missing_table"
	var scale = state.get("people_per_point",1)
	if not (scale is int or scale is float) or scale < 1 or scale != int(scale):
		return "invalid_population_scale"
	var year = state.get("year")
	if not (year is int or year is float) or year < 0 or year != int(year):
		return "invalid_year"
	for key in options:
		if key not in ["mode", "player", "orders","facts"]:
			return "unknown_option"
	if not options.get("facts",[]) is Array:
		return "invalid_facts"
	if options.has("orders") and not options.orders is Array:
		return "invalid_orders"
	if options.has("player") and not state.countries.has(options.player):
		return "unknown_player"
	if state.has("growth") and (not state.growth is Dictionary or not state.growth.has_all(
			["mode", "start", "year", "accounts", "pending", "fixed"])):
		return "invalid_growth"
	var old: Dictionary = state.get("growth", {})
	var mode = options.get("mode", old.get("mode", "points"))
	if mode not in ["points", "activity"] or (old.has("mode") and mode != old.mode):
		return "invalid_mode"
	if old.has("year") and state.year != old.year + 1:
		return "duplicate_or_skipped_year"
	for sid in state.species:
		if not Traits.valid_species(state.species[sid], sid):
			return "invalid_species_skills"
	if old.has("fixed") and JSON.parse_string(JSON.stringify(old.fixed)) != JSON.parse_string(JSON.stringify(_species_skills(state))):
		return "species_skills_changed"
	for cid in state.countries:
		var nation: Dictionary = state.countries[cid]
		if not Traits.National.valid(nation):
			return "invalid_country_profile"
		for item in Traits.National.skills(nation):
			if not Traits.allowed(item, cid):
				return "invalid_country_owner"
		for stat in JOBS:
			if not _level(nation.get(stat, 0),state.get("growth",{}).get("caps",{}).get(stat,LIMIT)):
				return "invalid_country_skill"
	for tile in state.tiles.values():
		if not tile is Dictionary or not tile.get("people") is Dictionary:
			return "invalid_site"
		if tile.get("owner") not in [null, ""] and not state.countries.has(tile.owner):
			return "invalid_site"
		for sid in tile.people:
			if not state.species.has(sid):
				return "unknown_species"
			var n = tile.people[sid]
			if not (n is int or n is float) or n < 0 or n != int(n):
				return "invalid_population"
			if tile.get("mix", {}).has(sid):
				var total := 0
				for part in tile.mix[sid].values():
					if not (part is int or part is float) or part < 0 or part != int(part):
						return "invalid_mix"
					total += int(part)
				if total != n:
					return "invalid_mix"
	return ""


static func _note(result: Dictionary, kind: String, cid: String, tiles: Array, data: Dictionary) -> String:
	var year := int(result.state.year)
	var id := "growth/%d/%d" % [year, result.events.size() + 1]
	result.events.append({"id":id, "kind":kind, "year":year, "countries":[cid],
		"tiles":tiles, "data":data.duplicate(true)})
	result.reports[cid].events.append(id)
	return id


# 每次只读当前生效的属性。出生名额是预测，交由地块结算决定实际出生和消耗。
static func _effects(state: Dictionary, cid: String) -> Dictionary:
	var local := {}
	for tid in _ids(state.tiles):
		if state.tiles[tid].get("owner") == cid:
			local[tid] = Traits.project(state, tid)
	return {"tiles":local}


# 正式游戏在行动前展示同一笔预算，年末 prepare 复用它，不能再发一次。
static func issue(state: Dictionary, cid: String, grant=1, bank=BANK) -> Dictionary:
	if not state.has("growth"):
		state.growth = {"mode":"points","start":int(state.year),"year":int(state.year)-1,
			"accounts":{},"pending":[],"fixed":_species_skills(state)}
	var growth = state.growth
	var nation = state.countries[cid]
	var account = growth.accounts.get_or_add(cid,{"points":0,"xp":{},"research":0})
	if account.get("budget",{}).get("year") == state.year:
		return account.budget
	var prior := int(account.points)
	if growth.mode == "points":
		account.points = mini(bank, prior + grant)
	var basic := int(account.points) - prior
	var extra := {}
	var skills := Originals.by_hook(nation)
	if growth.mode == "points" and skills.has("innovation"):
		account.issued = int(account.get("issued",0)) + basic
		extra = Originals.innovation(account, skills.innovation, bank)
	account.budget = {"year":state.year,"prior":prior,"basic":basic,"extra":extra,"total":account.points-prior}
	if bank!=BANK: account.budget.cap = bank
	return account.budget


static func _open_year(result: Dictionary) -> void:
	var state: Dictionary = result.state
	var growth: Dictionary = state.growth
	for cid in _ids(state.countries):
		var nation: Dictionary = state.countries[cid]
		for stat in JOBS:
			if not nation.has(stat):
				nation[stat] = 0
		if not growth.accounts.has(cid):
			growth.accounts[cid] = {"points":0, "xp":{}, "research":0}
		var account: Dictionary = growth.accounts[cid]
		var alive := _living(state, cid)
		result.reports[cid] = {"events":[], "active":alive, "ap":nation.get("ap")}
		if not alive:
			continue
		for gain in growth.pending:
			if gain.country != cid:
				continue
			var before := _effects(state, cid)
			nation[gain.stat] = gain.to
			var after := _effects(state, cid)
			_note(result, "growth_effect", cid, after.tiles.keys(), {
				"source":gain.source, "stat":gain.stat, "from":gain.from, "to":gain.to,
				"before":before, "after":after})
		var effects := _effects(state, cid)
		result.reports[cid].effects = effects
		for tid in effects.tiles:
			result.work_left[tid] = effects.tiles[tid].work
		var budget = issue(state,cid)
		var prior = budget.prior
		var basic = budget.basic
		var extra = budget.extra
		_note(result, "growth_budget", cid, effects.tiles.keys(), {
			"mode":growth.mode, "points_before":prior, "issued":basic, "innovation":extra,
			"available":account.points,
			"effects":effects, "ap":nation.get("ap")})
	growth.pending = []


static func _default_orders(state: Dictionary, work: Dictionary) -> Array:
	# 公共样例的固定政策。先科研，首年额外试一次托码头治理。
	var orders := []
	for cid in _ids(state.countries):
		if not _living(state, cid):
			continue
		for tid in _ids(state.tiles):
			var tile: Dictionary = state.tiles[tid]
			if tile.get("owner") == cid and work.get(tid,0) > 0:
				orders.append({"country":cid, "tile":tid, "action":"study"})
				if state.year == state.growth.start and state.countries[cid].rule < LIMIT:
					if _population(tile) >= 8 * state.get("people_per_point",1) and (state.growth.mode == "points" or work[tid] > 1):
						orders.append({"country":cid, "tile":tid, "action":"rule"})
				break
	return orders


static func _order(result: Dictionary, order, player) -> String:
	if not order is Dictionary or order.size() != 3 or order.get("action") not in ACTIONS:
		return "invalid_action"
	var cid = order.get("country")
	var tid = order.get("tile")
	var action: String = order.action
	var state: Dictionary = result.state
	if not result.reports.has(cid) or not result.reports[cid].active:
		return "inactive_country"
	if not state.tiles.has(tid) or state.tiles[tid].get("owner") != cid or _population(state.tiles[tid]) == 0:
		return "invalid_site"
	var growth: Dictionary = state.growth
	var account: Dictionary = growth.accounts[cid]
	var activity: bool = growth.mode == "activity"
	if activity and action == "tech":
		return "study_required"
	var study := action == "study"
	var stat := "tech" if study else action
	var level := int(state.countries[cid][stat])
	for gain in growth.pending:
		if gain.country == cid and gain.stat == stat:
			level += 1
	var cap = growth.get("caps",{}).get(stat,LIMIT)
	if not study and level >= cap:
		return "at_limit"
	var job := study or activity
	var price = int(growth.get("prices",{}).get(stat,1))
	if job:
		if not result.jobs.has(tid):
			result.jobs[tid] = []
		if action in result.jobs[tid]:
			return "repeated_job"
		result.jobs[tid].append(action)
		if result.work_left[tid] <= 0:
			return "no_work"
		result.work_left[tid] -= 1
	else:
		if account.points < price:
			return "no_points"
		account.points -= price

	var site: Dictionary = result.tiles[tid]
	var research := int(site.study_yield) if study else 0
	account.research += research
	var xp := int(account.xp.get(stat, 0))
	var earned := 0
	var up := not job
	if activity and level < LIMIT:
		earned = mini(EXPERIENCE, ceili(float(site.people) / site.people_per_point) + int(site.experience_bonus))
		up = xp + earned >= EXPERIENCE
		account.xp[stat] = 0 if level + int(up) == LIMIT else (xp + earned) % EXPERIENCE
	var source := _note(result, "growth_order", cid, [tid], {
		"actor":"player" if player == cid else "ai", "mode":growth.mode,
		"source":JOBS[stat] if job else "point", "action":action, "stat":stat,
		"work_cost":int(job), "point_cost":0 if job else price, "people":site.people,
		"learning":site.learning, "xp_before":xp, "earned":earned, "xp_after":account.xp.get(stat, 0),
		"research":research, "total_research":account.research, "limit":cap,
		"from":level, "to":level + int(up), "effective_year":int(state.year)+1 if up else null})
	if up:
		growth.pending.append({"country":cid, "stat":stat, "from":level,
			"to":level+1, "source":source})
	return ""


# 合并入口。不自动下达样例指令，不调用地块、人口或史书模块。
static func prepare(state: Dictionary, options: Dictionary = {}) -> Dictionary:
	var result := run(state, options.merged({"orders":[]}))
	if result.ok:
		result.version = PORT_VERSION
		result.year = int(state.year)
		result.modifiers = Traits.modifiers(result)
	return result


static func run(state: Dictionary, options: Dictionary) -> Dictionary:
	var problem := _check(state, options)
	if problem != "":
		return _fail(state, problem)
	var world := state.duplicate(true)
	if not world.has("growth"):
		world.growth = {"mode":options.get("mode", "points"), "start":int(world.year),
			"accounts":{}, "pending":[], "fixed":_species_skills(world)}
	world.growth.year = int(world.year)
	var result := {"ok":true, "state":world, "events":[], "reports":{}, "tiles":{},
		"jobs":{}, "work_left":{}, "world":{"food_need":0, "people":0, "research":0}}
	_open_year(result)
	for tid in _ids(world.tiles):
		var site := Traits.project(world, tid)
		result.tiles[tid] = site
		result.world.food_need += site.food_need
		result.world.people += site.people
	for fact in options.get("facts", []):
		problem = Originals.resolve(result,fact)
		if problem != "":
			return _fail(state, problem)
	var orders: Array = options.orders if options.has("orders") else _default_orders(world, result.work_left)
	for order in orders:
		problem = _order(result, order, options.get("player"))
		if problem != "":
			return _fail(state, problem)
	for cid in _ids(world.countries):
		var account: Dictionary = world.growth.accounts[cid]
		result.reports[cid].account = account.duplicate(true)
		result.world.research += account.research
	result.orders = orders.duplicate(true)
	return result


# 撤回从同一年初快照重算。只移除最后一笔本国手操，保留别国指令。
static func undo(state: Dictionary, options: Dictionary) -> Dictionary:
	var replay := run(state, options)
	if not replay.ok:
		return replay
	for i in range(replay.orders.size()-1, -1, -1):
		if replay.orders[i].country == options.get("player"):
			replay.orders.remove_at(i)
			var revised := options.duplicate(true)
			revised.orders = replay.orders
			return run(state, revised)
	return _fail(state, "nothing_to_undo")


# 公共样例对照。只移除第一年一笔治理投入，两条分支第二年使用同一份科研计划。
static func compare(state: Dictionary) -> Dictionary:
	var result := {}
	var plan := run(state, {})
	if not plan.ok:
		return plan
	var control: Array = plan.orders.duplicate(true)
	var index := control.find({"country":"tuomatou", "tile":"a", "action":"rule"})
	if index < 0:
		return _fail(state, "expected_case")
	control.remove_at(index)
	for mode in ["points", "activity"]:
		result[mode] = {}
		for branch in ["control", "invest"]:
			var orders = plan.orders if branch == "invest" else control
			var first := run(state, {"mode":mode, "orders":orders})
			if not first.ok:
				return first
			var next: Dictionary = first.state.duplicate(true)
			next.year += 1
			var second := run(next, {"orders":control})
			if not second.ok:
				return second
			result[mode][branch] = [first, second]
	return result
