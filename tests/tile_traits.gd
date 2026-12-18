extends SceneTree
## 直接比较模板、无挂载地块和特性。正式世界、分支另见 originium_surface。
const Types = preload("res://simulation/tiles/tile_types.gd")
const Program = Types.Features
const Paint = Types.Paint


func _initialize():
	var tile = Types.natural()[0].duplicate(true)
	tile.features = Program.examples()
	tile.features[0].attributes["源石数量"] = 10
	var before = tile.duplicate(true)
	var legacy = Types.trial(tile,10,{"湿度":76})
	assert(before==tile and legacy.features[1].fields["苔被"]==24 and legacy.features[10].fields["苔被"]==100)
	assert(legacy.features[1].fields["孕育能量"]==14600)
	var plans = Program.prepare(tile.features).plans
	var first = Program.advance(plans,legacy.rows[0],{"面积":100,"湿度":76},1,"样地",Program.schedule(plans,1))
	assert(first.log.originium["覆盖积能"]=={"count":365,"field":"孕育能量","requested":14600,"actual":14600.0,"reason":""},str(first.log))
	assert(first.log.moss["随湿度生退"].actual==9)
	tile.features = tile.features.map(Program.upgraded)
	assert(Types.trial(tile,10,{"湿度":76})==legacy)
	var check = Program.prepare(tile.features)
	assert(check.held.has(["tile","template","originium"]) and check.owners["苔被"]=="moss")
	tile.features[0] = Program.switch_kind(tile.features[0])
	assert(not Program.prepare(tile.features).held.has(["tile","template","originium"]))
	assert(Types.trial(tile,10,{"湿度":76})==legacy)
	tile.features[0] = Program.switch_kind(tile.features[0])
	var storm = tile.features[0]
	storm.enabled = false
	storm.attributes["孕育能量"] = 20000
	var paused = Types.trial(tile,1,{"湿度":76})
	assert(paused.features[1].fields["孕育能量"]==20000 and not paused.requests)
	assert(paused.features[1].fields["源石覆盖千分比"]==400 and paused.features[1].fields["苔被"]==24)
	storm.exclusive = "覆盖"
	tile.features[1].exclusive = "覆盖"
	assert(Types.problem(tile))
	var field = Program.local("采集")
	field.attributes = {"石材":4,"水利":0,"道路":0}
	field.derived = {"进度":"A.水利+A.道路"}
	field.rules = [_rule("修渠","水利","4"),_rule("铺路","道路","4")]
	for r in field.rules:
		r.op = "转化"
		r.source = "石材"
		r.ratio = 2
	var side = Program.switch_kind(Program.local("观测"))
	side.requires = ["进度","魔力"]
	side.rules = [_rule("记录","魔力","A.进度",2)]
	assert(Program.prepare([side]).error and not Program.portable(side).error)
	tile.attributes = {"魔力":1}
	tile.rules = []
	tile.features = [field,side]
	assert(not Types.problem(tile),str(Types.problem(tile)))
	var trial = Types.trial(tile,1)
	assert(trial.rows[1]["图_魔力"]==9 and trial.rows[1]["图_石材"]==0)
	assert(trial.rows[1]["图_水利"]==4 and trial.rows[1]["图_道路"]==4)
	assert(not trial.features[1].layers)
	tile.features.reverse()
	field.rules.reverse()
	assert(Types.trial(tile,1)==trial)
	side.rules[0].phase = 1
	assert(Types.trial(tile,1).rows[1]["图_魔力"]==1)
	tile.features = [side]
	side.requires = ["魔力"]
	side.rules = [_rule("定期补充","魔力","1")]
	side.rules[0].unit = "月"
	assert(Types.trial(tile,1).rows[1]["图_魔力"]==13)
	side.rules[0].unit = "日"
	side.rules[0].every = 7
	assert(Types.trial(tile,2).rows[2]["图_魔力"]==105)
	side.rules[0].when = "3-A.魔力"
	assert(Types.trial(tile,2).rows[2]["图_魔力"]==3)
	tile.features.append(Program.examples()[0])
	var read = Paint.draw_layers(Program.prepare(tile.features,["魔力"]).plans,{"图_魔力":1},{"面积":100},1)
	assert(read.layers.size()==1 and read.painted==["originium"] and read.layers[0][1].r==4)
	var marker = Program.switch_kind(Program.local("圣地"))
	assert(not Program.portable(marker).error)
	assert(Program.prepare([marker,marker]).error)
	print("TILE TRAITS PASS")
	quit()


func _rule(label,target,amount,phase=1):
	return {"name":label,"unit":"年","every":1,"enabled":true,"phase":phase,"target":target,"when":"1","amount":amount}
