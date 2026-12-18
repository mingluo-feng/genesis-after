extends RefCounted
## 按统一地块的环境读数分配模板。评分不写地理，不调用对局随机源，法则从生成后的初值开始。
const Types = preload("res://simulation/tiles/tile_types.gd")
const Groups = preload("group_plan.gd")
const Formula = preload("res://simulation/tiles/laws/formula.gd")
const ZONES = ["全图","陆地","水域","近海","深海","湖泊"]+Types.TERRAIN_PRESETS+["河谷","湿地"]
const NATURAL = "保留原貌"
const CONDITIONS = Types.P.ENVIRONMENT
const INPUTS = CONDITIONS+["随机"]
const PRESETS = {
	"深水":"A.水深 + A.随机 * 0.2",
	"均匀随机":"A.随机",
	"高山":"A.山地 + A.海拔 + A.随机 * 0.2",
	"低地":"100 - A.海拔 + A.随机 * 0.2",
	"林地":"A.森林 + A.湿度 + A.随机 * 0.3",
	"干燥":"100 - A.湿度 + A.随机 * 0.2",
	"沿海":"A.沿海 + A.随机 * 0.5",
	"河谷":"A.河流 + A.湿度 - A.海拔 + A.随机 * 0.3",
	"寒冷":"100 - A.温度 + A.随机 * 0.2",
	"湖泊":"A.封闭 + A.随机 * 0.2",
	"湿地":"A.湿度 + A.水面 - A.海拔 + A.随机 * 0.3"
}


static func defaults(d):
	return {"weight":15 if d else 85,"cluster":55 if d else 25,"formula":PRESETS["均匀随机"]}


static func code(text):
	var refs = {}
	for key in INPUTS: refs["A."+key] = true
	return Formula.compile(text,refs)


# 空白分区的默认分布是一个独立配方。按编号先选作品，空间模块只接收实例顺序。
static func partition_defaults(key,count):
	var weights = {"平原地块":50,"森林地块":25,"山地地块":15,"近海地块":10}
	var types = {}
	var choices = {}
	for d in Types.natural():
		if weights.has(d.name):
			types[d.id] = d
			choices[d.id] = {"weight":weights[d.name]}
	var amounts = quotas(choices,count)
	var slots = []
	for id in amounts:
		for i in amounts[id]: slots.append(id)
		if not amounts[id]: types.erase(id)
	var rng = RandomNumberGenerator.new()
	rng.seed = (key+"/tiles").hash()
	var sites = {}
	for i in count:
		sites["区%03d" % (i+1)] = slots.pop_at(rng.randi_range(0,slots.size()-1))
	return {"types":types,"sites":sites}


# 默认分布也用按环境匹配的地块方案。旧版手工地形只在导入时换成地块编号。
static func natural_recipe():
	var plan = {"version":3,"types":{},"choices":{},"seed":0,"scope":"全图"}
	for d in Types.natural():
		plan.types[d.id] = d
		plan.choices[d.id] = {"weight":1}
	return plan


static func baseline(map,edits):
	var plan = natural_recipe()
	var ids = {}
	for d in plan.types.values(): ids[d.name.trim_suffix("地块")] = d.id
	var assigned = _by_terrain(map,plan,map.land.keys()).biomes
	for t in edits:
		if not map.land.has(t) or map.land[t]=="水域" or edits[t] not in Types.TERRAIN_PRESETS: continue
		var id = ids[edits[t]]
		assigned.sites[t] = id
		assigned.types[id] = plan.types[id]
	for id in assigned.types.keys():
		if id not in assigned.sites.values(): assigned.types.erase(id)
	return assigned


# 分布方案只描述选中的区域。最终每区恰有一个定义，局部覆盖不会改写范围外的同名模板。
static func complete(prior,patch):
	var types = patch.get("types",{}).duplicate()
	var sites = patch.get("sites",{}).duplicate()
	var aliases = {}
	for t in prior.sites:
		if sites.has(t): continue
		var id = prior.sites[t]
		if not aliases.has(id):
			var d = prior.types[id]
			var key = id
			if types.has(id) and Types.version_key(types[id])!=Types.version_key(d):
				key = Types.version_key(d)
			aliases[id] = key
			types[key] = d
		sites[t] = aliases[id]
	return {"types":types,"sites":sites}


static func problem(recipe):
	if recipe is Dictionary and recipe.has("basis"):
		if recipe.basis not in ["area","count"] or recipe.get("version")!=1 or recipe.has("groups"): return "独立填充方案无效"
		var simple = recipe.duplicate()
		simple.erase("basis")
		return problem(simple)
	if not recipe is Dictionary or not Types.whole(recipe.get("version"),1,3) or not Types.whole(recipe.get("seed"),0,999999): return "无法读取生成方案"
	if recipe.version==3 and not recipe.has("scope"): return "按环境匹配需要分布范围"
	if recipe.version==2 and not Types.whole(recipe.get("doubling"),5,200): return "权重翻倍所需分数应在 5～200 之间"
	if recipe.get("scope","陆地") not in ZONES: return "生成范围无效"
	if not recipe.has_all(["choices","types"]) or recipe.size()!=(5 if recipe.version==2 else 4)+int(recipe.has("scope"))+int(recipe.has("groups")): return "生成方案字段无效"
	if not recipe.get("types") is Dictionary or not recipe.get("choices") is Dictionary or not recipe.choices: return "请至少选择一种地块"
	if recipe.types.size()>Types.MAX_TYPES: return "最多选择 16 种地块"
	if recipe.has("groups"):
		if not can_preselect(recipe): return "生成分组需要全图预分配"
		var issue = Groups.problem(recipe.groups,recipe.types)
		if issue: return issue
	for id in recipe.types:
		var issue = Types.problem(recipe.types[id])
		if issue: return issue
		if id!=recipe.types[id].id or not recipe.choices.has(id): return "地块模板和生成方案不匹配"
	for id in recipe.choices:
		if id!=NATURAL and not (recipe.get("scope","陆地")=="陆地" and id in Types.TERRAIN_PRESETS) and not recipe.types.has(id): return "缺少地块模板"
		var d = recipe.choices[id]
		if recipe.version==3:
			if not matches_terrain(recipe.types.get(id,{})): return "请选择参与环境匹配的地块"
			if not d is Dictionary or d.size()!=1 or not Types.whole(d.get("weight"),1,999): return "请检查地块权重"
			continue
		if not d is Dictionary or not Types.whole(d.get("weight"),1,999) or not Types.whole(d.get("cluster"),0,100): return "请检查地块权重和聚集度"
		if not code(d.get("formula")): return title(recipe,id)+"的分布公式有误"
		if recipe.version==1: continue
		if not d.get("limits") is Dictionary or not d.get("neighbors") is Dictionary: return "缺少出现条件或邻区规则"
		for key in d.limits:
			var bounds = d.limits[key]
			if key not in CONDITIONS or not bounds is Array or bounds.size()!=2: return "出现条件格式无效"
			if not Types.whole(bounds[0],0,100) or not Types.whole(bounds[1],bounds[0],100):
				return title(recipe,id)+"的"+key+"范围无效，请检查上下限"
			if key in ["河流","沿海","封闭"] and (int(bounds[0]) not in [0,100] or int(bounds[1]) not in [0,100]):
				return "河流、沿海和封闭仅支持有、无或不限"
		for other in d.neighbors:
			if other==id or not recipe.choices.has(other) or not Types.whole(d.neighbors[other],-200,200):
				return title(recipe,id)+"的邻区加分无效"
	return ""


static func title(recipe,id):
	return recipe.types[id].name if recipe.types.has(id) else id


static func upgrade(recipe):
	if not recipe or not Types.TERRAIN_PRESETS.any(func(k): return recipe.choices.has(k)): return recipe
	var result = recipe.duplicate(true)
	var renamed = {}
	for d in Types.natural():
		var old = d.name.trim_suffix("地块")
		if old not in Types.TERRAIN_PRESETS or not result.choices.has(old): continue
		var i = 1
		while result.types.has(d.id):
			d.name = old+"地块·"+str(i)
			d.id = Types.identity(d.name)
			i+=1
		renamed[old] = d.id
		result.types[d.id] = d
		result.choices[d.id] = result.choices[old]
		result.choices.erase(old)
	for row in result.choices.values():
		for key in row.get("neighbors",{}).keys():
			if renamed.has(key):
				row.neighbors[renamed[key]] = row.neighbors[key]
				row.neighbors.erase(key)
	return result


static func matches_terrain(d):
	return not d.is_empty()


# 所有候选都按自己的水陆、环境范围和优先级筛选。同优先级按权重抽取。
static func _by_terrain(map,recipe,sites):
	var ids = recipe.choices.keys()
	ids.sort()
	var params = {}
	var counts = {}
	for id in ids:
		params[id] = Types.independent(recipe.types[id]).params
		counts[id] = 0
	var placed = {}
	for t in sites:
		var env = environment(map,t)
		var surface = "水域" if map.land[t]=="水域" else "陆地"
		var candidates = []
		var total = 0
		var priority = -1
		for id in ids:
			var p = params[id]
			if p.priority<priority or p.surface not in ["不限",surface] or not _allows(p.limits,env): continue
			if p.priority>priority:
				priority = p.priority
				candidates.clear()
				total = 0
			candidates.append(id)
			total+=int(recipe.choices[id].weight)
		if not total: continue
		var salt = JSON.stringify([map.key,int(recipe.seed),t]).sha256_text()
		var roll = salt.left(8).hex_to_int()%total
		for id in candidates:
			roll -= int(recipe.choices[id].weight)
			if roll<0:
				placed[t] = id
				counts[id]+=1
				break
	if not placed: return {"error":"当前范围内没有符合环境条件的地区"}
	return _layout(map,recipe,placed,counts)


static func targets(map,scope):
	# 无范围的旧配方按原有陆地顺序分配。
	var sites = []
	var districts = map.cells if map.cells else map.land
	for t in districts:
		if scope=="全图" or scope==Types.terrain(map,t) or (scope=="水域" and map.land[t]=="水域") or (scope=="陆地" and map.land[t]!="水域"):
			sites.append(t)
	return sites


static func environment(map,t):
	if map.cells.has(t): return map.cells[t].environment.duplicate()
	var r = map.regions[map.index[t]]
	var k = 100.0/r.area
	return {"海拔":r.height_sum*k,"湿度":r.wet*k,"温度":r.temp*k,"山地":r.mountain*k,"森林":r.forest*k,
		"沿海":100 if r.coast else 0,"河流":100 if r.river else 0,"水面":100 if map.land[t]=="水域" else 0,
		"水深":map.deep.get(t,{}).get("depth",0)*.1,"封闭":0}


# 先向下取整，余下名额按小数部分分配。同余数按稳定编号，不依赖勾选顺序。
static func quotas(choices,count):
	var ids = choices.keys()
	ids.sort()
	var total = 0
	for id in ids: total+=int(choices[id].weight)
	var result = {}
	var remaining = count
	var remainders = {}
	for id in ids:
		var units = int(choices[id].weight)*count
		result[id] = floori(float(units)/total)
		remainders[id] = units%total
		remaining-=result[id]
	ids.sort_custom(func(a,b): return a<b if remainders[a]==remainders[b] else remainders[a]>remainders[b])
	for i in mini(remaining,ids.size()): result[ids[i]]+=1
	return result


static func _allows(limits,env):
	for key in limits:
		var v = clampf(env[key],0,100)
		if v<limits[key][0] or v>limits[key][1]: return false
	return true


# 概率模式按独立的种子顺序逐区抽取。减去最高分后再计算相对权重，避免大分数溢出。
static func _draw(map,recipe,scores,used):
	var order = {}
	for t in scores:
		order[t] = JSON.stringify([map.key,int(recipe.seed),"地区",t]).sha256_text()
	var regions = scores.keys()
	regions.sort_custom(func(a,b): return order[a]<order[b])
	var placed = {}
	for t in regions:
		var weights = scores[t]
		var best = -INF
		for id in weights:
			var choice = recipe.choices[id]
			for n in map.near[t]:
				if not placed.has(n): continue
				weights[id]+=choice.cluster if placed[n]==id else choice.neighbors.get(placed[n],0)
			best = maxf(best,weights[id])
		var total = 0.0
		for id in weights:
			weights[id] = recipe.choices[id].weight*pow(2.0,(weights[id]-best)/recipe.doubling)
			total+=weights[id]
		var roll = order[t].right(8).hex_to_int()/4294967296.0*total
		for id in weights:
			roll-=weights[id]
			if roll<0:
				placed[t] = id
				used[id]+=1
				break
	return _layout(map,recipe,placed,used)


static func _layout(map,recipe,placed,used):
	var layout = {"types":{},"sites":{}}
	var terrain = {}
	var definitions = recipe.types
	var old_ids = {}
	if map.frozen.has("tile_model") and Types.TERRAIN_PRESETS.any(func(k): return recipe.choices.has(k)):
		definitions = upgrade(recipe).types
		for id in definitions:
			if not recipe.types.has(id): old_ids[definitions[id].name.get_slice("地块",0)] = id
	for t in placed:
		var id = old_ids.get(placed[t],placed[t])
		terrain[t] = map.land[t]
		if id in Types.TERRAIN_PRESETS:
			terrain[t] = id
		elif definitions.has(id):
			var d = definitions[id]
			layout.types[id] = d
			layout.sites[t] = id
			if map.partition_space:
				terrain[t] = "水域" if Types.independent(d).params.surface=="水域" else Types.display_name(d)
			elif map.independent():
				terrain[t] = "水域" if map.land[t]=="水域" else Types.display_name(d)
			elif map.frozen.has("tile_model"):
				terrain[t] = Types.Bases.category(Types.Bases.resolve(map,t,d))
			elif not recipe.has("scope"): terrain[t] = d.get("base",map.land[t])
	return {"terrain":terrain,"biomes":layout if layout.sites else {},"counts":used,"paint":recipe.get("scope","陆地")=="陆地"}


# 全图配额只依赖编号和种子时，先分配作品。此处与地块分布编辑器共用评分和占位顺序。
static func can_preselect(recipe):
	if not recipe is Dictionary or recipe.has("basis") or recipe.get("version")!=1 or recipe.get("scope")!="全图": return false
	var choices = recipe.get("choices")
	if not choices is Dictionary or not choices or choices.has(NATURAL): return false
	for row in choices.values():
		if not row is Dictionary or row.get("cluster")!=0 or not row.get("formula") is String: return false
		for token in Formula.references().search_all(row.formula):
			if token.get_string()!="A.随机": return false
	return true


static func preselect(key,count,recipe):
	var issue = problem(recipe)
	if issue: return {"error":issue}
	if recipe.has("groups"):
		if count!=recipe.groups.total: return {"error":"生成分组总数与地图不符"}
		var resolved = Groups.instances(recipe.groups,recipe.types,key)
		return resolved.get("biomes",resolved)
	var sites = []
	for i in count: sites.append("区%03d" % (i+1))
	var result = _assign(null,key,recipe,sites)
	if result.has("error"): return result
	var types = {}
	for id in result.counts:
		if result.counts[id]: types[id] = Types.independent(recipe.types[id])
	return {"types":types,"sites":result.placed}


static func generate(map,recipe):
	var issue = problem(recipe)
	if issue: return {"error":issue}
	if recipe.has("groups"):
		if not map.partition_space or map.index.size()!=recipe.groups.total: return {"error":"请按生成分组重新划分空间"}
		var resolved = Groups.instances(recipe.groups,recipe.types,map.key)
		if resolved.has("error"): return resolved
		return _layout(map,recipe,resolved.biomes.sites,resolved.counts)
	var scope = recipe.get("scope","陆地")
	var sites = targets(map,scope)
	if not sites: return {"error":"当前底图没有符合范围的地块 · "+scope}
	if recipe.version==3: return _by_terrain(map,recipe,sites)
	var result = _assign(map,map.key,recipe,sites)
	if result.has("error") or recipe.version==2: return result
	return _layout(map,recipe,result.placed,result.counts)


static func _assign(map,key,recipe,sites):
	var quotas_by_type = quotas(recipe.choices,sites.size())
	var scores = {}
	var expressions = {}
	var used = {}
	for id in quotas_by_type:
		expressions[id] = code(recipe.choices[id].formula)
		used[id] = 0
	for t in sites:
		var env = environment(map,t) if map else {}
		scores[t] = {}
		for id in quotas_by_type:
			if recipe.version==2 and not _allows(recipe.choices[id].limits,env): continue
			var salt = JSON.stringify([key,int(recipe.seed),id,t]).sha256_text()
			env["随机"] = salt.left(8).hex_to_int()*100.0/4294967296.0
			var value = Formula.calc(expressions[id],{"A":env})
			if not is_finite(value) or absf(value)>1e9: return {"error":title(recipe,id)+"在"+t+"的评分除零或超限"}
			scores[t][id] = value if recipe.version==2 else value + salt.right(8).hex_to_int()*1e-15
		if not scores[t]: return {"error":t+"没有符合条件的地块。请放宽条件，或保留一种不限条件的地块。"}
	if recipe.version==2: return _draw(map,recipe,scores,used)
	if recipe.get("basis")=="area": return _area_layout(map,recipe,scores)
	var placed = {}
	# 按各类型的配额进度轮流占位。已分配的同类邻地给剩余候选地区加分。
	while scores:
		var pick = ""
		var first = INF
		for id in quotas_by_type:
			if used[id]>=quotas_by_type[id]: continue
			var order = (used[id]+0.5)/quotas_by_type[id]
			if order<first:
				first = order
				pick = id
		var best = ""
		var high = -INF
		for t in scores:
			if scores[t][pick]>high:
				best = t
				high = scores[t][pick]
		scores.erase(best)
		used[pick]+=1
		placed[best] = pick
		if not recipe.choices[pick].cluster: continue
		for neighbor in map.near[best]:
			if scores.has(neighbor): scores[neighbor][pick]+=recipe.choices[pick].cluster
	return {"placed":placed,"counts":used}

# 大地区优先填充，按剩余面积缺口选择地块。仅读已有地区，不改变划界。
static func _area_layout(map,recipe,scores):
	var areas = {}
	var total = 0
	for t in scores:
		areas[t] = map.district_area(t)
		total += areas[t]
	var remaining = quotas(recipe.choices,total)
	var ids = remaining.keys()
	ids.sort()
	var ordered = areas.keys()
	ordered.sort_custom(func(a,b):return areas[a]>areas[b] if areas[a]!=areas[b] else a<b)
	var placed = {}
	var counts = {}
	for id in ids: counts[id] = 0
	for t in ordered:
		var best = ids.front()
		# 优先避免超额。同样能容纳本区时再比较位置评分与已落位的邻地。
		var high = -INF
		var overflow = INF
		for id in ids:
			var excess = maxi(0,areas[t]-remaining[id])
			if excess>overflow: continue
			var score = scores[t][id]
			for neighbor in map.near[t]:
				if placed.get(neighbor)==id: score += recipe.choices[id].cluster
			if excess<overflow or score>high:
				best = id
				overflow = excess
				high = score
		placed[t] = best
		remaining[best] -= areas[t]
		counts[best] += 1
	return {"placed":placed,"counts":counts}
