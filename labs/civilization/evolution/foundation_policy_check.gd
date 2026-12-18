extends SceneTree
const F = preload("res://simulation/evolution/foundation.gd")
const Year = preload("res://simulation/evolution/foundation_year.gd")
const Migration = preload("res://simulation/evolution/foundation_migration.gd")
var foundation_plan
var evolution_plan = {}
var nations = {}
var habitat
var surface_cycle


func _initialize():
	assert(_stocks())
	assert(_modes())
	assert(_mobility())
	assert(_births())
	print("CIVIL POLICY PASS")
	quit()


func _stocks():
	var p = F.blank()
	p["属性"]["国家"] = {"水晶":10,"工具":0,"耗用":0,"审计":0}
	p["规则群"] = {"贸易":true}
	p["关系"] = [["同盟","国家","a","b"]]
	var rules = p["规律"]
	rules["赠予"] = F._rule("决策","贸易","水晶","8").merged({"操作":"转移","关系":"同盟","记录":"耗用"})
	rules["制造"] = F._rule("决策","贸易","工具","8").merged({"操作":"转化","来源":"水晶","倍率":2})
	rules["核对"] = F._rule("决策","贸易","审计","A.耗用+A.工具","1",2)
	var actors = {"a":{},"b":{}}
	var hosts = {"country":actors,"species":{}}
	var plan = F.prepare(p,hosts)
	assert(plan.ok,str(plan))
	var r = F.evaluate(plan,"决策",1,actors,{},plan.extra)
	assert(r.ok and r.values.a["水晶"]==0 and r.values.a["工具"]==10 and r.values.a["耗用"]==5)
	assert(r.values.a["审计"]==15 and r.values.b["水晶"]==7 and r.values.b["工具"]==16)
	assert(r.events.any(func(e):return e.rule=="赠予" and e.actual==5 and e.requested==8))
	var reversed = rules.duplicate(true)
	rules.clear()
	for key in ["核对","制造","赠予"]: rules[key]=reversed[key]
	var again = F.prepare(p,hosts)
	assert(F.evaluate(again,"决策",1,actors,{},again.extra)==r)
	rules["赠予"]["关系"] = ""
	assert(not F.prepare(p,hosts).ok)
	rules.erase("赠予")
	rules["制造"]["倍率"] = -1
	assert(not F.prepare(p,hosts).ok)
	rules["制造"]["倍率"] = 2
	rules["制造"]["公式"] = "-1"
	plan = F.prepare(p,hosts)
	assert(plan.ok and not F.evaluate(plan,"决策",1,actors,{},plan.extra).ok)
	print("SHARED STOCK PASS")
	return true


func _modes():
	var p = F.blank()
	p["属性"]["种族"] = {"好感":-1,"令牌":3}
	p["类型"] = {"种族":{"好感":"指数","令牌":"守恒量"}}
	p["初值"] = {"种族":{"令牌":{"a":9}}}
	p["规则群"]["联合"] = true
	p["关系"] = [["合作","种族","a","b"]]
	p["规律"]["交接"] = F._rule("供养","联合","令牌","10").merged({"关系":"合作","操作":"转移"})
	p["规律"]["损伤"] = F._rule("供养","联合","好感","-3")
	var actors = {"a":{},"b":{}}
	var hosts = {"species":actors}
	var plan = F.prepare(p,hosts)
	assert(plan.ok,str(plan))
	var r = F.evaluate(plan,"供养",1,actors,{},plan.extra)
	assert(r.ok and r.values.a["令牌"]==0 and r.values.b["令牌"]==12 and r.values.b["好感"]==-4)
	p["规律"]["交接"]["操作"]="增减"
	assert(not F.prepare(p,hosts).ok)
	p["规律"].erase("交接")
	p["初值"]["种族"]["令牌"]["b"] = -1
	assert(not F.prepare(p,hosts).ok)
	print("TYPED ATTRIBUTES PASS")
	return true


func _mobility():
	var p = F.blank()
	p["规则群"]["春迁"] = true
	p["规律"]["远行"] = F._rule("迁居","春迁","迁出","4","A.人口-2")
	p["规律"]["国内"] = F._rule("迁居","春迁","偏境内","4")
	var state = JSON.parse_string(FileAccess.get_file_as_string("res://labs/civilization/case.json"))
	state.tiles.a.owner = "tuomatou"
	state.tiles.a.people = {"group_b":1}
	state.tiles.b.people = {"group_a":6}
	state.tiles.c.people = {"group_b":1}
	var budgets = {}
	for t in state.tiles:
		budgets[t] = {"available":20,"capacity":10,"source_id":t,"rates":{"group_a":100,"group_b":100}}
	budgets.a.capacity = 3
	foundation_plan = F.prepare(p,{})
	state.foundation = Year.initial(state,foundation_plan)
	var civil = Year.new(self,state)
	var r = Migration.propose(civil,state,budgets,Callable())
	assert(r.orders.size()==2 and r.orders[0].to=="a" and r.orders[0].count==2 and r.orders[1].to=="c",str(r))
	civil.decisions[state.tiles.c.owner] = {"拒绝入境":1}
	r = Migration.propose(civil,state,budgets,Callable())
	assert(r.orders.size()==1 and r.orders[0].to=="a")
	assert(r.outcomes.b.group_a.blocked.c=="拒绝入境")
	assert(state.tiles.b.people.group_a==6)
	var committed = Year.Population.finish_year(state,{"auto_migrate":true,"migration_policy":civil.migration},budgets)
	assert(committed.ok and committed.state.tiles.a.people.group_a==2 and committed.state.tiles.b.people.group_a==4)
	print("MIGRATION POLICY PASS")
	return true


func _births():
	var p = F.blank()
	p["规则群"]["繁衍"] = true
	p["规律"]["新生"] = F._rule("生死","繁衍","出生","3")
	p["规律"]["构成"] = F._rule("生死","繁衍","男性千分比","1000")
	p["规律"]["优先"] = F._rule("生死","繁衍","优先生育","A.人口")
	foundation_plan = F.prepare(p,{})
	var tile = {"people":{"a":1,"b":3},"owner":"x","mix":{"b":{"male":1,"female":2}}}
	var state = {"tiles":{"t":tile},"year":1,"countries":{"x":{}}}
	state.foundation = Year.initial(state,foundation_plan)
	var civil = Year.new(self,state)
	var site = {"groups":{"a":{"count":1,"natural_per_1000":1},"b":{"count":3,"natural_per_1000":1}},
		"capacity":6,"room":2,"natural_pct":100}
	var orders = civil.vitals("t",tile,site,{"shortage":0,"need":0,"settlement_id":"trial"},{"rates":{"a":0,"b":0}},{},false)
	assert(orders.size()==1 and orders[0].species=="b" and orders[0].mix.male==2)
	assert(Year._priority(["投住房","投科技"],{"优先科技":1})==["投科技","投住房"])
	assert(Year._priority(["探索","扩张"],{"优先扩张":2})==["扩张","探索"])
	print("CIVIL PRIORITIES PASS")
	return true
