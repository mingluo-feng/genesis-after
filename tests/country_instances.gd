extends SceneTree
const Scenario = preload("res://labs/civilization/originium/scenario.gd")
const Sim = Scenario.Sim
const Packs = Sim.Packs
const Records = preload("res://game/history/records.gd")
var base
var roster


func _world(countries,laws={}):
	var setup = base.world_setup.duplicate(true)
	if laws:
		setup.civil_laws = laws
		setup.evolution_traits = Sim.Evolution.preset(Sim.Evolution.registry(base.geography,base.races))
	var t = base.capital_site("tuomatou")
	for cid in ["originium","frost"]:
		var p = countries[cid]
		var rules = Packs.Behavior.from_country(p)
		var units = Packs.Behavior.starting_units(rules,base.geography.district_ids.count(base.geography.index[t]))
		setup.get_or_add("entity_countries",[]).append({"rules":rules,"place":t,"units":units,"template":p})
	var w = Sim.new(false)
	assert(w.set_world(setup) and w.configure(countries))
	w.start(base.master)
	return w


func _initialize():
	base = Scenario.world()
	roster = base.races.duplicate(true)
	roster.merge(Packs.with_entities())
	assert(roster.size()==7)
	for p in roster.values():
		var data = p.country_base
		assert(data["属性"] and data["特性"] and data["规律"] and Packs.Base.compile_pack(data).ok)
	var w = _world(roster)
	assert(w.country_state.size()==7)
	var copy = _world(JSON.parse_string(JSON.stringify(roster,"",false,true)))
	for i in 2:
		copy.step()
		w.step()
		assert(w.local_state==copy.local_state and w.nations==copy.nations and w.dice==copy.dice)
		assert(w.entity_countries==copy.entity_countries)
	assert(Records.restore(Records.store(copy)).history==copy.history)
	print("SEVEN DEFINITIONS ROUNDTRIP PASS")
	var edited = roster.duplicate(true)
	var port = edited.tuomatou.country_base
	port["特性"]["资源紧缺"] = false
	port["规律"]["港口百业"]["参数"]["base.production_pct"] = 23.0
	var stone = edited.originium.country_base
	assert(not stone["规律"].has("按密度孕育"))
	stone["属性"]["见证人数"] = {"类型":"存量","初值":1.0}
	stone["规律"]["晶簇增加"] = {"目标":"人口","公式":"2"}
	stone["规律"]["统治减弱"] = {"目标":"统治","公式":"-1"}
	stone["规律"]["见证"] = {"目标":"见证人数","公式":"A.遗留物数量+A.累计收纳"}
	var custom = _world(edited)
	var skills = custom.local_state.countries.tuomatou.growth_skills
	assert(not skills.any(func(s):return s.id=="scarcity"))
	assert(skills.filter(func(s):return s.id=="port" and s.base.production_pct==23).size()==1)
	custom.step()
	var row = custom.entity_countries[0]
	assert(not row.births and row.inside>0 and row.pop>1)
	assert(custom.country_state.originium.values["见证人数"]==2)
	assert(custom.country_state.originium.settled["人口"].after==3)
	assert(row.pop==Packs.Base.entity_facts(row)["遗留物数量"] and row.stats.rule==9)
	assert(custom.history[0].entity_countries[0].stats.rule==10)
	assert(custom.entity_countries[1].births)
	assert(Records.restore(Records.store(custom)).history==custom.history)
	print("INSTANCE CUSTOMIZATION PASS")
	var frozen = edited.originium
	var board = Scenario.board(base)
	var home = base.capital_site("tuomatou")
	var original = Scenario.begin(Packs.Behavior.from_country(frozen),board,home,1,base.master).trial
	var trial = Scenario.begin(Packs.Behavior.from_country(frozen),board,home,1,base.master).trial
	trial.apply_policy({"孕育效率":100,"沉积效率":100,"随风移动":1,"沿途损毁":1,"建立接触":1,"收纳转化者":1})
	for day in 60:
		original.advance()
		trial.advance()
		assert(trial.sites==original.sites and trial.archive==original.archive and trial.losses==original.losses)
	var contact = Scenario.begin(Packs.Behavior.from_country(frozen),board,home,1,base.master).trial
	contact.advance()
	assert(contact.sites[home].due==4)
	contact.apply_policy({"建立接触":0,"收纳转化者":0})
	for i in 3: contact.advance()
	assert(contact.conversions and not contact.archive and not contact.sites[home].due)
	assert(contact.sites.values().all(func(site):return not site.due and not site.exposed))
	var lines = preload("res://game/ui/region_panel.gd")._activity_lines({"entity":"霜花","day":365},
		{"energy":1250,"strength":3,"activity":{7:2,2:1},"due":367})
	assert(lines==["孕育能量 1.25","霜花　强度 3","剩余 2 天　强度 1","剩余 7 天　强度 2","距转化还剩 2 天"])
	print("DAILY ENTITY AND PENDING CONTACT PASS")
	for laws in [Sim.Foundation.F.standard(),Sim.Foundation.F.blank()]:
		w = _world(roster,laws)
		for i in 2:
			w.step()
			row = w.entity_countries[0]
			assert(row.day==365*(i+1) and row.inside>0 and not w.annual.foundation.errors)
			var facts = Packs.Base.entity_facts(row)
			assert(row.pop==facts["遗留物数量"] and facts["累计收纳"]==row.inside)
			assert(row.inside==row.archive.reduce(func(n,f):return n+f.count,0))
		var restored = Records.restore(Records.store(w))
		assert(restored and restored.history==w.history)
		var fork = Records.branch(restored,1)
		fork.step()
		assert(fork.history==w.history)
		print(laws.name," ENTITY REPLAY PASS")
	print("COUNTRY INSTANCES PASS")
	quit()
