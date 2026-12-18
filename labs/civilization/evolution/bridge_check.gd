extends SceneTree
const Live = preload("res://simulation/evolution/live.gd")
const Lab = Live.District
const BASE = "res://labs/civilization/"

func _initialize():
	var state = JSON.parse_string(FileAccess.get_file_as_string(BASE+"case.json"))
	var before = state.duplicate(true)
	var hosts = {"country":state.countries,"tile":state.tiles,"species":state.species,"cohort":{}}
	var draft = Live.preset(hosts)
	var plan = Live.compile_for(hosts,draft)
	assert(plan.ok,str(plan.get("error","")))
	var dry = {"a":{"drought":30,"flood":0,"soil":70}}
	var batch = Live.stage(state,plan,dry)
	var clear = Live.stage(state,plan,{})
	assert(batch.report.sites.a.size() == clear.report.sites.a.size()+1)
	assert(batch.report.sites.a.size() == 3 and batch.report.sites.b.size() == 2)
	var econ = Lab.Tiles.economy(state,{"modifiers":batch.modifiers})
	assert(econ.ok and econ.tiles.a.harvest == 15)
	var local = {"a":{"food_need":8,"groups":{"group_a":{"need_pct":100},"group_b":{"need_pct":100}}}}
	Live.adjust(local,state,batch)
	assert(local.a.food_need == econ.tiles.a.need)
	var bad = draft.duplicate(true)
	bad.traits["协作耕种"].rules["抗旱组织"].amount = "1 / (B.地力 - 70)"
	var issue = Live.stage(state,Live.compile_for(hosts,bad),dry)
	assert(issue.report.error and not issue.modifiers and not issue.report.sites)
	bad = draft.duplicate(true)
	bad.traits["协作耕种"].rules["抗旱组织"].port = "soil"
	assert(Live.problem(hosts,bad))
	bad = draft.duplicate(true)
	bad.traits["port"] = bad.traits["协作耕种"]
	assert(Live.problem(hosts,bad))
	draft.groups["准入"] = true
	var denied = []
	var errors = []
	var gate = Lab.entry_filter(state,Live.compile_for(hosts,draft),denied,errors)
	var order = {"from":"b","to":"c","species":"group_a","count":6}
	assert(not gate.call(order,"tuomatou","leviathan",true))
	assert(gate.call(order,"leviathan","leviathan",true))
	assert(denied.size()==1 and not errors and state==before)
	print("EVOLUTION BRIDGE PASS")
	quit()
