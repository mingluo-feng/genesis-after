extends RefCounted
## 只在采样端接触世界。国史实验只取得本国已封页的结构化副本。
const Sim = preload("res://simulation/core/simulation.gd")
const Study = preload("../study.gd")
const Article = preload("res://text_core/game_article.gd")
const Manuscript = preload("res://text_core/records/manuscript.gd")
const Workshop = preload("res://game/world/workshop_map.gd")


# 与研究台同用预设底图。只给随机世界同名种子，地区名和存档都可能不同。
static func configure_preset(w,key):
	var maps = w.cfg.world_maps.regional
	var params = maps.presets[key]
	var regions = Sim.RegionWorld.new()
	regions.build(key,params.get("sea",maps.sea),params.get("hills",maps.hills),params.get("regions",maps.default_count),maps)
	return w.set_world({"regions":regions}) and w.configure_templates(w.catalog.initial)


static func cloud():
	var w = Sim.new(false)
	if not configure_preset(w,"云海"): return null
	w.start("云海")
	return w


static func faith(enabled):
	var w = Sim.new(false)
	var map = Sim.RegionWorld.new()
	map.build("合流",0,58,60,w.cfg.world_maps.regional)
	map.enable_waters(Sim.RegionWorld.Deep.VERSION)
	var pack = Sim.Foundation.F.example()
	if not enabled: pack["规律"].erase("信仰耗尽")
	if not w.set_world({"regions":map,"variant":"ruling","habitat":Sim.Habitat.defaults(),"civil_laws":pack}): return null
	if not w.configure_templates(w.catalog.initial.slice(0,3)): return null
	w.start(map.key)
	for i in 3: w.step()
	return w


static func _rule(title,op,key,amount,to=""):
	return {"name":title,"enabled":true,"every":1,"until":0,"condition":"1","op":op,"field":key,"amount":amount,"to":to}


# 固定 tests/tile_feedback.gd 当日开局，后续测试场景可以独立演进。
static func forest():
	var w = Sim.new(false)
	var map = Sim.RegionWorld.new()
	map.build_tiles("林歌",0,58,80,w.cfg.world_maps.regional)
	var stock = {}
	var empty = {}
	for t in map.land:
		stock[t] = 9
		empty[t] = 0
	var laws = Workshop.bind_fields({},map,{"灵气":stock,"潮能":empty})
	var p = Sim.Packs.builtin(w.catalog.initial[0]).duplicate(true)
	var q = Sim.Packs.builtin(w.catalog.initial[1]).duplicate(true)
	var ex = Sim.Packs.with_entities().originium.duplicate(true)
	p.id = "user_000000000000000000000001"
	q.id = "user_000000000000000000000002"
	ex.id = "user_000000000000000000000003"
	for key in ["contact","archive","entity_base"]: ex.entity_rules.erase(key)
	ex.entity_rules.feedback = [_rule("沉积","增加属性","潮能","A.遗留量")]
	var profile = {"name":"林居者","description":"","traits":[]}
	profile.feedback = [_rule("共生","增加属性","植被","A.本族人口*0.01"),_rule("采集","减少属性","灵气","12")]
	profile.feedback[0].condition = "100-B.植被"
	p.custom_species = profile
	p.species = Sim.Packs.Species.key(profile)
	p.feedback = [_rule("炼化","转移资源","灵气","B.灵气*2","潮能"),_rule("育林","产生实体","grove","3"),
		_rule("轮作","减少属性","地力","5"),_rule("禁改","增加属性","年降雨","2"),_rule("提水","转移资源","地下水","10","土壤水")]
	p.feedback[2].until = 1
	var roster = {p.id:p,q.id:q,ex.id:ex}
	if not w.set_world({"regions":map,"tile_laws":laws,"entities":Sim.EntityCatalog.defaults(),"habitat":Sim.Habitat.defaults()}): return null
	if not w.configure(roster,roster.keys()): return null
	w.start(map.key)
	w.step()
	return w


static func _event(e):
	var d = e.data
	var x = e.evidence.inputs
	var values = {}
	match e.kind:
		"founded": values = {"people":d.pop}
		"explore","expand":
			values.success = d.success
			if e.kind=="expand" and d.success: values.settlers = d.check.settlers
		"settlement":
			values = {"people":d.after.pop,"deaths":x.flows.deaths,"released":x.flows.released}
		"fall":
			values = {"cause":x.get("reason",""),"law":x.get("law",""),"before":x.get("population"),"receipt":e.source}
		"retreat": pass
		_: return {}
	return {"ref":e.id,"year":e.round,"kind":e.kind,"place":d.get("region",""),"values":values}


static func packet(w,cid,through,include_local=false):
	var rows = []
	var pages = w.journal.pages
	for year in range(through+1):
		for e in pages[year][cid]:
			var row = _event(e)
			if row: rows.append(row)
	# 「林歌」只授权此国首都、本国及本族的地块影响。快照行号不能冒充事件号。
	if include_local:
		var t = w.capital_site(cid)
		for n in range(1,through+1):
			if w.history[n].owners.get(t)!=cid: continue
			var effects = w.history[n].get("feedback",{}).get(t,[])
			for i in effects.size():
				var r = effects[i]
				if not ((r.kind=="国家" and r.id==cid) or (r.kind=="种族" and r.id==w.races[cid].species)): continue
				rows.append({"ref":"frame/%s/%d/feedback/%s/%d"%[pages[n][cid][0].branch,n,t,i],
					"year":n,"kind":"feedback","place":t,"values":r.duplicate(true)})
	return Manuscript.lock({"world":w.journal.world,"country":cid,"through":through,
		"rules":w.cfg.rules_version,"branch":w.journal.line,"rows":rows})


static func editions(w,cid,n,title):
	var results = {}
	for a in [Article.annual(w,cid,n),Article.volume(w,cid,0,n)]:
		var study = Study.new().load_article(w,cid,a,title)
		results[a.kind] = {"base":study.comparison.base,"official":study.comparison.official}
	return results
