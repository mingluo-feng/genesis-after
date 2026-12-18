extends RefCounted
const Effects = preload("ability_effects.gd")
## 原稿事件按现有群体与国家处理。非成长模块的数量只做情景试算。
const GROUP := ["learn","recover","succession","abandon","ignore"]
const NATIONAL := ["heritage","innovation","demand","stock","route","chaos","outward","partner"]
const WATER := ["water","sea","coast","bay","riverbank","marsh","水域"]


static func valid(item: Dictionary, group: bool) -> bool:
	var hook = item.get("hook")
	var number = item.get("value")
	if hook not in (GROUP if group else NATIONAL):
		return false
	if group and (item.get("effect") != "original" or item.get("points") != 1):
		return false
	if item.has("base") or item.has("per_rank") or item.has("stat"):
		return false
	if not (number is float or number is int) or number < 1 or number != int(number):
		return false
	if hook in ["heritage","demand"]:
		var cap = item.get("cap")
		return (cap is int or cap is float) and cap == int(cap) and cap >= number and cap <= (10000 if hook == "heritage" else 100)
	match hook:
		"succession": return number == 1
		"outward": return number <= 200
		"learn": return number <= 5
	return number <= 100


static func by_hook(entity: Dictionary) -> Dictionary:
	var result := {}
	for item in entity.get("growth_skills", []):
		if item.has("hook"):
			result[item.hook] = item
	return result


static func innovation(account: Dictionary, skill: Dictionary, bank: int) -> Dictionary:
	var awarded := int(account.get("innovation",0))
	var due := mini(15, floori(float(account.issued) / skill.value))
	var bonus := mini(bank - int(account.points), maxi(0, due - awarded))
	account.points += bonus
	account.innovation = awarded + bonus
	return {"skill":skill.id, "base_total":account.issued, "bonus":bonus, "total":account.innovation,
		"deferred":due - int(account.innovation)}


# 地块接口使用整数百分点。先合并各族需求，再按最大余数分配整粮用于展示。
static func rations(row: Dictionary, extra_pct: int) -> void:
	var total := 0
	var whole := 0
	var remainder := {}
	for sid in row.groups:
		var group: Dictionary = row.groups[sid]
		var base := int(group.need_pct)
		group.need_pct = roundi(base * (100 + extra_pct) / 100.0)
		var hundredths := int(group.count) * int(group.need_pct)
		total += hundredths
		@warning_ignore("integer_division")
		group.food_need = hundredths / 100
		whole += group.food_need
		if hundredths % 100 != 0:
			remainder[sid] = hundredths % 100
	@warning_ignore("integer_division")
	row.food_need = (total + 99) / 100
	var ids := remainder.keys()
	ids.sort_custom(func(a,b): return a < b if remainder[a] == remainder[b] else remainder[a] > remainder[b])
	for i in range(row.food_need - whole):
		row.groups[ids[i]].food_need += 1


static func local(state: Dictionary, tid: String, row: Dictionary, item: Dictionary) -> Dictionary:
	var delta := {}
	var turn := int(state.year) - int(state.growth.start) + 1
	if item.hook == "demand":
		var pct := mini(int(item.cap), (turn-1)*int(item.value))
		var prior := int(row.food_need)
		rations(row, pct)
		delta = {"food_need":row.food_need - prior, "additional_pct":pct}
	elif item.hook == "stock":
		var tile: Dictionary = state.tiles[tid]
		var extra = Effects.local(state,tile.owner,"stock")
		row.production_pct += extra
		delta.production_pct = extra
		if turn == 1:
			delta.starting_food = floori(tile.get("food",0) * item.value / 100.0)
	return {"skill":item, "active":not delta.is_empty(), "delta":delta}


static func _roll(state: Dictionary, fact: Dictionary, key: String, size := 100) -> int:
	var seed_value = state.get("seed",0)
	var seed_text := JSON.stringify([str(int(seed_value)) if seed_value is float else str(seed_value),int(state.year),fact.id,key])
	return int(seed_text.sha256_text().substr(0,12).hex_to_int() % size) + 1


static func _whole(value) -> bool:
	return (value is float or value is int) and value >= 0 and value <= 100000000 and value == int(value)


static func _tower(state: Dictionary, fact: Dictionary, cid: String) -> Dictionary:
	var weights := {}
	var total := 0
	var ids: Array = state.tiles.keys()
	ids.sort()
	for tid in ids:
		var tile: Dictionary = state.tiles[tid]
		var count := int(tile.people.get(fact.species,0))
		if tile.get("owner") == cid and count > 0:
			weights[tid] = count
			total += count
	if total == 0:
		return {"weights":weights, "successor":null}
	var roll := _roll(state,fact,"succession",total)
	var offset := 0
	for tid in weights:
		offset += weights[tid]
		if roll <= offset:
			return {"weights":weights, "roll":roll, "successor":tid}
	return {}


static func _contact(state: Dictionary, fact: Dictionary, data: Dictionary, left: String, right: String) -> void:
	var src: Dictionary = state.countries[left]
	var dst: Dictionary = state.countries[right]
	var outgoing := by_hook(src)
	var incoming := by_hook(dst)
	var account: Dictionary = state.growth.accounts[right]
	var baseline = Effects.local(state,left,"outward")
	var culture = baseline
	if outgoing.has("outward"):
		culture = floori(culture * outgoing.outward.value / 100.0)
		data.effects[outgoing.outward.id] = {"culture_before":baseline, "outward_culture":culture}
	var prior := int(account.get("heritage_milli",0))
	data.outward_culture = culture
	data.resistance_milli = 1000 * Effects.local(state,right,"resistance") + prior
	data.immune = {}
	var ids: Array = state.tiles[fact.to].people.keys()
	ids.sort()
	for sid in ids:
		var skill = by_hook(state.species[sid]).get("ignore")
		if skill and state.tiles[fact.to].people[sid] > 0:
			var roll := _roll(state,fact,"ignore/" + sid)
			data.immune[sid] = {"skill":skill.id,"roll":roll,"percent":skill.value,"ignored":roll <= skill.value}
	if incoming.has("heritage"):
		var gain := mini(maxi(0,int(incoming.heritage.cap) - prior), int(incoming.heritage.value))
		account.heritage_milli = prior + gain
		data.effects[incoming.heritage.id] = {"before":prior,"gain_milli":gain,"after":account.heritage_milli}


static func _trade(state: Dictionary, fact: Dictionary, data: Dictionary, left: String, right: String) -> void:
	var extra := {left:0, right:0}
	for cid in [left,right]:
		var other: String = right if cid == left else left
		var skills := by_hook(state.countries[cid])
		if skills.has("partner"):
			extra[other] += int(skills.partner.value)
			data.trade_effects.append({"country":cid,"skill":skills.partner.id,"recipient":other,"pct":skills.partner.value})
		if skills.has("chaos"):
			var roll := _roll(state,fact,"chaos/" + cid)
			var target: String = other if roll <= skills.chaos.value else cid
			extra[target] += 20
			data.trade_effects.append({"country":cid,"skill":skills.chaos.id,"recipient":target,
				"roll":roll,"failure_pct":skills.chaos.value,"pct":20})
	data.gain_percent = {left:100+extra[left],right:100+extra[right]}


static func birth_check(state: Dictionary, fact: Dictionary, skill: Dictionary) -> Dictionary:
	var roll := _roll(state,fact,"abandon")
	return {"roll":roll,"failure_pct":skill.value,"accepted":0 if roll <= skill.value else int(fact.count)}


static func resolve(result: Dictionary, fact) -> String:
	var state: Dictionary = result.state
	if not fact is Dictionary or not fact.get("id") is String or fact.id.strip_edges().is_empty():
		return "invalid_fact"
	if not _whole(fact.get("year")) or fact.year != state.year or not state.tiles.has(fact.get("from")):
		return "invalid_fact_site"
	if fact.get("kind") not in ["birth","loss","tower_fall","trade","explore","shock"]:
		return "invalid_fact_kind"
	var tile: Dictionary = state.tiles[fact.from]
	var left = tile.get("owner")
	if not result.reports.has(left) or not result.reports[left].active or result.tiles[fact.from].people <= 0:
		return "inactive_fact_site"
	if not state.growth.has("used_facts"):
		state.growth.used_facts = {}
	if state.growth.used_facts.has(fact.id):
		return "repeated_fact"
	state.growth.used_facts[fact.id] = true
	var places := [fact.from]
	var parties := [left]
	var data := {"fact":fact.duplicate(true),"effects":{},"trade_effects":[]}
	if fact.kind in ["trade","explore"]:
		var skill = by_hook(state.countries[left]).get("route")
		if skill:
			var terrain = tile.get("land",{}).get("terrain","")
			if terrain != "":
				data.effects[skill.id] = {"terrain":terrain,"speed_delta":int(skill.value) if tile.land.get("sea",terrain in WATER) else -int(skill.value)}
			else:
				data.effects[skill.id] = {"unknown_terrain":true}
	if fact.kind in ["shock","trade"]:
		if not state.tiles.has(fact.get("to")):
			return "invalid_contact"
		var right = state.tiles[fact.to].get("owner")
		if right == left or not result.reports.has(right) or not result.reports[right].active or result.tiles[fact.to].people <= 0:
			return "invalid_contact"
		places.append(fact.to)
		parties.append(right)
		_contact(state,fact,data,left,right)
		if fact.kind == "trade":
			_trade(state,fact,data,left,right)
	elif fact.kind != "explore":
		if tile.people.get(fact.get("species"),0) <= 0:
			return "invalid_fact_group"
		var group_skills := by_hook(state.species[fact.species])
		if fact.kind == "tower_fall":
			if group_skills.has("succession"):
				var tower := _tower(state,fact,left)
				data.effects[group_skills.succession.id] = tower
				if tower.successor not in places:
					places.append(tower.successor)
		else:
			if not _whole(fact.get("count")) or fact.count < 1:
				return "invalid_fact_count"
			if fact.kind == "birth" and group_skills.has("abandon"):
				var skill: Dictionary = group_skills.abandon
				data.effects[skill.id] = birth_check(state,fact,skill)
			if fact.kind == "loss" and group_skills.has("recover"):
				var skill: Dictionary = group_skills.recover
				data.effects[skill.id] = {"loss":fact.count,"recoverable":floori(fact.count * skill.value / 100.0)}
	var id := "growth/%d/%d" % [int(state.year),result.events.size()+1]
	result.events.append({"id":id,"kind":"growth_fact","year":int(state.year),"countries":parties,"tiles":places,"data":data})
	for cid in parties:
		result.reports[cid].events.append(id)
	return ""
