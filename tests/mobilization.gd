extends SceneTree

const Sim = preload("res://simulation/core/simulation.gd")
const R = preload("res://game/history/records.gd")
const A = Sim.Actions


func _administration(p):
	var c = {"id":"port","land":["都","甲","乙","丙","丁","戊"],"rule":5,"tech":5,"culture":5}
	var tiles = {}
	for t in c.land:
		tiles[t] = {"owner":"port","near":[],"people":{"human":0},"consumed":0,"shortage":0,"land_state":{"road":0}}
	tiles["都"].near = c.land.slice(1)
	tiles["甲"].people.human = 10
	tiles["乙"].people.human = 50
	tiles["丙"].people.human = 100
	tiles["丙"].land_state.road = 1
	tiles["丁"].people.human = 300
	tiles["丁"].land_state.road = 2
	var b = A.calculate(c,tiles,2,p,true)
	assert(b.contributions == {"甲":5,"乙":15,"丙":30,"丁":60,"戊":0})
	assert(b.score == 110 and b.limit == 3)
	tiles["丁"].consumed = 150
	tiles["丁"].shortage = 150
	assert(A.calculate(c,tiles,2,p,true).limit == 2)
	tiles["丁"].shortage = 0
	tiles["都"].near.erase("丁")
	assert(A.calculate(c,tiles,2,p,true).contributions["丁"] == 15)
	tiles["甲"].near = ["乙"]
	tiles["乙"].near = ["丁"]
	tiles["都"].near.erase("乙")
	assert(A.calculate(c,tiles,2,p,true).contributions["丁"] == 54)
	c.rule = 10
	assert(A.calculate(c,tiles,2,p,true).contributions["丁"] == 59)
	assert(A.calculate(c,tiles,2,p,false).limit == 0)
	assert(A.distribute({"pop":100,"land":["c","b","a"]},{"a":{"people":33},"b":{"people":33},"c":{"people":34}},5) == {"a":2,"b":1,"c":2})


func _production():
	# 默认开局的两年份库存已超过普通储粮目标，零库存才能比较实际收成。
	var w = Sim.new(false)
	var maps = w.cfg.world_maps.regional
	var data = Sim.RegionWorld.new()
	data.build("东湾",maps.sea,maps.hills,maps.default_count,maps)
	var supplies = w.rules.STARTING_STOCK.merged({"foodPerPop":0},true)
	assert(w.set_world({"regions":data,"stock":supplies}) and w.configure_templates(w.catalog.initial))
	w.start("东湾")
	var p = w.world_setup.action_rules
	_administration(p)
	assert(not A.valid(p.merged({"fullPercent":5},true)))
	assert(w.take("tuomatou"))
	var c = w.nations[w.player]
	var stock = c.materials
	var people = c.pop
	var plan = [0,100,0]
	assert(w.hand.act(w,["shares",plan]))
	var normal = w.preview(c,plan)
	var farm = w.preview(c,[50,50,0])
	for invalid in [0,-1,3,1.5,"1",true,null]:
		assert(not w.hand.act(w,["mobilize",invalid]))
	assert(w.hand.act(w,["mobilize",1]))
	var partial = w.preview(c,plan)
	assert(c.ap == 3 and c.moves == 3 and partial.power == 285 and partial.mobilization.materials == 0)
	assert(w.hand.act(w,["mobilize",2]))
	assert(c.ap == 4 and c.moves == 4 and not w.hand.act(w,["mobilize",2]))
	var stamp = R.fingerprint(w)
	var full = w.preview(c,plan)
	assert(full == w.preview(c,plan) and R.fingerprint(w) == stamp)
	assert(full.power == 255 and full.mobilization.workers == 45 and full.mobilization.materials == 2)
	var mobilized_farm = w.preview(c,[50,50,0])
	assert(mobilized_farm.harvest > 0 and mobilized_farm.harvest < farm.harvest and mobilized_farm.eat == farm.eat)
	print("农工各半，收粮 ",farm.harvest," -> ",mobilized_farm.harvest)
	assert(full.eat == normal.eat and c.pop == people and c.materials == stock)
	assert(full.materials_made < normal.materials_made or full.mined < normal.mined)
	assert(full.materials == stock + full.materials_made-full.materials_used)
	assert(full.materials_used >= 2 and full.mobilization.paid[c.land.front()] == 2)
	assert(w.hand.act(w,["mobilize",0]) and c.moves == 2 and w.preview(c,plan) == normal)
	assert(w.hand.undo(w) and stamp == R.fingerprint(w))
	var restored = R.restore(R.store(w))
	assert(restored and restored.nations[w.player].moves == 4)
	w.hand.finish(w)
	c = w.nations[w.player]
	assert(not c.has("mobilization") and c.moves == c.ap and c.ap == 2)
	assert(c.balance.mobilization == full.mobilization and c.materials == full.materials)
	assert(c.balance.power == full.power and c.balance.eat == normal.eat)
	assert(R.restore(R.store(w)).history == w.history)
	print("生产劳力 ",normal.power," -> ",full.power,"，产料 ",normal.materials_made," -> ",full.materials_made,"，需粮 ",normal.eat," -> ",full.eat)


func _spending():
	var w = Sim.new()
	w.start("云海")
	assert(w.take("tuomatou"))
	var c = w.nations[w.player]
	var t = w.near[c.land.front()].filter(func(n): return not w.hand.problem(w,"explore",n)).front()
	var site = w.local_state.tiles[c.land.front()]
	var stock = site.materials
	site.materials = 1
	Sim.Regional.sync(w.local_state,c)
	assert(not w.hand.act(w,["mobilize",2]) and c.moves == 2)
	site.materials = stock
	Sim.Regional.sync(w.local_state,c)
	assert(w.hand.act(w,["mobilize",2]))
	for i in 4: assert(w.hand.act(w,["explore",t]))
	assert(c.moves == 0 and not w.hand.act(w,["mobilize",1]) and not w.hand.act(w,["explore",t]))
	w.hand.finish(w)
	var e = w.journal.pages[1][w.player].filter(func(row): return row.kind == "explore").back()
	var stamp = R.fingerprint(w)
	var fork = R.intervene(w,e)
	assert(fork and fork.nations[w.player].moves == 1 and not fork.hand.undo(fork))
	assert(R.restore(R.store(fork)).nations[w.player].mobilization == 2)
	assert(R.fingerprint(w) == stamp)


func _ai_rest():
	var w = Sim.new()
	w.start("港湾8")
	w.step()
	var c = w.nations.mingmingming
	assert(w.take(c.id) and w.hand.act(w,["directive",["rest",2,0]]))
	w.hand.finish(w)
	w.step()
	assert(not c.balance.has("mobilization"))
	assert(not w.journal.pages[3][c.id].any(func(e): return e.kind in ["explore","expand"]))


func _ai_level(seed_name,level,workers,materials):
	var w = Sim.new()
	w.start(seed_name)
	w.step()
	w.step()
	var c = w.nations.mingmingming
	var b = c.balance
	assert(b.mobilization.level == level and b.mobilization.workers == workers and b.mobilization.materials == materials)
	assert(b.mobilization.levies.values().reduce(func(a,n): return a+n,0) == workers and b.eat == 0)
	assert(c.ap == b.actions.limit and not c.has("mobilization"))
	var entries = w.journal.pages[2][c.id]
	assert(entries.filter(func(e): return e.kind in ["expand","explore"]).size() == 2+level)
	var x = entries.filter(func(e): return e.kind == "settlement").front().evidence.inputs
	assert(x.used+x.mobilization.materials == b.materials_used)
	assert(R.restore(R.store(w)).history == w.history)


func _ai():
	var w = Sim.new()
	w.start("云海")
	w.step()
	assert(w.history[1].nations.values().all(func(c): return not c.balance.has("mobilization")))
	w.step()
	for cid in w.order:
		var entries = w.journal.pages[2][cid]
		var c = w.nations[cid]
		if not c.balance.has("mobilization"): continue
		var e = entries.filter(func(row): return row.kind in ["expand","explore"]).back()
		var fork = R.intervene(w,e)
		assert(fork and fork.nations[cid].mobilization == c.balance.mobilization.level)
		assert(R.restore(R.store(fork)).journal.pending == fork.journal.pending)
		return
	assert(false,"应有 AI 追加边地行动")


func _init():
	_production()
	_spending()
	_ai()
	_ai_level("港湾13",1,20,0)
	_ai_level("南海",2,60,2)
	_ai_rest()
	print("MOBILIZATION PASS")
	quit()
