extends SceneTree
const P = preload("res://map/partition.gd")


func _init():
	for name in P.PRESETS:
		var start = Time.get_ticks_msec()
		var rules = P.preset(name)
		var out = P.build("分区",160,rules)
		assert(not out.has("error"),str(out.get("error")))
		print(name," ",Time.get_ticks_msec()-start,"ms ",out.edges," ",out.near[87])
		assert(out.near.size()==161 and 0 not in out.ids)
		if name=="规则方格": assert(out.near[87].size()==4)
		if name=="规则六边形": assert(out.near[87].size()==6)
		var original = out.near.duplicate(true)
		for i in range(1,161):
			assert(out.areas[i]>0 and original[i])
			for n in original[i]: assert(i in original[n])
		rules.overrides = {"1-160":true,P.pair_key(1,original[1][0]):false}
		var next = P.build("分区",160,JSON.parse_string(JSON.stringify(rules)))
		assert(out.ids==next.ids and next.near[1].has(160) and not next.near[1].has(original[1][0]))
		assert(out.near==original)
	_composition()
	_reject_invalid()
	print("PARTITION PASS")
	quit()


func _composition():
	var old = P.Steps.BASE.duplicate(true)
	var base = P.build("分区",40,old)
	var grid = P.preset("规则方格")
	assert(P.Steps.upgrade(old)==grid)
	var steps = grid.steps
	var v = P.Steps.make("value","v","A.面积 / 10 + A.邻数 + A.图_晶体")
	v.name = "增量"
	v.when = "3 - A.编号"
	steps.append(v)
	var shape = P.Steps.make("size","grow","100 + A.增量")
	shape.when = "A.增量"
	steps.append(shape)
	steps.append(P.Steps.make("nearest","redo"))
	var attrs = []
	for i in 40: attrs.append({"晶体":i+1})
	var result = P.build("分区",40,grid,[],attrs)
	assert(result.trace.grow.begins_with("2 块") and result.uses_tiles)
	assert(result.areas[1]>base.areas[1] and result.near==base.near)
	assert(result.ids==P.build("分区",40,JSON.parse_string(JSON.stringify(grid)),[],attrs).ids)
	shape.enabled = false
	assert(P.build("分区",40,grid,[],attrs).ids==base.ids)
	shape.enabled = true
	v.enabled = false
	assert("增量" in P.compile(grid).error)
	v.enabled = true
	steps.append(P.Steps.make("unlink","clear","1"))
	steps.append(P.Steps.make("link","pairs","min(A.甲_增量, A.乙_图_晶体 - 39)"))
	var pairs = P.build("分区",40,grid,[],attrs)
	assert(pairs.edges==2 and pairs.near[40]==[1,2] and pairs.ids==result.ids)
	steps.insert(steps.size()-2,steps.pop_back())
	assert(P.build("分区",40,grid,[],attrs).edges==0)
	var random = P.preset("错落多边形")
	var before = P.build("分区",40,random)
	random.steps.insert(0,P.Steps.make("value","extra","A.随机"))
	var after = P.build("分区",40,random)
	assert(before.ids==after.ids and before.near==after.near)


func _reject_invalid():
	for test in [[0,"expr","A.面积"],[0,"when","1"],[1,"id","x"],[2,"when","1"],
			[1,"enabled",false],[4,"expr","1 / (A.甲 - 2)"],[4,"expr","A.甲_未知"]]:
		var r = P.preset("规则方格")
		r.steps[test[0]][test[1]] = test[2]
		assert(P.build("分区",40,r).has("error"))
	var grid = P.preset("规则方格")
	grid.steps[0].expr = "0"
	grid.steps[1].expr = "0"
	assert("重合" in P.build("分区",40,grid).error)
	grid.overrides = {"0-5":true}
	assert(P.compile(grid).has("error"))
	var natural = P.preset("自然分区")
	natural.steps[1].expr = "1 / 0"
	assert("代价" in P.build("分区",40,natural).error)
