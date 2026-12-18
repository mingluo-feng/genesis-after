extends SceneTree
## 批量场景分片独立结算。计时只写试验日志，不反馈决策。
const S = preload("decision_samples.gd")
const D = preload("res://simulation/decision/choice.gd")


func _rules(count):
	var pack = S.Sim.Genesis.Pack.blank()
	var attr = "00000000-0000-4000-8000-000000000000"
	pack.defs[attr] = {"name":"水位","type":"int","base":0}
	for i in count:
		var id = "00000000-0000-4000-8001-%012d"%i
		pack.rules[id] = {"stage":1,"actions":[{"op":"add","attr":attr,"expr":1}]}
	assert(not S.Sim.Genesis.Pack.problem(pack))
	return pack


func _world(key,n,mode,scene,rules):
	var w = S.Sim.new(false)
	var map = S.Sim.RegionWorld.new()
	map.build(key,6,58,80 if n==5 else 240,w.cfg.world_maps.regional)
	var pack = S.Model.defaults()
	var stock = w.rules.STARTING_STOCK.duplicate()
	if scene=="short": stock.foodPerPop = 0
	if scene=="border":
		pack.templates.expand.mode = "always"
		pack.templates.expand.explored = false
		pack.templates.expand.area = "land"
		pack.templates.expand.priority = 100
	if mode!="old":
		pack.decision = S.Model.Supply.defaults()
		pack.decision.mode = mode
	var options = {"regions":map,"spacing":1,"stock":stock,"basis":pack}
	if n>5: options.genesis = rules
	assert(w.set_world(options))
	if n==5: assert(w.configure_templates(w.catalog.initial))
	else:
		var roster = {}
		for i in n:
			var race = w.Packs.builtin("tuomatou").duplicate(true)
			race.id = "user_"+(key+str(i)).sha256_text().left(24)
			race.name = "港"+str(i)
			race.species = "human"
			roster[race.id] = race
		assert(w.configure(roster))
	w.start(key)
	assert(w.nations.size()==n)
	return w


func _stats(series):
	series.sort()
	return [series[floori((series.size()-1)*0.5)],series[ceili(series.size()*0.95)-1],series.back()]


func bench(count,scene,mode):
	var annual = []
	var decisions = []
	var queries = 0
	var trials = 0
	var cut = 0
	var reports = 0
	var gap = 0
	var missed = 0
	var checks = 0
	var taken = 0
	var waste = 0
	var index_time = 0
	var rules = _rules(count*10 if count>5 else 0)
	for seed_key in ["北山","东湾"]:
		var worlds = []
		for j in (3 if count==300 else 1):
			worlds.append(_world(seed_key+str(j),mini(count,100),mode,scene,rules))
		var ref = worlds.front()
		if mode!="old":
			var start = Time.get_ticks_usec()
			var idx = S.Index.new(ref.basis,ref.production,ref.basis.decision,{},rules)
			index_time += Time.get_ticks_usec()-start
			assert(idx.definitions.size()>=rules.rules.size())
		for year in (6 if count==5 else 3):
			var elapsed = 0
			var decision = 0
			for w in worlds:
				var start = Time.get_ticks_usec()
				var vacated = w._withdrawals()
				for cid in w.order:
					var c = w.nations[cid]
					if c.has("fell"): continue
					var before = c.land.size()
					if count==5 and mode=="apply":
						var s = Time.get_ticks_usec()
						var short = D.decide(w,c,w.decision_index,vacated)
						var full = D.decide(w,c,w.decision_index,vacated,false,true)
						checks += 1
						if D.better(full.selected,short.selected): missed += 1
						start += Time.get_ticks_usec()-s
					var tick = Time.get_ticks_usec()
					w._govern(c,vacated)
					decision += Time.get_ticks_usec()-tick
					taken += maxi(0,c.land.size()-before)
					if w.decision_reports.has(cid):
						var report = w.decision_reports[cid]
						reports += 1
						queries += report.queries
						trials += report.trials
						cut += int(report.cut)
						if report.selected.id and not D.better(report.selected,report.stay): waste += 1
				w.close_year()
				elapsed += Time.get_ticks_usec()-start
				for c in w.nations.values(): gap += c.balance.get("short",0)
			annual.append(elapsed)
			decisions.append(decision)
	print("BENCH ",JSON.stringify([count,scene,mode,_stats(annual),_stats(decisions),index_time/2.0,OS.get_static_memory_peak_usage(),reports,queries,trials,cut,gap,taken,waste,missed,checks]))


func _initialize():
	var args = OS.get_cmdline_user_args()
	for count in [5,100,300]:
		if args and str(count) not in args: continue
		for scene in ["quiet","short","border"]:
			for mode in ["old","suggest","apply"]:
				if "adopt" in args and mode!="apply": continue
				bench(count,scene,mode)
	print("DECISION SCALE PASS")
	quit()
