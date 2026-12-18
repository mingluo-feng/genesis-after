extends SceneTree
const Bridge = preload("res://simulation/entities/wonder_bridge.gd")
const W = Bridge.Wonders


func _initialize():
	var pack = W.blank()
	pack.definitions = W.examples()
	var board = {"甲":{"near":["丙","乙"]},"乙":{"near":["甲"]},"丙":{"near":["甲"]}}
	W.place(pack,"originium_storm","甲")
	W.place(pack,"world_tree","乙")
	var d = pack.definitions.world_tree
	d["规律"]["暴长"] = {"目标":"树冠","公式":"200"}
	d["规律"]["分芽"] = {"目标":"生成同类","阶段":2,"条件":"A.树冠-99","公式":"1","周期":4}
	assert(not W.problem(pack,board))
	var other = JSON.parse_string(JSON.stringify(pack))
	var laws = other.definitions.world_tree["规律"]
	var names = laws.keys()
	names.reverse()
	other.definitions.world_tree["规律"] = {}
	for key in names: other.definitions.world_tree["规律"][key] = laws[key]
	var a = W.new(pack)
	var b = W.new(other)
	var replay = W.new(pack)
	other.definitions.originium_storm["特性"]["漂移"] = false
	var off = W.new(other)
	var start = a.snapshot()
	var frozen = start.duplicate(true)
	for year in 12:
		a.advance(board)
		b.advance(board)
		off.advance(board)
		assert(a.snapshot()==b.snapshot())
		if year==0:
			assert(a.living.w1.region!="甲" and off.living.w1.region=="甲")
			assert(a.inputs[0].region==a.living.w1.region and a.inputs[0].amount==4)
			assert(a.living.w2.values["树冠"]==100 and a.audit.any(func(r): return r.get("reason","").contains("容量")))
		if year==3: assert(a.living.w3.age==0)
	for i in 12: replay.advance(board)
	assert(not a.living.has("w1") and a.snapshot()==replay.snapshot() and start==frozen)
	Bridge.finish(a,{"land":board},{"wonder_outputs":[{"region":"乙","entity":"originium_storm","amount":1,"source":"originium"}],
		"wonder_receipts":[a.inputs[0].merged({"actual":1})]})
	assert(a.audit.any(func(r): return r.target==W.DEPOSIT and r.field=="源石数量" and r.actual==1))
	assert(a.living.values().back().age==0)
	for bad in [null,{},{"format":1},pack.merged({"next":1},true)]: assert(W.problem(bad))
	d["规律"]["暴长"]["公式"] = "A.不存在"
	assert(W.problem(pack))
	print("WONDERS TRIAL PASS")
	quit()