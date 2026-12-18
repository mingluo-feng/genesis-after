extends SceneTree
const T = preload("res://simulation/evolution/template_traits.gd")


func _initialize():
	var src = {"属性":{"积累":{"初值":1}},"特性":{},"规律":{"增长":{"目标":"积累","公式":"1"}}}
	for kind in ["country","entity","wonder"]:
		var data = T.package(src,"繁茂",["积累"],["增长"]).data
		var blocked = T.package(data,"替代",[],[]).data
		blocked["互斥"] = {"繁茂":"生长","替代":"生长"}
		assert(not T.compose(kind,blocked).ok)
		blocked["特性"]["替代"] = false
		assert(not T.compose(kind,blocked).ok)
		assert(T.compose(kind,T.remove(blocked,"替代",true).data).ok)
		var plan = T.compose(kind,data,true)
		assert(plan.ok and plan.active["繁茂"] and plan.owners["积累"]=="繁茂")
		assert(T.remove(data,"繁茂",false).data==src)
		var empty = T.remove(data,"繁茂",true).data
		var exported = JSON.parse_string(JSON.stringify(plan.items["繁茂"]))
		var loaded = T.attach(kind,empty,exported)
		assert(loaded.ok and loaded.data==JSON.parse_string(JSON.stringify(data)))
		assert(not T.attach("species",empty,exported).ok)
		var occupied = T.package(empty,"已装配",[],[]).data
		occupied["互斥"] = {"已装配":"形态"}
		assert(not T.attach(kind,occupied,exported.merged({"exclusive":"形态"})).ok)
		assert(not T.attach(kind,empty,exported.merged({"requires":["缺失"]},true)).ok)
		var malformed = [null,{},{"kind":kind},exported.merged({"enabled":1},true),exported.merged({"derived":[]},true)]
		for value in malformed: assert(not T.attach(kind,empty,value).ok)
		data["特性"]["繁茂"] = false
		assert(not T.compose(kind,data).active["繁茂"] and not T.remove(data,"繁茂",false).ok)
		data["规律"]["观察"] = {"公式":"A.积累"}
		assert(not T.remove(data,"繁茂",true).ok)
		var reordered = data.duplicate(true)
		reordered["规律"] = {"观察":data["规律"]["观察"],"增长":data["规律"]["增长"]}
		assert(T.compose(kind,data,true).items==T.compose(kind,reordered,true).items)
		assert(loaded.data["特性"]["繁茂"] and not empty["属性"] and not src["特性"])
	print("TEMPLATE TRAIT OPERATIONS PASS")
	quit()
