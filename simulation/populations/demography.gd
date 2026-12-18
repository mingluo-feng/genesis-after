extends RefCounted
## 人口只在 Population 中增减。这里按当年劳动、口粮、承载和技能结果拟定逐族指令。
const Growth = preload("../growth/model.gd")
const Nutrition = preload("nutrition.gd")
const Modifiers = preload("../tiles/modifiers.gd")
const MORTALITY = 10  # 每千人
const FAMINE = 120    # 完全断粮的额外千分比
const BIRTH_PERCENT = 32  # 每年兑现的自然增长潜力比例，另受剩余空间约束


# 年内锁定已在地群体的口粮。未定居的族群以首位迁入者在目的地的技能计算。
static func budgets(g: Dictionary, economy: Dictionary, external: Dictionary, civil=null) -> Dictionary:
	var result = {}
	var index = Modifiers.index_by_tile(external)
	for tid in g.tiles:
		var site = g.tiles[tid]
		var row = economy.tiles[tid]
		var tile = g.state.tiles[tid]
		var rates = {}
		var candidates = tile.people.duplicate()
		for other in tile.near:
			for sid in g.state.tiles[other].people:
				if g.state.tiles[other].people[sid] > 0:
					candidates[sid] = 1
		var sample = tile.duplicate()
		sample.people = candidates
		var extra = Modifiers.resolve(external,index,tid,sample).need_percent
		for sid in candidates:
			if site.groups.has(sid):
				rates[sid] = site.groups[sid].need_pct
			else:
				var trial = g.state.duplicate()
				trial.tiles = g.state.tiles.duplicate()
				var local = tile.duplicate()
				local.people = tile.people.duplicate()
				local.people[sid] = 1
				trial.tiles[tid] = local
				rates[sid] = Growth.Traits.project(trial,tid).groups[sid].need_pct
				if civil and not civil.plan.legacy:
					rates[sid] = civil.arrival_rate(tid,local,sid,rates[sid])
			rates[sid] = maxi(0,int(rates[sid]) + int(extra.get(sid,0)))
		result[tid] = {"rates":rates,"available":row.food_after + row.consumed,
			"capacity":site.capacity,"source_id":row.settlement_id}
	return result


static func _change(kind,tid,sid,n,row,reason) -> Dictionary:
	return {"kind":kind,"tile":tid,"species":sid,"count":n,"source_id":row.settlement_id,"reason":reason}


@warning_ignore("integer_division")
static func changes(state: Dictionary, growth: Dictionary, economy: Dictionary, food: Dictionary, civil=null) -> Array:
	var orders = []
	var enabled = state.get("experiment",{}).get("nutrition") == Nutrition.VERSION
	for tid in growth.tiles:
		var tile = state.tiles[tid]
		var site = growth.tiles[tid]
		var row = economy.tiles[tid]
		var slots = site.birth_slots
		var carry = tile.get("demography",{})
		var next = {}
		var prior = tile.get("nutrition",{})
		if enabled: Nutrition.prepare(tile,row,food[tid],state.experiment.get("spoilage"))
		if civil:
			orders.append_array(civil.vitals(tid,tile,site,row,food[tid],prior,enabled))
			continue
		for sid in site.groups:
			var group = site.groups[sid]
			if tile.has("deep_allowed") and not tile.deep_allowed.has(sid):
				orders.append(_change("death",tid,sid,group.count,row,"deep_water"))
				continue
			var old = carry.get(sid,{})
			var hungry = row.shortage > 0 and food[tid].rates[sid] > 0
			var famine = group.count * FAMINE * row.shortage / row.need if hungry and not enabled else 0
			var fertility = 1000
			var starvation = 0
			var remainder = 0
			if enabled:
				if food[tid].rates[sid] > 0:
					var health = Nutrition.record(tile,sid,group.count,prior.get(sid,{}))
					fertility = health.fertility
					var burden = group.count*health.risk + old.get("starvation",0)
					starvation = burden/1000
					remainder = burden%1000
				else:
					tile.rations.exempt += group.count
			var fit = food[tid].get("adaptation",{}).get(sid,{})
			var loss = group.count * (MORTALITY+fit.get("mortality",0)) + famine + int(old.get("loss",0))
			var deaths = mini(group.count,loss / 1000)
			if deaths > 0:
				orders.append(_change("death",tid,sid,deaths,row,"shortage" if hungry and not enabled else "natural"))
			starvation = mini(group.count-deaths,starvation)
			if starvation:
				orders.append(_change("death",tid,sid,starvation,row,"shortage"))
				deaths += starvation
			if deaths == group.count:
				continue
			var gain = int(old.get("gain",0))
			if slots > 0:
				var potential = group.natural_per_1000 * int(site.natural_pct) * BIRTH_PERCENT * site.room / (10000 * site.capacity)
				if fit: potential = potential * fit.birth / 100
				if enabled: gain += potential * fertility / 1000
				else: gain += potential * row.consumed / row.need if hungry else potential
			var births = mini(slots,gain / 1000)
			if births and state.get("birth_skills",false):
				var skill = Growth.Originals.by_hook(state.species[sid]).get("abandon")
				if skill:
					var fact = {"id":"birth/"+tid.uri_encode()+"/"+sid,"count":births}
					var check = Growth.Originals.birth_check(state,fact,skill)
					growth.get_or_add("birth_checks",[]).append({"tile":tid,"species":sid,
						"skill":skill.id,"count":births,"check":check})
					births = check.accepted
			var parity = int(old.get("parity",0))
			if births > 0:
				var birth = _change("birth",tid,sid,births,row,"natural")
				var pair = Growth.Traits.pairing(state.species[sid].get("growth_skills",[]))
				# 配对出生的奇数余量留给下一次，避免固定偏向某一组。
				if pair and tile.get("mix",{}).has(sid):
					var males = (births + parity) / 2
					parity = (births + parity) % 2
					birth.mix = {pair[0]:males,pair[1]:births-males}
				orders.append(birth)
				slots -= births
			next[sid] = {"gain":gain % 1000,"loss":loss % 1000}
			if remainder: next[sid].starvation = remainder
			if parity:
				next[sid].parity = parity
		tile.demography = next
	return orders
