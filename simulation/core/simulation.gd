extends RefCounted
## 世界内核。国家与地图的模拟规则统一读取本项目的 data/atlas.json。

var cfg: Dictionary
var rules: Dictionary
var terrain: Dictionary
var order: Array
var catalog = Packs.catalog()
var capacity = 0
var world_setup := {}
# 仅供工坊提取原始作品。模拟、历史指纹和分支结算只读 world_setup。
var creation = {}
var world_id = "" # 本地世界归属，不参与模拟、随机序列和历史指纹。
const BehaviorYear = preload("res://simulation/entities/behavior_year.gd")
var entity_countries = []
const WonderBridge = preload("res://simulation/entities/wonder_bridge.gd")
const Wonders = WonderBridge.Wonders
var wonders
var country_templates = {}
const RegionWorld = preload("res://map/region_world.gd")
const SurfaceCycle = preload("res://simulation/tiles/surface_cycle.gd")
const EntityCatalog = preload("res://simulation/tiles/entities/catalog.gd")
const EntityMap = preload("res://simulation/tiles/entities/map_feed.gd")
var surface_cycle
var terrain_cycle
const TerrainCycle = preload("res://simulation/tiles/terrain_cycle.gd")
const Habitat = preload("res://simulation/tiles/habitat/habitat.gd")
var habitat
# 固定史书示例和翻译器校准样稿使用独立的模拟条件。
const Regional = preload("res://simulation/economy/regional_economy.gd")
const Evolution = Regional.Evolution
const Foundation = preload("res://simulation/evolution/foundation_year.gd")
var foundation_plan = {}
var foundation_decision = {}
var country_plans = {}
var country_state = {}
const Changes = preload("res://simulation/evolution/changes.gd")
var opening_evolution = {}
var evolution_state = {}
var evolution_plan = {}
const Automatic = preload("res://simulation/core/automatic.gd")
const Actions = preload("res://simulation/countries/regional_actions.gd")
const LocalRecord = preload("res://game/history/regional_record.gd")
const REGIONAL = "evolution-9"
const Genesis = preload("res://simulation/genesis/regional.gd")
var genesis
var local_state = {}
var annual = {}
var opening_state = {}
const LEGACY = "history-demo-7"
const FRONTIER = "evolution-4"
var geography = null
var races := {}
var reports := {}
var land := {}
var near := {}
var master: String
var turn := 1
var dice := 0
var roll_stream := ""
var nations := {}
var owners := {}
const Packs = preload("res://simulation/countries/civilizations.gd")
const Economy = preload("res://simulation/economy/economy.gd")
const Evidence = preload("res://game/history/event_evidence.gd")
var preferences = {}
var water_work = {}
var economy
var history := []
const Production = preload("res://simulation/economy/production.gd")
var production = Production.new()
const WorldBasis = preload("res://simulation/economy/world_basis.gd")
var basis = WorldBasis.new()
const SupplyTurn = preload("../decision/turn.gd")
var decision_index
var decision_reports = {}
var journal = preload("res://game/history/journal.gd").new()
var events := {}
var commands := []
var player := ""
var hand = null
var directive := {}
const Hand = preload("res://simulation/core/player_turn.gd")
var _generate_on_start = true


func _init(use_defaults = true):
	cfg = JSON.parse_string(FileAccess.get_file_as_string(Packs.Files.atlas()))
	economy = Economy.new(cfg)
	rules = cfg.rules
	terrain = cfg.terrain
	# 主菜单只需规则与名单。未指定地区底图的模拟在 start 收到种子后再生成。
	capacity = int(cfg.world_maps.regional.default_count)
	if use_defaults and not catalog.initial.is_empty() and not configure_templates(catalog.initial):
		push_error("初始国家名单无效")


func _build_regions(data):
	geography = data
	near = data.near.duplicate(true)
	land = data.land.duplicate()
	economy.region_params = {}
	if data.independent():
		for t in land: economy.region_params[t] = data.parameters(t)
	capacity = data.frozen.locations.size()
	if data.partition_space: capacity -= land.values().count("水域")


static func convert_world(plan):
	var issue = Production.convert(plan)
	if issue: return issue
	plan.basis = WorldBasis.upgrade(plan.get("basis",WorldBasis.defaults()))
	return WorldBasis.problem(plan.basis,plan.production)


# 先确定地形和起始物资，再按可用陆地校验参演名单。已开局的世界不可重新配置。
func set_world(options):
	if not options is Dictionary or not history.is_empty() or not races.is_empty():
		return false
	for field in options:
		if field not in ["basis","production","genesis","regions","spacing","stock","variant","action_rules","shared_traits","capitals","surface_cycle","entities","habitat","deep_rules","nutrition","wonders","entity_countries","tile_laws","evolution_traits","auto_policy","civil_laws","resource_mode","resource_links","resource_allocation"]:
			return false
	if options.has("production") and Production.problem(options.production): return false
	if options.has("basis") and WorldBasis.problem(options.basis,options.get("production",Production.defaults())): return false
	if options.has("genesis"):
		if Genesis.Pack.problem(options.genesis): return false
		options = options.duplicate()
		if options.genesis.traits.values().any(func(t):return t.has("auto_policy")):
			options.get_or_add("auto_policy",Automatic.defaults())
		options.genesis = JSON.parse_string(JSON.stringify(options.genesis))
	if Habitat.Supply.Allocation.problem(options.get("resource_allocation",{})): return false
	if Habitat.Links.problem(options.get("resource_links",{})): return false
	if options.get("resource_mode","skip") not in Habitat.RESOURCE_MODES: return false
	if options.has("auto_policy") and Automatic.problem(options.auto_policy): return false
	if options.has("entities") and EntityCatalog.problem(options.entities) != "": return false
	var surface_version = options.get("surface_cycle",SurfaceCycle.VERSION)
	if options.has("nutrition") and (options.nutrition != Regional.Nutrition.VERSION or options.get("surface_cycle") != SurfaceCycle.VERSION): return false
	var profile_limit = 4096 if options.has("surface_cycle") else 128
	if options.has("habitat") and Habitat.problem(options.habitat,profile_limit) != "": return false
	if options.has("deep_rules") and (options.has("habitat") or Habitat.problem(options.deep_rules,4096)!=""): return false
	if surface_version != SurfaceCycle.VERSION: return false
	if options.has("shared_traits") and not (options.shared_traits is bool and options.shared_traits): return false
	if options.has("action_rules") and not Actions.valid(options.action_rules): return false
	if options.get("variant","single") not in ["single","ruling"]: return false
	var spacing = options.get("spacing",cfg.start_spacing)
	if not _whole(spacing,1,12):
		return false
	var stock = options.get("stock",rules.STARTING_STOCK)
	if not stock is Dictionary or stock.size() != rules.STARTING_STOCK.size():
		return false
	for field in rules.STARTING_STOCK:
		if not _whole(stock.get(field),0,99):
			return false
	var data = options.get("regions")
	if not data is RegionWorld:
		var saved = data
		data = RegionWorld.new()
		if not data.restore(saved):
			return false
	if data.frozen.is_empty():
		return false
	if options.has("civil_laws"):
		if not options.civil_laws is Dictionary: return false
		var source = JSON.stringify(options.civil_laws)
		if source.to_utf8_buffer().size()>Evolution.PackIO.MAX_BYTES: return false
		options = options.duplicate()
		options.civil_laws = JSON.parse_string(source)
	if options.has("evolution_traits"):
		if not options.evolution_traits is Dictionary: return false
		var parsed = Evolution.PackIO.parse(JSON.stringify(options.evolution_traits))
		if not parsed.ok: return false
		options = options.duplicate()
		options.evolution_traits = parsed.pack
	if data.frozen.has("tile_model") and not options.has("tile_laws") and data.frozen.biomes.types.values().any(
			func(d):return d.attributes or d.rules or d.get("features",[]) or d.get("impacts",[])):
		var biomes = data.frozen.biomes
		var pack = SurfaceCycle.SurfaceWorld.Native.build(data)
		RegionWorld.Types.bind_initial(pack,RegionWorld.Types.initial_fields(biomes,{}))
		if RegionWorld.Types.attach(pack,biomes): return false
		options = options.duplicate()
		options.tile_laws = pack
	if options.has("tile_laws"):
		if surface_version != SurfaceCycle.VERSION or SurfaceCycle.Laws.problem(options.tile_laws,data): return false
		# 采用与存档一致的数字精度，保证首局、读档和分支从同一初值开始。
		options = options.duplicate()
		options.tile_laws = JSON.parse_string(JSON.stringify(SurfaceCycle.Laws.P.upgrade(options.tile_laws)))
	if options.has("wonders"):
		if Wonders.problem(options.wonders,data.land): return false
		options = options.duplicate()
		options.wonders = JSON.parse_string(JSON.stringify(options.wonders))
	if options.has("entity_countries") and not BehaviorYear.valid(options.entity_countries,data): return false
	for entry in options.get("entity_countries",[]):
		if not entry.has("template"): continue
		if Packs.problem(entry.template,catalog.templates.keys()) or not entry.template.has("entity_rules"): return false
		if Packs.needs_capital(entry.template): return false
		if JSON.stringify(Packs.Behavior.from_country(entry.template)) != JSON.stringify(entry.rules): return false
	if options.has("deep_rules") and data.frozen.get("waters")!=RegionWorld.Deep.VERSION: return false
	if data.deep and options.has("surface_cycle") and not options.has("deep_rules") and not options.has("habitat"): return false
	var capitals = options.get("capitals",{})
	if not capitals is Dictionary or capitals.size() > data.frozen.locations.size():
		return false
	var occupied = {}
	for cid in capitals:
		var site = capitals[cid]
		if not cid is String or not site is String or not data.land.has(site) or data.is_water(site) or occupied.has(site):
			return false
		occupied[site] = true
	_build_regions(data)
	_generate_on_start = false
	options = options.duplicate()
	options.regions = data.frozen
	world_setup = options.duplicate(true)
	if options.has("production"): world_setup.production = JSON.parse_string(JSON.stringify(options.production))
	if options.has("basis"): world_setup.basis = WorldBasis.upgrade(JSON.parse_string(JSON.stringify(options.basis)))
	basis = WorldBasis.new(world_setup.get("basis",WorldBasis.defaults()))
	production = Production.new(world_setup.get("production",Production.defaults()))
	if options.has("entity_countries"): world_setup.entity_countries = BehaviorYear.freeze(options.entity_countries)
	if options.has("auto_policy"): world_setup.auto_policy = EntityCatalog.unfreeze(options.auto_policy)
	if options.has("entities"): world_setup.entities = EntityCatalog.unfreeze(options.entities)
	if options.has("habitat"): world_setup.habitat = EntityCatalog.unfreeze(options.habitat)
	if options.has("deep_rules"): world_setup.deep_rules = EntityCatalog.unfreeze(options.deep_rules)
	if options.has("spacing"):
		world_setup.spacing = int(spacing)
	if options.has("stock"):
		for field in stock:
			world_setup.stock[field] = float(stock[field])
	return true


func _whole(value,low,high):
	return (value is float or value is int) and value >= low and value <= high and value == int(value)


func configure_templates(ids):
	var roster = {}
	var extra = {}
	for cid in ids:
		if not catalog.templates.has(cid):
			if not extra: extra = Packs.with_entities()
			if not extra.has(cid): return false
			roster[cid] = extra[cid]
		else: roster[cid] = Packs.builtin(cid)
	return configure(roster,ids)


func configure(roster, sequence = null):
	if not roster is Dictionary or (roster.is_empty() and not has_wonders()) or not history.is_empty():
		return false
	if sequence == null:
		sequence = roster.keys()
	if not sequence is Array or sequence.size() != roster.size():
		return false
	if not roster.has_all(world_setup.get("capitals",{}).keys()):
		return false
	var templates = catalog.templates.keys()
	var seen = {}
	var settled = []
	for cid in sequence:
		if not cid is String or seen.has(cid) or not roster.get(cid) is Dictionary or roster[cid].get("id")!=cid:
			return false
		if Packs.problem(roster.get(cid),templates) != "":
			return false
		seen[cid] = true
		if Packs.needs_capital(roster[cid]): settled.append(cid)
	if (settled.is_empty() and not has_wonders()) or settled.size() > capacity: return false
	for cid in world_setup.get("capitals",{}):
		if cid not in settled: return false
	var plan = {}
	var foundation = {}
	var participants = {}
	for cid in settled: participants[cid] = roster[cid]
	var traits = world_setup.get("evolution_traits",{})
	if traits or world_setup.has("civil_laws"):
		var hosts = Evolution.registry(geography,participants)
		if world_setup.has("civil_laws"):
			foundation = Foundation.F.prepare(world_setup.civil_laws,hosts,traits)
			if not foundation.ok: return false
			plan = foundation.extra
		else:
			plan = Evolution.compile_for(hosts,traits)
			if not plan.ok: return false
			plan.definitions = traits
	foundation_plan = foundation
	opening_evolution = plan
	evolution_plan = plan
	country_templates = roster.duplicate(true)
	for entry in world_setup.get("entity_countries",[]):
		if entry.has("template"): country_templates[entry.template.id] = entry.template
	country_plans.clear()
	for cid in country_templates:
		var template = country_templates[cid]
		if template.has("country_base"): country_plans[cid] = Packs.Base.compile_pack(template.country_base)
	# 行动轮序只包含建都的国家。完整国家名单同时供实体结算和地图使用。
	order = settled
	races = {}
	for cid in order: races[cid] = country_templates[cid]
	reports.clear()
	preferences.clear()
	cfg.industries = {}
	cfg.policies = {}
	cfg.colors = []
	for cid in order:
		var p = races[cid]
		preferences[cid] = Packs.preferences(p)
		# JSON 读入的数字为浮点数。编辑器直接传入的整数也统一格式，保证读档指纹相同。
		for key in Packs.STATS:
			p.stats[key] = float(p.stats[key])
		for id in Packs.PRIORITIES:
			if p.stats[id]>Regional.Growth.LIMIT: p.stats[id] = float(basis.initial(p,id)) if basis.skills.has(id) else 0.0
		var target = production.target(p.industries)
		if world_setup.has("production"): p.industries = production.preferences(target)
		elif p.industries is Array: p.industries = target.map(func(n): return float(n))
		cfg.industries[cid] = target.map(func(n): return float(n))
		cfg.policies[cid] = p.policy if basis.favorite(p.policy)==p.policy[2] else Packs.make_policy(p.policy[1],"")
		cfg.colors.append(p.color)
		reports[cid] = Packs.reports(p,templates)
	return true


func starting_sites(key,sequence):
	var count = sequence.size()
	if not geography or count <= 0 or count > capacity:
		return []
	var fixed = {}
	var capitals = world_setup.get("capitals",{})
	for i in count:
		if capitals.has(sequence[i]):
			fixed[i] = capitals[sequence[i]]
	return geography.sites(key,count,world_setup.get("spacing",cfg.start_spacing),fixed)


func use_history_demo_stats():
	# 固定样例沿用原始五国属性。真实存档与分支从各自的封存数据恢复。
	for cid in order:
		if catalog.history_demo.stats.has(cid):
			races[cid].stats = catalog.history_demo.stats[cid].duplicate()


func start_history_demo():
	# 史书示例与旧版的战报编号、地名逐条对应。
	use_history_demo_stats()
	cfg.rules_version = LEGACY
	start(catalog.history_demo.seed)


func rebuild_decision_index():
	decision_index = SupplyTurn.Choice.Catalog.new(basis,production,basis.decision,foundation_plan,world_setup.get("genesis",{}),evolution_plan) if basis.decision else null


func initial_action_points():
	return int(rules.defaultActionPoints)


func start(key: String):
	# 新基底可定义基础行动力，旧自建模板仍使用本局默认值。
	if cfg.rules_version == REGIONAL:
		for cid in order:
			races[cid].stats.ap = float(Packs.Base.Core.opening_ap(races[cid],initial_action_points()))
	_begin(key,true)


# 读档与历史分支只读开局规则，未记录地区行动力规则的旧局仍使用固定值。
func start_recorded(key: String):
	_begin(key,false)


func _begin(key,fresh):
	if terrain_cycle: _build_regions(terrain_cycle.base)
	terrain_cycle = null
	var count = 60 if cfg.rules_version == LEGACY else int(cfg.world_maps.regional.default_count)
	if _generate_on_start and (not geography or geography.key != key or capacity != count):
		var regional = cfg.world_maps.regional
		var data = RegionWorld.new()
		if fresh and cfg.rules_version==REGIONAL:
			data.build_tiles(key,int(regional.sea),int(regional.hills),count,regional)
		else: data.build_legacy(key,int(regional.sea),int(regional.hills),count,regional)
		_build_regions(data)
		world_setup = {"regions":data.frozen}
	if cfg.rules_version == REGIONAL:
		world_setup.get_or_add("production",Production.defaults())
		world_setup.get_or_add("basis",WorldBasis.defaults())
		for cid in order: races[cid].industries = production.preferences(cfg.industries[cid])
	if fresh and cfg.rules_version == REGIONAL:
		geography.enable_waters()
		_build_regions(geography)
		world_setup.regions = geography.frozen
		assert(Actions.valid(rules.regionalActions))
		world_setup.action_rules = rules.regionalActions.duplicate(true)
		world_setup.shared_traits = true
		world_setup.surface_cycle = SurfaceCycle.VERSION
		world_setup.nutrition = Regional.Nutrition.VERSION
		if world_setup.has("habitat") and not world_setup.has("auto_policy"):
			world_setup.auto_policy = EntityCatalog.unfreeze(Automatic.defaults())
		# 有首都的国家也能装备实体特性，初始位置取该国首都。
		var sites = starting_sites(key,order)
		for cid in country_templates:
			var p = country_templates[cid]
			if not p.has("entity_rules"): continue
			var component = Packs.Behavior.from_country(p)
			var t = sites[order.find(cid)] if cid in order else BehaviorYear.origin(geography,cid)
			var units = Packs.Behavior.starting_units(component,geography.district_area(t))
			var entry = {"rules":component,"place":t,"units":units}
			if cid not in order: entry.template = p
			var rows = world_setup.get_or_add("entity_countries",[])
			if not rows.any(func(row): return row.rules.country.id == p.id):
				rows.append(BehaviorYear.freeze([entry]).front())
		# 旧回放没有这份名单，仍按当时的接触规则重演。
		for entry in world_setup.get("entity_countries",[]):
			if entry.rules.has("contact"):
				entry.bodiless = Regional.Residents.bodiless_species(races)
		# 只在新局合并种族资料。即使不开舒适度模拟，也封存深海生存条件。
		if world_setup.has("habitat") or geography.deep:
			var slot = "habitat" if world_setup.has("habitat") else "deep_rules"
			var merged = Regional.Residents.environment(races,world_setup.get(slot,{}))
			world_setup[slot] = EntityCatalog.unfreeze(merged)
	if world_setup.has("surface_cycle") and not world_setup.has("tile_laws"):
		var standard = SurfaceCycle.SurfaceWorld.Native.build(geography)
		world_setup.tile_laws = JSON.parse_string(JSON.stringify(standard))
	master = key
	journal.begin(key,cfg.rules_version,races,order,world_setup)
	dice = 0
	roll_stream = ""
	turn = 1
	commands.clear()
	evolution_state = {}
	evolution_plan = opening_evolution
	rebuild_decision_index()
	foundation_decision = {}
	decision_reports.clear()
	player = ""
	hand = null
	directive.clear()
	history.clear()
	owners.clear()
	nations.clear()
	events.clear()
	var capitals = starting_sites(key,order)
	annual = {}
	local_state = Regional.found(self,capitals,world_setup.get("stock",rules.STARTING_STOCK)) if cfg.rules_version == REGIONAL else {}
	genesis = null
	if local_state and world_setup.has("genesis"):
		genesis = Genesis.new()
		genesis.found(self)
	if foundation_plan: local_state.foundation = Foundation.initial(local_state,foundation_plan)
	water_work = {}
	if local_state and geography.frozen.has("waters"):
		if geography.deep:
			var profiles = world_setup.get("habitat",world_setup.get("deep_rules",{})).get("profiles",{})
			for t in geography.deep:
				var allowed = {}
				for sid in local_state.species:
					if profiles and Habitat.can_live_deep(profiles,sid,geography.deep[t].water_pressure):
						allowed[sid] = true
				local_state.tiles[t].deep_allowed = allowed
		var rates = Regional.Growth.Traits.terrain_options(local_state).work_by_terrain
		water_work = rates if geography.independent() else rates.get(RegionWorld.TERRAIN["水域"],{})
	surface_cycle = null
	habitat = null
	entity_countries = []
	wonders = Wonders.new(world_setup.wonders) if has_wonders() else null
	country_state = Packs.Base.initial(country_plans)
	if local_state and world_setup.has("surface_cycle"):
		surface_cycle = SurfaceCycle.new(geography,local_state,world_setup.get("entities",{}),world_setup.surface_cycle,
			world_setup.get("tile_laws",{}),world_setup.get("entity_countries",[]))
		if world_setup.has("habitat"):
			# 法则包接管常规迁居。旧版包只避荒，两版都保留环境读数和适居限制。
			var policy = {} if foundation_plan else world_setup.get("auto_policy",{})
			habitat = Habitat.new(geography,surface_cycle,world_setup.habitat,policy,
				world_setup.get("resource_mode","skip"),world_setup.get("resource_links",{}),local_state,
				world_setup.get("resource_allocation",{}))
		if geography.frozen.has("biomes"):
			var cycle = TerrainCycle.new(geography,world_setup.tile_laws,local_state)
			if cycle.bindings or surface_cycle.law_system.basin_neighbors: terrain_cycle = cycle
		if world_setup.has("entity_countries"): entity_countries = BehaviorYear.start(self)
		var feedback = Packs.Species.Feedback.new()
		for p in races.values():
			feedback.register("国家",p.id,p.name,p)
			var profiles = Regional.Residents.profiles(p)
			for sid in profiles: feedback.register("种族",sid,profiles[sid].name,profiles[sid])
		for entry in world_setup.get("entity_countries",[]):
			var actor = entry.rules.country
			feedback.register("实体",actor.id,actor.name,entry.rules)
		if feedback.plans.values().any(func(group):return not group.is_empty()): surface_cycle.feedback = feedback
	for i in order.size():
		var cid = order[i]
		var t = capitals[i]
		var c = races[cid].stats.duplicate()
		if cfg.rules_version != LEGACY:
			c.return_after = {}
		var stock = world_setup.get("stock",rules.STARTING_STOCK)
		var upgrade = _upgrade(cid)
		c.merge({"id":cid, "name":races[cid].name, "land":[t], "base":c.pop,
			"food":stock.foodPerPop*c.pop, "ore":stock.ore, "beast":stock.beast,
			"moves":c.ap, "points":upgrade.total, "explored":{}})
		owners[t] = cid
		var target = cfg.industries[cid].duplicate()
		c.merge({"target":target, "shares":target.duplicate(), "efficiency":cfg.economy.efficiency,
			"research":0, "level":0, "deaths":0, "waste":0, "balance":{}, "turn":0})
		nations[cid] = c
		events[cid] = ["定都于%s%s" % [t,site_label(t)]]
		if local_state:
			if foundation_plan and foundation_plan.design.waiting.has(cid):
				Foundation.Life.register(self,c,t)
			c.housing = int(local_state.countries[cid].housing)
			c.investments = []
			if not basis.standard:
				basis.initialize(c,races[cid])
				if basis.custom_growth:
					for field in ["rule","tech","culture"]: c[field] = local_state.countries[cid][field]
				c.level = economy.p.discoveries.filter(func(n):return c.research>=n).size()
			Regional.sync(local_state,c,self)
			c.base = c.capacity
		if c.has("awaiting"):
			events[cid] = ["待建国 · "+t]
			journal.note(cid,"custom","setup","system",{"summary":events[cid][0],"region":t,
				"terrain":site_label(t),"pop":0,"land":0,"food":0,"ore":0,"shares":c.shares},"",{"inputs":{"awaiting":t}})
			continue
		var entry = {"region":t,"terrain":site_label(t),"pop":c.pop,
			"food":c.food,"ore":c.ore,"shares":c.shares,"land":1}
		journal.note(cid,"founded","setup","system",entry,"",Evidence.opening(c,stock,_cap(c),upgrade,t,site_label(t),basis.skills,basis.product_labels))
	opening_state = local_state.duplicate(true)
	_record()


func _roll(tag, sides):
	dice += 1
	var payload = "%s|turn:%d|die:%d|tag:%s" % [master,turn,dice,tag]
	# 仅显式另掷的分支携带新骰序。地图、平局排序和普通回放沿用原种子。
	if roll_stream: payload += "|stream:"+roll_stream
	var hash_text = payload.sha256_text()
	var n = hash_text.left(8).hex_to_int()
	var domain = 1 << 32
	if n >= domain - domain % int(sides):
		n = hash_text.substr(8,8).hex_to_int()
	return n % int(sides) + 1


func _upgrade(cid):
	if local_state:
		return Regional.Growth.issue(local_state,cid)
	var roll = _roll("upgrade:"+cid,rules.upgradeDice)
	return {"draw":dice,"die":rules.upgradeDice,"roll":roll,"bonus":rules.upgradeBonus,"total":roll+rules.upgradeBonus}


func _support(cid, t, contributors=null):
	var value = 0
	for adj in near[t]:
		if owners.has(adj):
			var delta = 1 if owners[adj] == cid else -1
			value += delta
			if contributors != null:
				contributors.append({"region":adj,"country":owners[adj],"delta":delta})
	return value


func _cap(c):
	if c.has("capacity"): return c.capacity
	var cap = c.base
	for threshold in rules.ruleLayers:
		cap += int(c.rule >= threshold)
	return cap


func _invest(c, stat, amount,decision,actor="ai"):
	if not stat is String or not basis.skills.has(stat) or amount<=0: return false
	var row = basis.skills[stat]
	var cost = amount*int(row.cost)
	if not row.enabled or cost>c.points or (local_state and basis.level(c,stat)+amount>row.cap):
		return false
	if not local_state and stat == "culture" and uses_culture() and c.culture+amount > rules.culture.limit:
		return false
	var housing_level = stat=="pop" and not local_state.is_empty()
	if local_state:
		var skill = "housing" if stat == "pop" else stat
		for i in amount: c.investments.append(skill)
	var old_limit = _cap(c)
	var before = old_limit if stat == "pop" and not housing_level else basis.level(c,stat)
	c.points -= cost
	if stat == "pop":
		if local_state:
			c.housing += amount
		else: c.base += amount
	elif stat in WorldBasis.SKILLS:
		c[stat] += amount
	else:
		c.abilities[stat] += amount
	var after = _cap(c) if stat == "pop" and not housing_level else basis.level(c,stat)
	if housing_level: stat = "housing"
	var data = {"stat":stat,"cost":cost,"before":before,"after":after}
	if row.name!=WorldBasis.SKILLS.get(stat,""): data.title = row.name
	journal.note(c.id,"invest","action",actor,data,"",Evidence.investment(c,stat,cost,before,after,old_limit,_cap(c),decision,data.get("title","")))
	return true


static func field_verdict(target,roll,attempt,rule):
	# 探索次数保底只在通常判定未通过时改变结果。扩张没有次数保底。
	if target >= rule.autoSuccessAt:
		return {"success":true,"reason":"auto_success"}
	if roll <= target and roll != rule.autoFail:
		return {"success":true,"reason":"roll"}
	if attempt > 0 and attempt >= rule.exploreGuaranteedAt:
		return {"success":true,"reason":"guarantee"}
	return {"success":false,"reason":"auto_fail" if roll == rule.autoFail else "above_target"}


# 国家方针只取较高一项。劳动效率来自实际装配的种族特性，混居按人数加权。
func water_terms(cid,people,t="",conditions=null,action={}):
	var p = rules.waters
	if action: p = p.merged({"tech":action.threshold,"expandFood":action.sea_food,"sourcePopulation":action.source},true)
	var policy = p.coastalDiscount if preferences[cid].get("coastal",false) else 0
	if cfg.policies[cid][1] == "水域": policy = maxf(policy,p.waterPolicyDiscount)
	var population = 0
	var work = 0
	for sid in people:
		population += people[sid]
		var rates = water_work.get(geography.frozen.biomes.sites.get(t,""),{}) if geography.independent() else water_work
		work += people[sid]*(rates.get(sid,100)-100)
	var residents = roundi(p.workWeight*work/maxi(1,population))
	var view = habitat.current if habitat and conditions == null else conditions
	var burden = habitat.sea_cost(view[t],people) if habitat and view and view.has(t) else 0
	var factor = clampf(100-policy-residents+burden,25,150)/100.0
	var terms = {"policy":int(policy),"residents":residents,"population":population,
		"tech":maxi(1,roundi(p.tech*factor)),"food":maxi(1,roundi(p.expandFood*factor)),
		"sourcePopulation":maxi(4,roundi(p.sourcePopulation*factor)),
		"extraRisk":roundi(p.extraRisk*factor),"priority":roundi(p.withdrawalPriority*factor)}
	if habitat and t: terms.environment = burden
	return terms


# 回看只重建所选年度的像素，绝不把历史地图写回当前世界。
func geography_at(frame,cached=null):
	if not terrain_cycle: return geography
	var page = frame.get("terrain",{})
	var shifts = page.get("shifts",{})
	var closed = page.get("closed",{})
	for candidate in [geography,terrain_cycle.base,cached]:
		if candidate and candidate.shifts==shifts and candidate.closed==closed: return candidate
	return TerrainCycle.Terrain.build(terrain_cycle.base,shifts,closed)


func deep_access(map,t):
	var allowed = {}
	var profiles = world_setup.get("habitat",world_setup.get("deep_rules",{})).get("profiles",{})
	for sid in local_state.species:
		if profiles and Habitat.can_live_deep(profiles,sid,map.deep[t].water_pressure): allowed[sid] = true
	return allowed


func voyage(c,t,tiles=null,conditions=null,view=null,action={}):
	if tiles == null: tiles = local_state.tiles
	var map = view if view else geography
	var adjacent = map.routes.get(t,map.near[t]) if view else near[t]
	var origin = Regional.expedition_source(tiles,c,t,adjacent)
	var party = {}
	if map.deep.has(t):
		var allowed = deep_access(map,t) if view else local_state.tiles[t].deep_allowed
		if habitat:
			var e = (habitat.current if conditions==null else conditions)[t]
			allowed = allowed.duplicate()
			for sid in allowed.keys():
				if not habitat.assess(sid,e,basis.effect(c,"aid")).settle: allowed.erase(sid)
		party = RegionWorld.Deep.source(tiles,c,adjacent,allowed)
		origin = party.origin
	var terms = water_terms(c.id,tiles[origin].people if origin else {},t,conditions,action)
	if party:
		terms.deep = true
		terms.pressure = map.deep[t].water_pressure
		terms.available = party.available
		terms.groups = party.groups
	terms.origin = origin
	return terms


func water_problem(c,kind,t,action={},terms={}):
	var p = terms if terms else voyage(c,t)
	if action:
		if action.threshold and basis.effect(c,action.sea_metric)<p.tech:
			return "%s 需达到 %d"%[basis.fields[action.sea_metric],p.tech]
	elif basis.effect(c,"voyage") < p.tech: return ("出海能力需达到 %d" if basis.programs.has("voyage") else "出海需要科技 %d") % p.tech
	if kind == "explore": return ""
	if p.get("deep",false) and p.available<4: return "深海水压 %d，需至少 4 名可在此定居的居民" % p.pressure
	if (not action or action.sea_food) and c.food < p.food: return ("进入海区需要 %d 粮" if action else "海区扩张需要 %d 粮") % p.food
	if p.population < p.sourcePopulation: return "出发地需有 %d 人" % p.sourcePopulation
	if habitat and not p.get("deep",false):
		var groups = habitat.eligible(local_state,c.id,t,local_state.tiles[p.origin].people)
		if groups.values().reduce(func(a,b):return a+b,0)<4: return "出发地适应这片海区的居民不足 4 人"
	return ""


func _field(c, kind, t,choice,actor="ai"):
	var party = {}
	var cost = rules.cost[kind]
	var sea = voyage(c,t) if geography.is_water(t) else {}
	if sea and kind == "expand": cost = cost.merged({"food":sea.food},true)
	var before = {"pop":c.pop,"food":c.food,"ore":c.ore,"beast":c.beast,"land":c.land.size(),"moves":c.moves}
	c.moves -= cost.ap
	var roll = _roll(kind+":"+c.id+":"+t,rules.die)
	var scouting = kind == "explore"
	var stat = "tech" if scouting else "rule"
	var contributors = []
	var modifier = c.explored.get(t,0) if scouting else _support(c.id,t,contributors)
	var base = basis.effect(c,kind)
	var target = base+modifier
	var attempt = modifier+1 if scouting else 0
	var verdict = field_verdict(target,roll,attempt,rules)
	var success = verdict.success
	var check = {"version":cfg.rules_version,"stat":stat,"base":base,"modifier":modifier,
		"die":rules.die,"draw":dice,"autoSuccessAt":rules.autoSuccessAt,"autoFail":rules.autoFail,
		"reason":verdict.reason,"cost":cost,"owner":owners.get(t,"")}
	if basis.programs.has(kind):
		check.formula = basis.effects[kind]
		check.levels = basis.inputs(c,kind)
	if sea: check.voyage = sea
	if scouting:
		check.attempt = attempt
		check.exploreGuaranteedAt = rules.exploreGuaranteedAt
		c.explored[t] = attempt
		if success:
			var goods = {}
			if geography.independent():
				var p = geography.parameters(t)
				for key in ["food","ore","beast"]:
					if p[key]: goods[key] = int(p[key])
			else: goods = terrain[land[t]]["yield"]
			check.goods = goods
			check.multiplier = rules.exploreRewardMultiplier
			for res in goods:
				var amount = goods[res]*rules.exploreRewardMultiplier
				if local_state and res == "food": Regional.food(local_state,c,amount)
				else: c[res] += amount
		else:
			if local_state: Regional.expedition(local_state,c,"",party)
			else: c.pop -= cost.pop
	else:
		check.neighbors = contributors
		if local_state: Regional.food(local_state,c,-cost.food)
		else: c.food -= cost.food
		if success:
			if local_state:
				Regional.transfer(local_state,t,c.id)
				check.settlers = Regional.expedition(local_state,c,t,party,habitat,sea)
			else: c.pop -= cost.pop
			owners[t] = c.id
			c.land.append(t)
	if local_state:
		before.limit = c.capacity
		Regional.sync(local_state,c,self)
	var verb = "探索" if scouting else "扩张"
	var result = "%s%s%s%s" % [verb,t,site_label(t),"成功" if success else "失败"]
	events[c.id].append(result)
	var data = {"region":t,"terrain":site_label(t),"roll":roll,
		"target":target,"success":success,"ap":cost.ap,"before":before,"check":check,
		"after":{"pop":c.pop,"food":c.food,"ore":c.ore,"beast":c.beast,"land":c.land.size(),"moves":c.moves}}
	if local_state: data.after.limit = c.capacity
	var id = journal.note(c.id,kind,"action",actor,data,"",Evidence.field(c.id,kind,data,choice))
	if party: journal.expeditions[id] = party


# 行动只读上次提交的自然存量。生产、适应另用当年统一预报。
func site_label(t):
	if surface_cycle and surface_cycle.state.tiles.has(t):
		var n = surface_cycle.state.tiles[t].nature
		if surface_cycle.state.tiles[t].get("basin",{}).get("closed",false): return "淹没区"
		if n.has("trees"): return RegionWorld.Types.Readings.vegetation(n.canopy,n.grass_cover)
	return land[t]


func supports_site(t,role):
	if surface_cycle and surface_cycle.state.tiles.get(t,{}).get("basin",{}).get("closed",false): return false
	if role=="森林" and surface_cycle and surface_cycle.state.tiles.has(t):
		var n = surface_cycle.state.tiles[t].nature
		if n.has("trees"): return n.canopy>=500
	return geography.supports(t,role)


func _rank(c, t, need,preference,site={}):
	var preferred = int(supports_site(t,cfg.policies[c.id][1]))
	var support = _support(c.id,t)
	var coast = preference.get("coastal",false) and geography.regions[geography.index[t]].coast
	var rank = Automatic.site_rank(Automatic.active(self),site,supports_site(t,need)) if site else [int(supports_site(t,need))]
	rank.append(int(coast))
	rank.append_array([support,preferred] if preference.get("support_first",false) else [preferred,support])
	rank.append(("%s|%s|%d|%s" % [master,c.id,turn,t]).sha256_text())
	return rank


func _site_choice(c,kind,eligible,best,need,ratings={}):
	var traits = {}
	var neighbors = []
	var support = _support(c.id,best,neighbors)
	var sites = {}
	for t in eligible:
		sites[t] = {"terrain":site_label(t),"coastal":geography.regions[geography.index[t]].coast,
			"support":support if t == best else _support(c.id,t)}
		if ratings.has(t): sites[t].fit = ratings[t]
	# 只在本次合格候选中去掉一个偏好，沿用原定的平局顺序，不再掷骰。
	for key in preferences[c.id]:
		var without = preferences[c.id].duplicate()
		without.erase(key)
		var other = ""
		var score = []
		for t in eligible:
			var rank = _rank(c,t,need,without,ratings.get(t,{}))
			if other == "" or rank > score:
				other = t
				score = rank
		traits[key] = {"without":other,"changed":best != other}
	var choice = {"need":need,"preferred":cfg.policies[c.id][1],"eligible":sites,
		"coastal":geography.regions[geography.index[best]].coast,"support":support,"traits":traits}
	if ratings: choice.site_order = Automatic.active(self).site
	if kind == "explore":
		choice.neighbors = neighbors
	return choice


# 从首都逐层铺开。只撤出树的末端，余下每区仍有一条通往首都的路。
func _outpost(c,forced):
	var capital = c.land[0]
	var distance = {capital:0}
	var parents = {}
	var queue = [capital]
	var sources = {"平原":0,"山地":0}
	var i = 0
	while i < queue.size():
		var t = queue[i]
		i += 1
		for role in sources:
			if supports_site(t,role): sources[role]+=1
		for n in near[t]:
			if owners.get(n) == c.id and not distance.has(n):
				distance[n] = distance[t]+1
				parents[t] = true
				queue.append(n)
	var best = {}
	var rank = []
	var since = maxi(0,turn-int(rules.frontier.holdYears))
	for t in queue:
		if local_state and c.pop and Regional.Growth._population(local_state.tiles[t]) == c.pop: continue
		if t == capital or parents.has(t):
			continue
		# 上年末已经入册。普通撤守还要求此前连续持有，避免刚入册就反复易主。
		if not forced:
			var recent = false
			for year in range(since,turn-1):
				if history[year].owners.get(t) != c.id:
					recent = true
					break
			if recent: continue
		var support = 0
		var rivals = []
		var parties = [c.id]
		for n in near[t]:
			var other = owners.get(n)
			if other == c.id:
				support += 1
			elif other and nations[other].pop > 0:
				rivals.append(n)
				if other not in parties: parties.append(other)
		if not forced and support == near[t].size() and not geography.regions[geography.index[t]].coast:
			continue
		# 优先保住最后的粮田和矿源，再比较外部压力、补给距离和本国支援。
		var vital = false
		for role in sources:
			if sources[role]==1 and supports_site(t,role): vital = true
		var pressure = distance[t]+2*rivals.size()-support
		var sea = water_terms(c.id,local_state.tiles[t].people,t) if geography.is_water(t) else {}
		if sea: pressure += sea.priority
		var score = [int(not vital),pressure,distance[t],t]
		if foundation_plan and not foundation_plan.legacy:
			var points = Foundation.site_score(self,c,t,"retreat",distance[t],sea.get("priority",0))
			if points==null: continue
			score = [points,t]
		if not best or score > rank:
			best = {"region":t,"distance":distance[t],"rivals":rivals,"support":support,"parties":parties}
			if sea: best.waters = sea
			rank = score
	return best


func uses_culture():
	return cfg.rules_version not in [LEGACY,FRONTIER]


func culture_reduction(value):
	return mini(value,rules.culture.limit) * int(rules.culture.retreatReductionPerPoint)


func _retreat(c):
	var p = rules.frontier
	var size = c.land.size()
	if foundation_plan:
		if size<=1: return {}
		var outpost = _outpost(c,true)
		if not outpost: return {}
		outpost.merge({"pop":c.pop,"food":c.food,"excess":0,"chance":100,"roll":0,"draw":dice,
			"reason":"国家决策规律要求撤守","return_year":turn+int(p.returnDelay)})
		return outpost
	var hunger = c.balance.get("lost",0) > 0
	var forced = hunger or c.pop == 0
	if size <= 1 or (not forced and (turn <= p.graceYears or size <= p.coreRegions)):
		return {}
	var site = _outpost(c,forced)
	if not site:
		return {}
	var excess = maxi(0,size-c.pop-p.coreRegions)
	var shortage = c.food < c.get("need",c.pop*rules.foodPerPop)
	var risk = p.baseRisk + p.distanceRisk*maxi(0,site.distance-1) + p.neighborRisk*site.rivals.size()
	risk += p.overstretchRisk*excess/size + p.shortageRisk*int(shortage)
	if site.has("waters"): risk += site.waters.extraRisk
	var base = 100 if forced else mini(p.maxRisk,roundi(risk))
	var roll = _roll("retreat:"+c.id+":"+site.region,100)
	if roll > base:
		return {}
	# 同一次掷骰，只有文化改变了结果时才另记守住边地的战报。
	var chance = base
	if not forced and uses_culture():
		var reduction = basis.effect(c,"retreat") if local_state else culture_reduction(c.culture)
		if basis.programs.has("retreat"): site.formula = basis.effects.retreat
		if local_state:
			var adjusted = Regional.project(local_state,site.region).retreat_reduction_pct
			site.skill_reduction = adjusted-reduction
			reduction = adjusted
		chance = roundi(base * (100 - reduction) / 100.0)
		site.merge({"culture":c.culture,"reduction":reduction,"base_chance":base})
	var reason = "边地补给困难"
	if c.pop == 0: reason = "人口归零"
	elif hunger: reason = "上年饥荒减员"
	elif shortage: reason = "存粮不足一年"
	elif geography and geography.deep.has(site.region): reason = "深海补给困难"
	elif geography.is_water(site.region): reason = "近海补给困难"
	elif excess: reason = "地广人稀"
	elif site.rivals: reason = "邻国施压"
	site.merge({"pop":c.pop,"food":c.food,"excess":excess,"chance":chance,"roll":roll,
		"draw":dice,"reason":reason})
	if roll <= chance:
		site.return_year = turn+int(p.returnDelay)
	return site


# 各国按同一份上年末疆界判定。撤出的地区空置一年，原主需额外休整。
func _withdrawals():
	decision_reports.clear()
	if foundation_plan: foundation_decision = Foundation.new(self,local_state).decide(local_state)
	var plans = {}
	var vacated = {}
	for cid in order:
		var c = nations[cid]
		if c.has("fell") or c.has("awaiting"): continue
		for t in c.return_after.keys():
			if turn >= c.return_after[t]:
				c.return_after.erase(t)
		var site = _retreat(c) if not foundation_plan or foundation_decision.get("out",{}).get(cid,{}).get("撤守",0)>0 else {}
		if site:
			plans[cid] = site
	for cid in plans:
		var c = nations[cid]
		var site = plans[cid]
		var t = site.region
		if site.roll > site.chance:
			var summary = "文化 %d，%s撤守风险从 %d%% 降至 %d%%，掷出 %d，守住该地。" % [
				site.culture,t,site.base_chance,site.chance,site.roll]
			if site.has("formula"):
				summary = "%s撤守风险从 %d%% 降至 %d%%，掷出 %d，守住该地。"%[t,site.base_chance,site.chance,site.roll]
			events[cid].append(summary)
			journal.note(cid,"hold","frontier","system",{"summary":summary,"region":t},"",{
				"rule":"frontier.culture","parties":site.parties,"inputs":site})
			continue
		var before = c.land.size()
		owners.erase(t)
		c.land.erase(t)
		var accounts = {"land":Evidence.account(before,before-1,{"撤出边地":-1})}
		if local_state:
			var prior = {"pop":c.pop,"food":c.food,"limit":c.capacity}
			Regional.transfer(local_state,t,"")
			Regional.sync(local_state,c,self)
			accounts.merge(Evidence.changes(prior,{"pop":c.pop,"food":c.food,"limit":c.capacity},"撤出边地"))
		c.return_after[t] = site.return_year
		vacated[t] = true
		events[cid].append("%s，撤出%s%s" % [site.reason,t,site_label(t)])
		var data = {"region":t,"terrain":site_label(t),"reason":site.reason,
			"before":{"land":before},"after":{"land":before-1}}
		journal.note(cid,"retreat","frontier","system",data,"",{
			"accounts":accounts,
			"environment":{"region":t,"terrain":site_label(t)},"parties":site.parties,"inputs":site})
	return vacated


func _open_frontier(c,t,vacated):
	return not owners.has(t) and not vacated.has(t) and (cfg.rules_version == LEGACY or not c.return_after.has(t))


func mobilize(c,level,actor):
	if not Actions.enabled(self) or not _whole(level,0,2): return false
	level = int(level)
	var p = world_setup.action_rules
	if Actions.problem(c,level,p): return false
	var delta = level-c.get("mobilization",0)
	var bill = Actions.cost(c,level,p)
	var accounts = {"moves":Evidence.account(c.moves,c.moves+delta,{"动员调整":delta}),
		"ap":Evidence.account(c.ap,c.ap+delta,{"动员调整":delta})}
	c.ap += delta
	c.moves += delta
	if level: c.mobilization = level
	else: c.erase("mobilization")
	local_state.countries[c.id].ap = c.ap
	var summary = "%s，行动力 %+d" % [Actions.MODES[level],delta]
	journal.note(c.id,"custom","policy",actor,{"summary":summary,"level":level},"",
		{"rule":"policy.mobilize","accounts":accounts,"inputs":bill})
	return true


func _mobilize_frontier(c,frontier):
	if not Actions.enabled(self) or c.has("mobilization") or turn <= 1: return false
	if c.pop < maxi(100,c.land.size()*40) or c.balance.get("short",0): return false
	var candidates = frontier.keys().filter(func(t):
		return not geography.is_water(t) or not water_problem(c,"expand" if c.explored.has(t) else "explore",t))
	if habitat and world_setup.has("auto_policy"):
		candidates = candidates.filter(func(t): return not Automatic.destination(self,c,t).is_empty())
	if candidates.is_empty(): return false
	var expense = rules.cost.expand.food
	for t in candidates:
		if geography.is_water(t) and c.explored.has(t):
			expense = maxi(expense,voyage(c,t).food)
	var stock = c.food-expense
	if stock < ceili(c.need*1.5): return false
	# 一处已探索的边地最多再行动一次，有两次行动机会才考虑全面动员。
	var ready = candidates.any(func(t): return c.explored.has(t))
	if (not ready or candidates.size() >= 2) and stock >= ceili(c.need*1.75):
		for t in c.land:
			var site = Regional.project(local_state,t)
			if site.people >= maxi(100,ceili(site.capacity*0.8)):
				if mobilize(c,2,"ai"): return true
				break
	return ready and mobilize(c,1,"ai")


# 回到某项决策前时，只执行指定数量的自主行动。年初撤守单独计算。
func _govern(c,vacated,limit=-1):
	if c.pop <= 0:
		return
	var start = journal.serial
	var mandate = Hand.mandate(self,c)
	if mandate:
		journal.note(c.id,"custom","policy","player",{"summary":mandate},"",{"rule":"policy.directive"})
	if limit == 0 or journal.serial-start == limit: return
	if foundation_plan:
		Foundation.govern(self,c,vacated,limit,start,mandate and directive.mode=="rest")
		return
	var farms = 0
	var tried = {}
	var mine = false
	var frontier = {}
	for t in c.land:
		if supports_site(t,"平原"):
			farms += 1
		if supports_site(t,"山地"):
			mine = true
		for n in near[t]:
			if _open_frontier(c,n,vacated):
				frontier[n] = true
	var farm_capacity = economy.capacity(c.land,land).farm
	var goal = maxi(c.ap+rules.cost.expand.pop, farm_capacity if mine else 0)
	if local_state:
		basis.invest(self,c,"tech" if mandate and directive.mode=="tech" else cfg.policies[c.id][2],limit,start)
		if journal.serial-start == limit: return
	else:
		_invest(c,"pop",mini(c.points,maxi(0,goal-_cap(c))),{"goal":goal,"farms":farms,"mine":mine,
			"minimum":c.ap+rules.cost.expand.pop,"capacity":farm_capacity})
		if journal.serial-start == limit: return
		var favorite = "tech" if mandate and directive.mode=="tech" else cfg.policies[c.id][2]
		while c.points>0:
			var choice = {"favorite":favorite,"threshold":rules.autoSuccessAt,
				"values":{"tech":c.tech,"rule":c.rule,"culture":c.culture},"layers":rules.ruleLayers}
			var stat = favorite
			var amount = c.points
			if favorite == "culture" and uses_culture():
				choice.culture_limit = rules.culture.limit
				if c.culture < choice.culture_limit:
					amount = mini(amount,choice.culture_limit-c.culture)
				else:
					stat = "tech" if c.tech < rules.autoSuccessAt else "rule"
			else:
				for key in [favorite,"tech","rule"]:
					if c[key] < rules.autoSuccessAt:
						stat = key
						break
			_invest(c,stat,amount,choice)
			if journal.serial-start == limit: return
	if decision_index and SupplyTurn.govern(self,c,vacated,limit,start,mandate and directive.mode=="rest"): return
	if basis.custom_actions:
		WorldBasis.Templates.govern(self,c,vacated,limit,start,mandate and directive.mode=="rest")
		if limit<0: _plan(c)
		return
	var per_region = rules.frontier.populationPerRegion
	if cfg.rules_version!=LEGACY and country_plans.get(c.id,{}).get("special",{}).has("每区留居人数"):
		var plan = Packs.Base.project_year(self,false,{},c.id)[c.id]
		per_region = plan.get("policy",{}).get("每区留居人数",per_region)
	while not frontier.is_empty() and not (mandate and directive.mode == "rest"):
		# 有耕地和矿源后先积累人口，避免在低人口时连续外派。
		var reserve = c.ap+rules.cost.expand.pop
		if cfg.rules_version != LEGACY:
			reserve = maxi(reserve,ceili(c.land.size()*per_region))
		if farms and mine and c.pop < mini(_cap(c),reserve):
			break
		if c.moves == 0 and _mobilize_frontier(c,frontier):
			if journal.serial-start == limit: return
		var need = "平原" if not farms else ("山地" if not mine else "")
		var best = ""
		var kind = ""
		var eligible = []
		var ratings = {}
		for action in ["expand","explore"]:
			var cost = rules.cost[action]
			if not basis.permits(c,action) or Hand.cost_problem(self,c,action):
				continue
			# 仅剩最后一次派出机会时，能自给的国家等探索更稳妥再行动。
			if action == "explore" and c.pop - cost.pop <= 1 and basis.effect(c,"explore") < rules.autoSuccessAt:
				var caps = economy.capacity(c.land,land)
				if caps.farm + caps.forest + caps.water >= c.pop:
					continue
			var score = []
			for t in frontier:
				if action == "expand" and not c.explored.has(t):
					continue
				if geography.is_water(t):
					if water_problem(c,action,t): continue
					# 已探明却暂时缺粮或无人可派时，不反复探索同一海区。
					if action == "explore" and c.explored.has(t): continue
				if action == "expand" and c.pop - cost.pop <= 1 and not farms and not supports_site(t,"平原"):
					continue
				if cfg.rules_version != LEGACY and action == "expand" and c.pop-cost.pop <= 1 and not mine and not supports_site(t,"山地"):
					# 无矿时手耕只能糊口，留下足以恢复到两人的粮食再外派。
					if c.food-cost.food < economy.p.growthPerPerson+2*rules.foodPerPop*economy.p.reserveTurns:
						continue
				if habitat and world_setup.has("auto_policy"):
					var site = Automatic.destination(self,c,t)
					if not site: continue
					ratings[t] = site
				eligible.append(t)
				var rank = _rank(c,t,need,preferences[c.id],ratings.get(t,{}))
				if best == "" or rank > score:
					score = rank
					best = t
			if best != "":
				kind = action
				break
		if best == "":
			break
		_field(c,kind,best,_site_choice(c,kind,eligible,best,need,ratings))
		if journal.serial-start == limit: return
		if kind == "expand":
			frontier.erase(best)
			tried[best] = true
			if owners.has(best):
				farms += int(supports_site(best,"平原"))
				mine = mine or supports_site(best,"山地")
				for n in near[best]:
					if not tried.has(n) and _open_frontier(c,n,vacated):
						frontier[n] = true
	if limit < 0: _plan(c)


func preview(c, shares,trace=null):
	if local_state:
		var opening = c.turn == 0 and is_same(c,history[0].nations[c.id])
		return Regional.run(self,c.id,shares,opening).budgets[c.id]
	var caps = economy.capacity(c.land,land)
	return economy.settle(c,economy.produce(c,shares,caps,false,trace),_cap(c),trace)


func _plan(c):
	if basis.plan(self,c): return
	var prior = c.shares
	# 保粮优先。库存足以覆盖下一轮时，优先执行长期产业目标。
	var caps = economy.capacity(c.land,land)
	var candidates = production.plans(c.target,caps.industry>0)
	var best = []
	var picked = ""
	var options = []
	var local = Regional.sites(local_state,c,self) if local_state else {}
	var reserve = c.get("need",c.pop*rules.foodPerPop) * economy.p.reserveTurns
	if world_setup.has("nutrition") and local_state:
		# 安全线沿用储备目标的一半，避免在普通粮仓已满时仍长期舍弃工业和科研。
		var target = 0
		for t in c.land:
			var storage = {"granary":Regional._granary(surface_cycle.entities,t,false)}
			target += Regional.Nutrition.reserve(storage,local[t].food_need,local_state.reserve_years)
		reserve = mini(reserve,ceili(target*0.5))
	var growth_threshold = reserve * 2 if local_state else c.pop * economy.p.growthPerPerson + reserve
	var growing = c.pop < _cap(c) and c.food < growth_threshold
	for plan in candidates:
		var b = Regional.industry(self,c,plan,local,true) if local_state else economy.produce(c,plan,caps)
		var net = economy.quant(b.harvest-b.eat)
		var safe = c.food + net >= reserve
		var distance = 0
		for i in plan.size():
			distance += absf(plan[i]-c.target[i])
		var rank = [int(safe),net if not safe or growing else 0.0,-b.idle,-distance,net]
		# 小地区不足一整工班会有零散闲置。安全时不让这点差异压倒长期产业目标。
		if local_state and safe and not growing: rank = [1,0.0,-distance,-b.idle,net]
		var option = {"shares":plan,"safe":safe,"net":net,"idle":b.idle,"distance":distance}
		if local_state and world_setup.has("auto_policy"):
			rank = Automatic.industry_rank(Automatic.active(self),b,safe)+rank.slice(1)
			option.local_gap = b.local_gap
			option.ore = b.ore
		options.append(option)
		if best.is_empty() or rank > best:
			c.shares = plan.duplicate()
			best = rank
			picked = "优先恢复人口" if growing else "维持口粮与产能"
	c.decision = "遵循产业目标" if c.target == c.shares else picked
	var comparison = {"capacity":caps,"reserve":reserve,"growing":growing,"threshold":growth_threshold,
		"food":c.food,"pop":c.pop,"limit":_cap(c),"options":options,"chosen":c.shares,"target":c.target}
	if local_state: comparison.prefer_target = true
	if world_setup.has("auto_policy"): comparison.ore_target = Automatic.active(self).ore_target
	journal.plan(c,prior,comparison)


func _settle(c,budget=null,local_report=null):
	var trace = {}
	var r = budget if budget != null else preview(c,c.shares,trace)
	if budget != null:
		trace.environment = {"capacity":economy.capacity(c.land,land)}
		trace.inputs = {"regional":true,"local":local_report,"assigned":r.assigned,"equipped":r.equipped,
			"foodPerDiscovery":economy.p.foodPerDiscovery,"limit":c.capacity,"active":r.active,"power":r.power,"storage":r.pop*economy.p.storagePerPerson,
			"yieldPerField":r.yieldPerField,"natural":r.natural_deaths,"flows":r.flows,"loss":r.loss,
			"materials":r.materials,"made":r.materials_made,"used":r.materials_used}
		if r.has("supply"): trace.inputs.supply = r.supply
		if basis.decision.get("mode","")=="suggest" and decision_reports.has(c.id):
			trace.inputs.advice = decision_reports[c.id]
		if r.has("mobilization"):
			trace.inputs.mobilization = r.mobilization
			trace.inputs.used -= r.mobilization.materials
		c.investments = []
	r.target = c.target.duplicate()
	r.decision = c.get("decision","沿用现行比例")
	var beast = economy.quant(c.beast + r.herd + r.get("beast_delta",0))
	var upgrade = r.upgrade if budget != null else _upgrade(c.id)
	var receipt = journal.settle(c,r,Evidence.settlement(c,r,beast,upgrade,trace,basis.product_labels))
	if r.lost:
		events[c.id].append("缺粮，损失 %d 人" % r.lost)
	if r.born:
		events[c.id].append("人口增长至 %d" % r.pop)
	if r.level > c.level:
		events[c.id].append("农业改良达到 %d 级，下轮增产" % r.level)
	if not c.balance.is_empty() and c.balance.shares != c.shares:
		events[c.id].append("农工研调整为 %s（%%）" % Economy.format_shares(c.shares) if production.standard else "产业调整为 "+production.describe(c.shares))
	c.balance = r
	if r.has("goods"): c.goods = r.goods.duplicate()
	for key in ["turn","pop","food","ore","research","level","waste","deaths"]:
		c[key] = r[key]
	if budget != null:
		for key in ["capacity","materials","people","need"]: c[key] = r[key]
		var changes = country_state.get(c.id,{}).get("settled",{})
		for label in Packs.Base.Core.LEVELS:
			if changes.has(label): c[Packs.Base.Core.LEVELS[label]] = changes[label].after
		for id in r.get("levels",{}):
			if id in WorldBasis.SKILLS: c["housing" if id=="pop" else id] = r.levels[id]
			else: c.abilities[id] = r.levels[id]
		if (evolution_plan or foundation_plan) and c.pop:
			c.need = Regional.totals(local_state,c.land,self).need
	c.beast = beast
	if r.has("actions"):
		c.erase("mobilization")
		c.ap = r.actions.limit
		local_state.countries[c.id].ap = c.ap
	c.moves = c.ap
	c.points += upgrade.total
	if (annual.get("falls",{}).has(c.id) if foundation_plan else c.pop == 0) and cfg.rules_version not in [LEGACY,FRONTIER]:
		_fall(c,receipt)


# 年末只记一次。原国家仍供历史查询，领地从下一年起按无主地区处理。
func _fall(c,receipt):
	var regions = c.land.duplicate()
	c.fell = turn
	c.former_capital = regions.front()
	for t in regions: owners.erase(t)
	c.land.clear()
	var accounts = {}
	for key in ["land","moves","points"]:
		var amount = regions.size() if key == "land" else c[key]
		accounts[key] = Evidence.account(amount,0,{"灭国":-amount})
	c.moves = 0
	c.points = 0
	if player == c.id: directive = {}
	var reason = annual.get("falls",{}).get(c.id,{})
	if reason.get("reason")=="lost_primary":
		reason = reason.duplicate()
		reason.primary_name = opening_state.species.get(reason.get("required_primary",""),{}).get("name","主体族")
	var cause = reason.get("primary_name","主体族")+"失去全国单独第一" if reason.get("reason") == "lost_primary" else "人口归零"
	if reason.get("reason")=="civil_rule": cause = "触发存续规律「"+reason.law+"」"
	events[c.id].append("%s，国家灭亡，原辖 %d 区成为无主地" % [cause,regions.size()])
	journal.note(c.id,"fall","settlement","system",{
		"region":c.former_capital,"regions":regions,"before":{"land":regions.size()},"after":{"land":0}
	},receipt,{"accounts":accounts,"inputs":{"pop":c.pop}.merged(reason)})


func capital_site(cid):
	var c = history[0].nations[cid]
	return c.awaiting if c.has("awaiting") else c.land[0]


func _record(traces={}):
	history.append(snapshot())
	if local_state: LocalRecord.seal(local_state,journal)
	if not journal.pages:
		# 正文译笔以国家设定为准，空值表示朴素。
		for cid in order:
			var inputs = journal.pending[cid][0].evidence.inputs
			inputs.national_pen = races[cid].get("national_pen","")
			if races[cid].has("pen_profile"): inputs.pen_profile = races[cid].pen_profile.duplicate(true)
			inputs.country_name = races[cid].name
	if entity_countries: preload("res://text_core/records/entity_story.gd").seal(self,traces)
	journal.seal()
	for cid in order:
		events[cid] = []


func snapshot():
	var frame = {"nations":nations.duplicate(true), "owners":owners.duplicate(),
		"events":events.duplicate(true), "round":turn-1}
	if genesis: frame.genesis = genesis.snapshot()
	if wonders: frame.wonders = wonders.snapshot()
	if country_state: frame.country_base = country_state.duplicate(true)
	if local_state:
		frame.tiles = Regional.census_snapshot(local_state)
		if geography.deep: frame.deep = geography.deep.duplicate(true)
		if surface_cycle: frame.surface = surface_cycle.snapshot()
		if surface_cycle and surface_cycle.feedback and surface_cycle.feedback.events:
			frame.feedback = surface_cycle.feedback.events.duplicate(true)
		if surface_cycle and surface_cycle.logging_bans: frame.logging_bans = surface_cycle.logging_bans.duplicate()
		if terrain_cycle: frame.terrain = terrain_cycle.page.duplicate(true)
		if surface_cycle and surface_cycle.law_system: frame.tile_laws = surface_cycle.law_system.snapshot()
		if habitat: frame.habitat = habitat.snapshot()
		if surface_cycle and surface_cycle.entities:
			frame.entities = EntityMap.snapshot(surface_cycle.entities)
		frame.annual = annual.duplicate(true)
		if evolution_state: frame.evolution = Changes.snapshot(evolution_state)
		if foundation_plan: frame.foundation = local_state.foundation.duplicate(true)
		if entity_countries: frame.entity_countries = entity_countries.duplicate(true)
	return frame


# 对下一次经济结算设置地区禁伐，直至解除。已封存的历史保持原样。
func set_logging_ban(t,ban):
	if hand or not surface_cycle or not t is String or not ban is bool: return false
	var cycle = surface_cycle
	if not cycle.effects.get(t,{}).has("canopy") or cycle.logging_bans.has(t)==ban: return false
	if ban: cycle.logging_bans[t]=true
	else: cycle.logging_bans.erase(t)
	cycle._forecast()
	commands.append(["logging",turn,t,ban])
	return true


func preview_evolution(orders):
	return Changes.preview(self,orders)


func apply_evolution(orders):
	if hand:
		if hand.act(self,["evolution",orders]): return {"ok":true}
		return {"ok":false,"error":"手动回合变更未通过检查"}
	var result = Changes.commit(self,orders)
	if result.ok: commands.append(["evolution",turn,result.orders.duplicate(true)])
	return result


func change_player(cid):
	if cid not in order: return false
	if player == cid: return true
	if hand: hand.finish(self)
	player = cid
	directive = {}
	commands.append(["seat",cid])
	return true


func take(cid):
	if hand or cid not in order or (player and player != cid) or nations[cid].pop <= 0:
		return false
	change_player(cid)
	return Hand.new().begin(self,cid,0)


func has_wonders():
	return not world_setup.get("wonders",{}).get("definitions",{}).is_empty()


func can_advance():
	return wonders!=null or not owners.is_empty()


func step():
	if hand or not can_advance(): return
	commands.append(["step"])
	var vacated = {} if cfg.rules_version == LEGACY else _withdrawals()
	for cid in order:
		_govern(nations[cid],vacated)
	close_year()


func close_year():
	var budgets = {}
	var reports = {}
	var traces = {}
	var graph_update = {}
	if local_state:
		var result = Regional.run(self)
		if not result.ok: return
		if wonders: wonders = result.wonder_engine
		if surface_cycle: surface_cycle.advance(result,terrain_cycle.advance.bind(self) if terrain_cycle else Callable())
		if wonders: WonderBridge.finish(wonders,geography,result,surface_cycle)
		elif result.get("wonder_outputs",[]): surface_cycle.confirm_wonders(result.wonder_outputs.map(func(_r): return 0))
		if result.has("entity_countries"):
			entity_countries = result.entity_countries
			BehaviorYear.read_surface(self,entity_countries)
			traces = result.entity_traces
		if habitat: habitat.advance(surface_cycle,result)
		local_state = result.state
		if country_plans: country_state = result.country_base
		foundation_decision = {}
		annual = result.world
		if genesis: genesis = result.genesis_next
		graph_update = result.get("graph_update",{})
		if result.has("evolution"): annual.evolution = result.evolution
		if evolution_state: Changes.seal(self)
		annual.erase("event_ids")
		annual.falls = {}
		annual.transfers = []
		annual.vitals = {}
		reports = LocalRecord.collect(result,history.back())
		for e in result.events:
			if e.kind == "fall": annual.falls[e.countries.front()] = e.data
			if e.kind in ["migration","food_transfer"]:
				annual.transfers.append({"kind":e.kind,"from":e.data.from,"to":e.data.to,
					"species":e.data.get("species",""),"count":e.data.get("count",e.data.get("received")),
					"loss":e.data.get("loss",0)})
				if e.data.get("decision",{}).get("refugee",false):
					annual.transfers.back().refugee = true
			if e.kind in ["birth","death"]:
				var counts = annual.vitals.get_or_add(e.tiles.front(),{"birth":0,"death":0})
				counts[e.kind] += e.data.count
				if world_setup.has("nutrition") and e.data.get("reason") == "shortage":
					counts.hunger_deaths = counts.get("hunger_deaths",0)+e.data.count
				if e.data.get("reason")=="deep_water":
					counts.deep_deaths = counts.get("deep_deaths",0)+e.data.count
		budgets = result.budgets
	for cid in order:
		if nations[cid].has("awaiting"):
			var site = annual.foundation.get("founded",{}).get(cid,"")
			if site: Foundation.Life.activate(self,nations[cid],site)
		elif not nations[cid].has("fell"): _settle(nations[cid],budgets.get(cid),reports.get(cid))
	turn += 1
	if graph_update: Changes.advance_graph(self,graph_update)
	_record(traces)
