extends RefCounted
const Effects = preload("../growth/ability_effects.gd")
## 在本年度人口、调粮、工程都已结算的同一份地块快照上核算下一年额度。
const Growth = preload("res://simulation/growth/model.gd")


static func valid(p):
	if not p is Dictionary or p.size() != 5 or (p.get("version") != 1 and p.get("version") != 2): return false
	var fields = ["residents","road","sitesPerPoint","maxBonus"] if p.version == 1 else ["partialPercent","fullPercent","fullMaterials","maxBonus"]
	for key in fields:
		var n = p.get(key)
		if not (n is int or n is float) or not is_finite(n) or n < 1 or n != floorf(n): return false
	if p.version == 2:
		return p.maxBonus == 2 and p.partialPercent < p.fullPercent and p.fullPercent < 100 and p.fullMaterials <= 9999
	return p.maxBonus <= 8 and p.sitesPerPoint <= 255


static func missing(tile,p):
	var reasons = []
	var count = Growth._population(tile)
	if count < p.residents: reasons.append("还差 %d 人" % (p.residents-count))
	if tile.land_state.road < p.road: reasons.append("道路需达 %d 级" % p.road)
	if tile.get("shortage",0) > 0: reasons.append("当年缺粮 %d" % tile.shortage)
	return reasons


static func calculate(c,tiles,base,p,alive,gaps=null,programs={}):
	if p.version == 2: return _administration(c,tiles,base,p,alive,programs)
	var sites = []
	if alive:
		for t in c.land.slice(1):
			var tile = tiles[t]
			if tile.owner != c.id: continue
			var reasons = missing(tile,p)
			if not reasons: sites.append(t)
			elif gaps != null: gaps[t] = reasons
	var bonus = mini(int(p.maxBonus),floori(float(sites.size())/p.sitesPerPoint))
	return {"sites":sites,"base":int(base),"bonus":bonus,"limit":int(base)+bonus if alive else 0}


static func progress(b,p):
	if not b.limit: return "国家灭亡"
	if p.version == 2:
		var score = b.get("score",0)
		var more = "已满" if b.bonus == p.maxBonus else "还差 %.2f" % (b.bonus+1-score/100.0)
		return "行政 %.2f / %d　%s" % [score/100.0,p.maxBonus,more]
	if b.bonus == p.maxBonus: return "%d 区达标，已到上限" % b.sites.size()
	var left = p.sitesPerPoint*(b.bonus+1)-b.sites.size()
	return "%d 区达标，再有 %d 区可加 1 点" % [b.sites.size(),left]


static func explain(b,p,map=null):
	if p.version == 2:
		var info = "基础 %d　行政 +%d　每满 1.00 增加 1 点，最多增加 %d 点。" % [b.base,b.get("bonus",0),p.maxBonus]
		info += "\n非首都地区按人口、道路、与首都的距离和口粮满足率贡献行政能力。"
		if b.has("factor"): info += "\n世界行政系数 %d%%" % b.factor
		var names = []
		for t in b.get("contributions",{}):
			names.append("%s %.2f" % [map.place_name(t) if map else t,b.contributions[t]/100.0])
		for i in range(0,names.size(),4): info += "\n"+"　".join(names.slice(i,i+4))
		return info
	var text = "首都提供 %d 点。其余地区每满 %d 个达标，增加 1 点，最多 %d 点。" % [b.base,p.sitesPerPoint,b.base+p.maxBonus]
	text += "\n每区至少 %d 人、道路至少 %d 级，且当年没有缺粮。" % [p.residents,p.road]
	if b.sites:
		var labels = b.sites.map(map.place_name) if map else b.sites
		for i in range(0,labels.size(),8):
			text += "\n"+("达标地区　" if i == 0 else "　　　　　")+"、".join(labels.slice(i,i+8))
	return text


# 以百分之一为单位，先把每区贡献取整，确保界面各区之和等于国家总数。
static func _residents(n):
	if n <= 10: return n*0.5
	if n <= 50: return 5+(n-10)*0.25
	if n <= 100: return 15+(n-50)*0.2
	return minf(40,25+(n-100)*0.075)


static func _administration(c,tiles,base,p,alive,programs):
	var factor = Effects.value(c,"administration",programs)
	var b = {"sites":[],"base":int(base),"bonus":0,"limit":0,"score":0,"factor":factor,
		"contributions":{},"reach":{}}
	if not alive: return b
	var queue = [c.land.front()]
	var distance = {}
	distance[queue.front()] = 0
	var i = 0
	while i < queue.size():
		var t = queue[i]
		i += 1
		for n in tiles[t].near:
			if tiles[n].owner == c.id and not distance.has(n):
				distance[n] = distance[t]+1
				queue.append(n)
	for t in c.land.slice(1):
		var tile = tiles[t]
		if tile.owner != c.id: continue
		var reach = clampi(120-10*distance[t],50,100) if distance.has(t) else 25
		var road = [100,120,150][mini(2,tile.land_state.road)]
		var need = tile.consumed + tile.shortage
		var fed = float(tile.consumed)/need if need else 1.0
		var value = roundi(_residents(Growth._population(tile))*road*reach*factor*fed/1000000.0)
		b.reach[t] = reach
		b.contributions[t] = value
		b.score += value
		if value: b.sites.append(t)
	b.bonus = mini(int(p.maxBonus),floori(b.score/100.0))
	b.limit = b.base+b.bonus
	return b


const MODES = ["正常运转","部分动员","全面动员"]


static func enabled(w):
	return w.world_setup.get("action_rules",{}).get("version") == 2


static func cost(c,level,p):
	var percent = [0,p.partialPercent,p.fullPercent][level]
	return {"workers":ceili(c.pop*percent/100.0),"materials":int(p.fullMaterials) if level == 2 else 0}


static func problem(c,level,p):
	var current = c.get("mobilization",0)
	if current == level: return "当前安排"
	if c.moves+level-current < 0: return "已使用额外行动力，请先撤回行动"
	var bill = cost(c,level,p)
	if bill.workers >= c.pop: return "至少留 1 人生产"
	if bill.materials > c.materials: return "物料不足，需 %d 份" % bill.materials
	return ""


# 以生产前实际居民数为准。按人口占比分摊，余数相同时按地名排序。
static func distribute(c,local,count):
	var workers = {}
	var remainder = {}
	var left = count
	for t in c.land:
		var weight = local[t].people*count
		workers[t] = floori(float(weight)/c.pop)
		remainder[t] = weight % c.pop
		left -= workers[t]
	var order = c.land.duplicate()
	order.sort_custom(func(a,b): return a < b if remainder[a] == remainder[b] else remainder[a] > remainder[b])
	for i in left: workers[order[i]] += 1
	return workers
