extends SceneTree
const Scenario = preload("res://labs/civilization/originium/scenario.gd")
const Rules = Scenario.Trial.Behavior
const Base = Rules.Base
const Records = preload("res://game/history/records.gd")
const Sim = Scenario.Sim


func _initialize():
	_validate()
	_stages()
	_migrate()
	_compete()
	_world()
	print("ENTITY BASE PASS")
	quit()


func _validate():
	var sample = Rules.fireflies()
	var data = sample.entity_base
	assert(Base.compile_pack(data).ok)
	var copy = Base.reuse(Base.blank(),data,"特性","蓄光")
	assert(copy.ok and copy.data["属性"].has("余辉") and copy.data["规律"].size()==2)
	copy.data["属性"]["余辉"]["上限"] = 2
	assert(data["属性"]["余辉"]["上限"]==12)
	assert(not Base.reuse(copy.data,data,"规律","照亮").ok)
	for invalid in [null,[],{},{"format":"entity-base-1","特性":[],"规律":{},"属性":{}}]:
		assert(not Base.compile_pack(invalid).ok)
	for patch in [{"目标":"不存在"},{"公式":"A.坏字段"},{"条件":"B.面积"},{"特性":"失效"},{"周期":0},{"阶段":6},{"启用":1},{"公式":"1/"}]:
		var bad = data.duplicate(true)
		bad["规律"]["照亮"].merge(patch,true)
		assert(not Base.compile_pack(bad).ok)
	var bad = Scenario.example()
	bad.entity_base["属性"]["风力"] = {"初值":2,"上限":1}
	assert(Rules.problem(bad))
	var rock = Rules.component(Scenario.example())
	var shared = Rules.definition(rock)
	var regular = Rules.attach({},shared)
	assert(not regular.deposit.has("population") and "landless" not in regular.traits)
	assert(not regular.traits and rock.deposit.population and regular.feedback==rock.feedback)
	var custom = Rules.attach(rock,sample)
	assert(custom.deposit.population and "landless" in custom.traits and not custom.has("contact"))
	assert(Rules.definition(custom)==sample)
	print("ENTITY VALIDATION AND REUSE PASS")


func _site(near=[]):
	return {"area":400,"wind":50,"terrain":"平原","center":Vector2.ZERO,"near":near,"owner":"","people":{},"buildings":{}}


func _stages():
	var p = Scenario.example(1)
	var base = Base.blank()
	p.entity_base = base
	base["属性"]["余辉"] = {"初值":1,"上限":5}
	base["特性"]["发光"] = true
	base["规律"] = {
		"增强":{"目标":"余辉","阶段":1,"公式":"4","特性":"发光"},
		"叠加":{"目标":"余辉","阶段":1,"公式":"A.余辉"},
		"同步":{"目标":"遗留物数量","阶段":1,"公式":"A.余辉"},
		"下一阶段":{"目标":"遗留物数量","阶段":2,"公式":"A.余辉","周期":2},
		"空值":{"目标":"遗留物数量","公式":"1/0"}}
	var board = {"a":_site()}
	var a = Scenario.begin(p,board,"a",1,"试验").trial
	var other = p.duplicate(true)
	other.entity_base["规律"] = {}
	var names = base["规律"].keys()
	names.reverse()
	for name in names: other.entity_base["规律"][name] = base["规律"][name]
	var b = Scenario.begin(other,board,"a",1,"试验").trial
	for i in 2:
		a.advance()
		b.advance()
		assert(a.sites==b.sites and a.cycle.audit==b.cycle.audit)
		assert(a.sites.a.units==(2 if i==0 else 12) and a.sites.a.attributes["余辉"]==5)
	assert(a.cycle.audit.a["空值"].actual==0 and a.cycle.audit.a["叠加"].has("reason"))
	base["特性"]["发光"] = false
	var off = Scenario.begin(p,board,"a",1,"试验").trial
	off.advance()
	assert(off.sites.a.attributes["余辉"]==2)
	assert(a.sites.a.attributes["余辉"]==5 and not board.a.has("attributes"))
	print("ENTITY STAGES PASS")


func _migrate():
	for i in 2:
		var p = Scenario.example(i)
		var legacy = JSON.parse_string(FileAccess.get_file_as_string(Scenario.EXAMPLES[i]))
		var board = {"a":_site(["b"]),"b":_site(["a"])}
		board.a.people = {"human":2,"elf":4}
		board.b.people = {"elf":3,"sign":1}
		board.a.buildings = {"house":{"name":"屋","layer":"settlement"}}
		var units = Rules.starting_units(p,400)
		var trial = Scenario.begin(p,board,"a",units,"旧版").trial
		var old = Scenario.begin(legacy,board,"a",units,"旧版").trial
		for d in 365:
			trial.advance()
			old.advance()
			assert(trial.sites==old.sites and trial.archive==old.archive and trial.births==old.births and trial.losses==old.losses)
		assert(trial.cycle.audit and not old.cycle.audit)
		if i==0:
			assert(trial.deaths==8 and trial.totals().inside==8 and not trial.losses and not trial.births)
			p.entity_base["特性"]["收纳"] = false
			var off = Scenario.begin(p,board,"a",units,"旧版").trial
			for d in 50: off.advance()
			assert(off.deaths==8 and not off.births and not off.archive and not off.losses and off.totals().units==9)
		else: assert(not trial.archive and not trial.losses and not trial.sites.b.units)
	print("ENTITY MIGRATION PASS")


func _compete():
	var rules = Scenario.example()
	var board = {"a":_site()}
	board.a.people = {"human":3,"elf":4,"sign":3}
	rules.entity_base["规律"]["到期结算"]["公式"] = "1"
	var first = Scenario.begin(rules,board,"a",1,"限额").trial
	var second = Scenario.begin(Scenario.example(),board,"a",1,"全额").trial
	# 年度模块对同一地区共享居民字典，各实体只扣当时仍在当地的人。
	second.sites.a.people = first.sites.a.people
	for i in 4:
		first.advance()
		second.advance()
	assert(first.deaths==1 and second.deaths==6)
	assert(first.sites.a.people=={"human":3})
	assert(first.totals().units+second.totals().units==9 and first.totals().inside+second.totals().inside==7)
	var trial = Scenario.begin(rules,board,"a",1,"政策").trial
	trial.advance()
	trial.apply_policy({"建立接触":0,"收纳转化者":0,"孕育效率":0,"沉积效率":0})
	for i in 40: trial.advance()
	assert(trial.deaths==1 and not trial.archive and not trial.births and not trial.sites.a.due)
	print("ENTITY SHARED RESIDENTS PASS")


func _world():
	var ordinary = Scenario.world()
	var roster = ordinary.races.duplicate(true)
	var cid = "tuomatou"
	var species = ordinary.local_state.species.keys()
	roster[cid].entity_rules = Rules.attach({},Rules.fireflies())
	assert(Rules.entity_trait(Rules.from_country(roster[cid])).name=="流萤")
	var setup = ordinary.world_setup.duplicate(true)
	var w = Sim.new(false)
	assert(w.set_world(setup) and w.configure(roster))
	w.start(ordinary.master)
	var home = w.capital_site(cid)
	assert(w.order==ordinary.order and w.local_state.species.keys()==species)
	assert(w.local_state.tiles[home].people==ordinary.local_state.tiles[home].people)
	var before = Records.fingerprint(w)
	var preview = w.Regional.run(w,cid,w.nations[cid].shares)
	assert(preview.ok and Records.fingerprint(w)==before)
	w.step()
	var row = w.entity_countries[0]
	assert(row.sites[home].attributes["余辉"]>0 and row.entity_log[home].has("照亮"))
	assert(not row.conversions and not row.archive and row.births)
	assert(row==preview.entity_countries[0])
	var prior = w.history[1].duplicate(true)
	w.step()
	assert(prior==w.history[1] and w.entity_countries[0].sites[home].attributes["余辉"]>=row.sites[home].attributes["余辉"])
	var restored = Records.restore(Records.store(w))
	assert(restored and restored.history==w.history)
	var fork = Records.branch(w,1)
	fork.step()
	assert(fork.history==w.history and w.history[1]==prior)
	print("ENTITY WORLD AND REPLAY PASS")
