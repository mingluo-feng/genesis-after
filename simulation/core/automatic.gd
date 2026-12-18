extends RefCounted
## 自动决策只比较已有行动。版本和参数随新局封存，旧局不补表。
const VERSION = "needs-1"
const FACTORS = {"relief":"缓解负担","terrain":"补齐地形","comfort":"目的地适宜度"}


# 世界只采用一份装配中的自动偏好。动态装配产生不同方案时沿用世界基础设置。
static func active(w,opening=false):
	var base = w.world_setup.get("auto_policy",{})
	if not w.genesis: return base
	var objects = w.history[0].genesis.objects if opening and w.history else w.genesis.objects
	var selected = {}
	for id in objects.get("world",{}).get("traits",[]):
		var candidate = w.genesis.pack.traits[id].get("auto_policy",{})
		if not candidate: continue
		if selected and selected!=candidate: return base
		selected = candidate
	return selected if selected else base


static func defaults():
	return {"version":VERSION,"site":["relief","terrain","comfort"],
		"stress":40,"migration_pct":10,"ore_target":0}


static func problem(p):
	if not p is Dictionary or p.get("version")!=VERSION: return "自动演化版本应为 "+VERSION
	var limits = {"stress":[1,100],"migration_pct":[0,100],"ore_target":[0,9999]}
	if p.size()!=defaults().size() or not p.get("site") is Array: return "请保留自动演化方案的完整字段"
	for name in p.site:
		if not name is String or name not in FACTORS or p.site.count(name)>1: return "选址项未知或重复"
	for key in limits:
		var n = p.get(key)
		if typeof(n) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(n) or n<limits[key][0] or n>limits[key][1] or n!=floor(n):
			return "%s 请填 %d～%d 的整数" % [key,limits[key][0],limits[key][1]]
	return ""


# 与正式派遣共用出发地、深海资格与适应条件。只看邻地，按人数折算改善幅度。
static func destination(w,c,t):
	var src = w.Regional.expedition_source(w.local_state.tiles,c,t)
	if w.geography.deep.has(t): src = w.voyage(c,t).origin
	if not src: return {}
	var aid = w.basis.effect(c,"aid")
	var people = w.local_state.tiles[src].people
	var homes = w.habitat.ratings(w.local_state,src,people,w.habitat.current,w.surface_cycle.entities)
	var total = 0
	var able = 0
	var gain = 0
	var comfort = 0
	for sid in people:
		var n = people[sid]
		if n<=0: continue
		total += n
		var target = w.habitat.assess(sid,w.habitat.current[t],aid)
		if not target.settle: continue
		able += n
		comfort += n*(100-target.stress)
		var home = homes[sid]
		if home.stress>=active(w).stress:
			gain += n*maxi(0,home.stress-target.stress)
	if able<4: return {}
	return {"origin":src,"available":able,"relief":roundi(gain/float(total)),
		"comfort":roundi(comfort/float(total))}


# 接口输入仅含候选地统计和既有估算，不读取或写回世界。返回从高到低比较的排序键。
static func site_rank(policy,site,needed):
	var result = []
	for factor in policy.site:
		result.append(int(needed) if factor=="terrain" else site[factor])
	return result


static func industry_rank(policy,estimate,safe):
	var ore = minf(policy.ore_target,estimate.ore) if safe else 0.0
	return [int(safe),-estimate.local_gap,ore]
