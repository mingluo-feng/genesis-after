extends RefCounted
## 世界收录的开局只引用国家和资源编号。倍速、暂停年份、本国和能力规则不属于方案。
const WorldBasis = preload("res://simulation/economy/world_basis.gd")
const Packs = preload("res://simulation/countries/civilizations.gd")
const RUNTIME_FIELDS = ["roster","spacing","stock","capitals","origins","capital_map","origin_map","player","manual","speed","pause"]
const RIGHTS = {"allow_add":"增加国家","allow_remove":"移除国家","allow_sites":"调整出发地"}


static func unit(id):
	return "每人" if WorldBasis.STOCK.get(id,"").ends_with("PerPop") else "每国"


static func limit(id,row):
	if id in WorldBasis.STOCK: return 99
	return int(row.cap) if row.cap else 1000000


static func amount(plan,id):
	if id in WorldBasis.STOCK: return int(plan.stock[WorldBasis.STOCK[id]])
	return int(plan.basis.stores[id].start)


static func set_amount(plan,id,n):
	var value = clampi(int(n),0,limit(id,plan.basis.stores[id]))
	if id in WorldBasis.STOCK: plan.stock[WorldBasis.STOCK[id]] = float(value)
	else: plan.basis.stores[id].start = float(value)


static func amounts(plan):
	var result = {}
	for id in plan.basis.stores: result[id] = amount(plan,id)
	return result


static func capture(plan):
	var result = {"description":"","default":false,"roster":plan.roster.duplicate(),
		"spacing":int(plan.spacing),"stores":amounts(plan)}
	for key in RIGHTS: result[key] = true
	for key in ["capitals","origins"]:
		result[key] = {}
		for cid in plan.get(key,{}):
			if cid in result.roster: result[key][cid] = plan[key][cid]
	return result


# 只在创建新草稿和转换旧稿时生成首个方案。
static func ensure(plan):
	var collection = plan.get_or_add("collection",{})
	var entries = collection.get_or_add("opening",{})
	if not entries:
		var item = capture(plan)
		item.default = true
		entries["默认开局"] = item
	return entries


# 仅供转换器使用。旧试验只记名单和间距，已生效的模块设置在世界自身。
static func convert(plan):
	if not plan.get("collection",{}) is Dictionary or not plan.get("bundled") is Dictionary: return "旧世界目录无效"
	if not plan.get("roster") is Array or not plan.get("stock") is Dictionary or not plan.stock.has_all(WorldBasis.STOCK.values()) or not WorldBasis._whole(plan.get("spacing"),1,12): return "旧世界缺少开局数据"
	var collection = plan.get_or_add("collection",{})
	for field in ["capitals","origins"]:
		if not plan.get(field,{}) is Dictionary: return "旧世界出发地无效"
	for key in WorldBasis.STOCK.values():
		if not WorldBasis._whole(plan.stock[key],0,99): return "旧世界开局物资无效"
	if not collection.get("trial",{}) is Dictionary: return "旧试验目录无效"
	var issue = problem(collection.get("opening",{}),plan.bundled)
	if issue: return issue
	var entries = ensure(plan)
	for title in collection.get("trial",{}):
		var old = collection.trial[title]
		if not title is String or not old is Dictionary or not old.get("roster") is Array or not WorldBasis._whole(old.get("spacing"),1,12): return "无法转换旧试验 · "+str(title)
		var item = capture(plan)
		item.roster = old.roster.duplicate()
		item.spacing = int(old.spacing)
		item.capitals.clear()
		item.origins.clear()
		var name = unique_name(entries,title.strip_edges() if title.strip_edges() else "试验")
		entries[name] = item
	collection.erase("trial")
	collection.erase("rules")
	return problem(entries,plan.bundled)


# 世界文件只存方案。顶层的名单、选址、物资和玩家控制由运行草稿持有。
static func pack(plan):
	var result = plan.duplicate()
	result.collection = plan.get("collection",{}).duplicate(true)
	var entries = ensure(result)
	for field in RUNTIME_FIELDS: result.erase(field)
	for item in entries.values():
		for id in item.stores.keys():
			if not plan.basis.stores.has(id): item.stores.erase(id)
		for id in plan.basis.stores:
			if not item.stores.has(id): item.stores[id] = amount(plan,id)
	return result


static func unpack(plan):
	if RUNTIME_FIELDS.any(func(field):return plan.has(field)): return "世界包含旧版开局字段"
	var collection = plan.get("collection")
	if not collection is Dictionary or collection.has("rules") or collection.has("trial"): return "世界内容库格式无效"
	var entries = collection.get("opening")
	if not entries or not plan.get("bundled") is Dictionary: return "缺少开局方案或国家库"
	var issue = problem(entries,plan.bundled)
	if issue: return issue
	var item = entries[primary(entries)]
	if not item.stores.has_all(WorldBasis.STOCK.keys()): return "缺少开局物资"
	plan.stock = {}
	for id in WorldBasis.STOCK: plan.stock[WorldBasis.STOCK[id]] = float(item.stores[id])
	plan.spacing = float(item.spacing)
	plan.roster = item.roster.duplicate()
	for field in ["capitals","origins"]:
		if item[field]: plan[field] = item[field].duplicate()
	plan.speed = 1.0
	plan.pause = 0.0
	plan.player = ""
	plan.manual = false
	return ""


static func unique_name(entries,title):
	var name = title
	var n = 1
	while entries.has(name):
		n += 1
		name = title.left(18)+" · "+str(n)
	return name


# 从对局提取世界时，实际开局是新副本的默认方案，保留作者原有方案。
static func remember(plan,spec,selected=""):
	var entries = ensure(plan)
	var current = capture(plan)
	if current.capitals or current.origins: current.map_id = map_id(spec)
	var base = entries.get(selected,entries[primary(entries)])
	for flag in RIGHTS: current[flag] = base[flag]
	var matching = ""
	for title in entries:
		var item = entries[title]
		if (["roster","spacing","stores","capitals","origins","map_id"]+RIGHTS.keys()).all(func(k):return item.get(k)==current.get(k)):
			matching = title
			if title==selected or (not selected and item.default): break
	if not matching:
		matching = unique_name(entries,"本局开局")
		entries[matching] = current
	for title in entries: entries[title].default = title==matching


static func map_id(spec):
	# 地貌只决定显示。改色、换材质不能让已有首都和出发地失效。
	var geography = spec
	if spec.size() in [6,7]:
		geography = spec.duplicate(true)
		var layout = geography[5] if spec.size()==6 else geography[6].get("biomes",{})
		if layout is Dictionary:
			for tile in layout.get("types",{}).values():
				tile.get("drawing",{}).erase("visual")
	return JSON.stringify(JSON.parse_string(JSON.stringify(geography,"",false,true)),"",true,true).sha256_text()


static func default_roster(plan):
	var entries = plan.get("collection",{}).get("opening",{})
	if entries is Dictionary:
		for item in entries.values():
			if item is Dictionary and item.get("default")==true and item.get("roster") is Array: return item.roster
	return []


static func primary(items):
	for title in items:
		if items[title].default: return title
	return items.keys().front() if items else ""


static func apply_numbers(plan,item):
	plan.spacing = item.spacing
	for id in plan.basis.stores:
		if item.stores.has(id): set_amount(plan,id,item.stores[id])


static func apply(plan,item,spec):
	apply_numbers(plan,item)
	plan.roster = item.roster.duplicate()
	for key in ["capitals","origins"]: plan[key] = item[key].duplicate()
	plan.capital_map = spec
	plan.origin_map = spec
	if plan.player not in plan.roster:
		plan.player = ""
		plan.manual = false


static func permits(item,cid,on):
	return on==item.roster.has(cid) or item["allow_add" if on else "allow_remove"]


static func problem(items,countries):
	if not items is Dictionary: return "开局方案目录无效"
	var defaults = 0
	for title in items:
		var item = items[title]
		if not title is String or title.is_empty() or title.length()>24 or title.strip_edges().strip_escapes()!=title or not item is Dictionary:
			return "开局方案名称或内容无效"
		var prefix = "开局方案「%s」 · " % title
		for field in item:
			if field not in RIGHTS and field not in ["description","default","roster","spacing","stores","capitals","origins","map_id"]: return prefix+"未知设置"
		if not item.get("description") is String or item.description.length()>240 or not item.get("default") is bool:
			return prefix+"简介或默认标记无效"
		defaults += int(item.default)
		if item.has("map_id") and (not item.map_id is String or item.map_id.length()!=64): return prefix+"地图标记无效"
		for key in RIGHTS:
			if not item.get(key) is bool: return prefix+"缺少玩家权限"
		if not item.get("roster") is Array or item.roster.size()>512: return prefix+"名单无效"
		var seen = {}
		for cid in item.roster:
			if not (cid is String or cid is StringName) or not countries.has(cid) or seen.has(cid): return prefix+"国家重复或已移出本世界，请更新名单"
			if not countries[cid] is Dictionary: return prefix+"国家资料无效"
			seen[cid] = true
		for key in ["capitals","origins"]:
			if not item.get(key) is Dictionary: return prefix+"出发地无效"
			var used = {}
			for cid in item[key]:
				if not seen.has(cid) or not item[key][cid] is String or not item[key][cid]: return prefix+"出发地无效"
				if (key=="capitals")!=Packs.needs_capital(countries[cid]): return prefix+"国家类型和出发地不符，请重新选址"
				if key=="capitals" and used.has(item[key][cid]): return prefix+"多个国家指定了同一首都"
				used[item[key][cid]] = true
		if not WorldBasis._whole(item.get("spacing"),1,12) or not item.get("stores") is Dictionary or item.stores.size()>WorldBasis.LIMIT:
			return prefix+"间距或物资无效"
		for id in item.stores:
			if not WorldBasis._valid_id(id) or not WorldBasis._whole(item.stores[id],0,99 if id in WorldBasis.STOCK else 1000000):
				return prefix+"物资初值无效"
	if items and defaults!=1: return "请指定一个默认开局方案"
	return ""
