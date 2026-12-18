extends SceneTree

const Model = preload("res://simulation/populations/model.gd")
const Scenarios = preload("res://simulation/populations/scenarios.gd")
const MOVE = {"from":"b", "to":"c", "species":"group_b", "count":1}
var checked := 0
var failed := 0


func _check(condition: bool, label: String) -> void:
	checked += 1
	if not condition:
		failed += 1
		push_error(label)


func _initialize() -> void:
	var sample = JSON.parse_string(FileAccess.get_file_as_string("res://labs/civilization/case.json"))
	var named = sample.duplicate(true)
	for id in named.countries: named.countries[id].pen = id
	var complete = [_social(), _lifecycle(), _species(), _composition(), _player_world(), _expanded(), _bare(sample),
		_migration(named),
		_orders(sample), _creation(), _handoff(), _fall(sample), _refuge()]
	if "with-tiles" in OS.get_cmdline_user_args():
		complete.append(_with_tiles(sample))
	print("checks=%d failed=%d" % [checked, failed])
	if not complete.all(func(done): return done == true) or failed:
		quit(1)
		return
	print("POPULATIONS PASS")
	quit(0)


func _social() -> bool:
	var input = JSON.parse_string(FileAccess.get_file_as_string("res://labs/civilization/populations/origin_world.json"))
	var copy = input.duplicate(true)
	var setup = Model.create_from_packs(input.layout, input.packs)
	var start = setup.state
	_check(setup.ok and input == copy and setup.events[0].data.origins.low == "valley",
		"从起源展开初始人口，保留原始定义")
	_check(start.tiles.low.people.reed == 10 and start.tiles.low.food == 5, "按地块读取起源人口和库存")
	var off = Model.run(start, {"end_year":true})
	_check(off.state == start and off.events.is_empty(), "默认不开启普通自动迁移")
	var result = Model.run(start, input.options)
	_check(result.ok and result.events.size() == 2 and result.world.after.total == 13
		and result.state.countries == start.countries and result.world.before == result.world.after,
		"普通自动迁移不改变世界人数及国家定义")
	var first = result.events[0].data
	_check(first.from == "low" and first.to == "east" and first.count == 3 and first.decision.unmet == 5
		and first.decision.room == 3 and first.decision.attraction == 4, "优先目的地只接收三人")
	_check(not first.has("from_rights") and not first.has("to_rights"), "迁居只记录事实变化")
	_check(result.events[1].data.to == "high" and result.events[1].data.count == 2
		and result.tiles.after.high.groups.reed.count == 3 and result.tiles.after.low.total==5, "次选地接收余下人数")
	_check(result.state.tiles.east.food == 8 and result.state.tiles.low.food == 5
		and result.species.before.reed.mix == result.species.after.reed.mix, "迁移不扣粮，不改变分组总量")
	var saved = JSON.parse_string(JSON.stringify(result.state))
	var again = Model.run(saved, input.options)
	_check(again.state == saved and again.events.is_empty(), "同年读档不重复自动迁移")
	var low = {"from":"low","to":"high","species":"reed","count":1}
	var inside = Model.run(start, {"moves":[low]})
	_check(inside.state.tiles.high.people.reed==2 and inside.state.tiles.low.people.reed==9, "境内迁移守恒")
	var exact = Model.run(start,{"changes":[{"kind":"death","tile":"low","species":"reed","count":2},
		{"kind":"birth","tile":"low","species":"reed","count":2}]})
	_check(exact.state.tiles.low.people.reed == 10, "按族登记减员和新生")
	var change = {"kind":"ownership","tile":"low","from":"hill","to":"port"}
	var received = Model.run(start, {"changes":[change]})
	_check(received.tiles.after.low.groups.reed.count == 10, "易主保留居民")
	var denied = start.duplicate(true)
	denied.tiles.east.deep_allowed = {}
	var closed = Model.run(denied,input.options)
	_check(closed.events.size() == 1 and closed.events[0].data.to == "high"
		and closed.tiles.after.low.total == 8, "地貌不适或容量不足时其余居民留在原地")
	_check(closed.mobility.low == {"need":5,"moved":2,"remaining":3}, "未解决的迁移需求可核对")
	var reverse = start.duplicate(true)
	reverse.tiles.low.near.reverse()
	_check(Model.run(reverse,input.options).events == result.events, "反转邻接表不影响选择")
	var compete = start.duplicate(true)
	compete.tiles.high.food = 0
	compete.tiles.high.near = ["east"]
	compete.tiles.east.near.append("high")
	var shared = Model.run(compete, input.options)
	_check(shared.tiles.after.east.total == 5 and shared.events.size() == 1,
		"两地竞争同一接收地，不重复使用名额")
	var extended = input.layout.duplicate(true)
	extended.tiles["another"] = {"owner":"hill","origin":"valley"}
	var extra = Model.create_from_packs(extended, input.packs)
	_check(extra.ok and extra.reports.hill.after.total == 21, "不同地块复用同一开局起源")
	for key in ["origin","duplicate","sum","unknown","limit"]:
		var bad = input.duplicate(true)
		match key:
			"origin": bad.layout.tiles.low.origin = "x"
			"duplicate": bad.layout.tiles.low.people = {}
			"sum": bad.packs[0].origins.valley.people.reed = 7
			"unknown": bad.packs[0].origins.valley.people["未知"] = 1
			"limit": bad.layout.tiles.east.settlement_limit = -1
		var rejected = Model.create_from_packs(bad.layout, bad.packs)
		if rejected.ok:
			rejected = Model.run(rejected.state, bad.options)
		_check(not rejected.ok and rejected.events.is_empty(), "拒绝无效人数或起源 " + key)
	return true


func _lifecycle() -> bool:
	var input = JSON.parse_string(FileAccess.get_file_as_string("res://labs/civilization/populations/lifecycle.json"))
	var start = Model.create_from_packs(input.layout, input.packs).state
	var initial_countries = start.countries.duplicate(true)
	var r = Model.run(start, input.options)
	_check(r.state.countries == initial_countries, "生死、易主和迁移均不改写建国设定")
	_check(r.ok and r.world.before.total == 12 and r.world.after.total == 13
		and r.world.flows == {"births":2,"deaths":1}, "人口年度收支")
	_check(r.reports.delta.delta == -2 and r.reports.ridge.delta == 3
		and r.reports.delta.flows.released == 3 and r.reports.ridge.flows.gained == 3
		and r.reports.delta.flows.departures == 1 and r.reports.ridge.flows.arrivals == 1, "易主与迁移分别记账")
	_check(r.events[2].kind == "ownership" and r.events[2].countries == ["delta","ridge"]
		and r.events[2].data.count==3, "易主记录人口")
	_check(r.state.tiles.ford.food == 3 and r.state.tiles.ford.people.lichen == 1
		and r.state.tiles.ford.mix.reed == {"unrecorded":2,"乙":1}, "易主保留库存和居民，已知迁入构成不覆盖未知居民")
	var census = Model.census(r.state)
	_check(census.ok and census.species == r.species.after and census.world == r.world.after
		and census.tiles == r.tiles.after, "一次查询与结算结果一致")
	_check(census.species.reed.countries == {"delta":6,"ridge":3}
		and census.species.reed.mix == {"甲":4,"乙":3,"unrecorded":2}, "跨国分组汇总")
	census.tiles.west.groups.reed.mix["甲"] = 100
	_check(r.state.tiles.west.mix.reed["甲"] == 4, "查询只读")
	var released = Model.run(r.state, {"changes":[{"kind":"ownership","tile":"west","from":"delta","to":""},
		{"kind":"birth","tile":"west","species":"reed","count":1}]})
	_check(released.ok and released.world.after.unowned == 7 and released.species.after.reed.unowned == 7
		and released.state.tiles.west.mix.reed.unrecorded == 1 and released.events[1].countries == [],
		"无主地独立增员，新增分组未指定时留空")
	var closed = Model.run(released.state, {"end_year":true})
	_check(closed.state.countries.delta.fallen_year == 3 and closed.world.after.total == 14
		and closed.reports.ridge.flows.arrivals == 7 and closed.world.after.displaced == 0,
		"失去最后一块地后国家退出，居民投靠邻国")
	var claim = {"kind":"ownership","tile":"west","from":"","to":"ridge"}
	var reclaimed = Model.run(released.state, {"changes":[claim]})
	_check(reclaimed.ok and reclaimed.reports.ridge.after.total == 14 and reclaimed.world.after.unowned == 0,
		"接收有居民的无主地")
	_check(not Model.run(closed.state, {"changes":[claim.merged({"to":"delta"},true)]}).ok,
		"不得把地块交给已灭亡的国家")
	var cancel = input.options.duplicate(true)
	cancel.moves[0].count = 99
	var rejected = Model.run(start, cancel)
	_check(not rejected.ok and rejected.state == start and rejected.events == [], "迁移失败一并撤销先前的生死和易主")
	for bad in [{"kind":"ownership","tile":"west","from":"ridge","to":""},
		{"kind":"death","tile":"west","species":"reed","count":6},
		{"kind":"death","tile":"west","species":"reed","count":3,"mix":{"乙":3}},
		{"kind":"birth","tile":"west","species":"reed","count":2,"mix":{"乙":3}},
		{"kind":"birth","tile":"west","species":"reed","count":9007199254740991}]:
		var fail = Model.run(start, {"changes":[bad]})
		_check(not fail.ok and fail.state == start and fail.events.is_empty(), "拒绝无效变动 " + str(bad))
	print("lifecycle ", JSON.stringify(r.world), "  ", JSON.stringify(r.species.after.reed))
	return true


func _with_tiles(sample: Dictionary) -> bool:
	var tiles = load("res://simulation/tiles/model.gd")
	var preset = Model.create(Scenarios.preset_draft("single"))
	for place in preset.state.tiles.values():
		place.food = 1000
	var settled_five = tiles.run(preset.state, {})
	var joined_five = Model.after_tiles(preset.state, settled_five, {"moves":[
		{"from":"home_tuomatou","to":"home_leviathan","species":"human","count":1}],"end_year":true})
	_check(joined_five.ok and joined_five.world.after.total == 1800
		and joined_five.species.after.human.countries == {"tuomatou":254,"leviathan":41}
		and joined_five.state.tiles.home_tuomatou.food == settled_five.state.tiles.home_tuomatou.food
		and joined_five.state.tiles.home_leviathan.food == settled_five.state.tiles.home_leviathan.food,
		"五国先结算再跨境，人口不重复换算，粮食不重复扣除")
	var economic = tiles.economy(preset.state)
	var unchanged = Model.after_tiles(preset.state, economic, {"end_year":true})
	_check(unchanged.ok and unchanged.state == economic.state and unchanged.events.is_empty()
		and unchanged.world.after.total == 1800, "只结算经济时不重复增减人口")
	var newer = preset.state.duplicate(true)
	newer.growth = {"year":1}
	var stale = Model.after_tiles(newer, economic)
	_check(not stale.ok and stale.state == newer and stale.events.is_empty(), "过时结算不得抹除其他模块状态")
	var changed = economic.duplicate(true)
	changed.state.tiles.home_tuomatou.near = []
	_check(not Model.after_tiles(preset.state, changed).ok, "拒绝覆盖既有邻接关系")
	var start = sample.duplicate(true)
	start.tiles.b["mix"] = {"group_b":{"甲":2,"乙":1}}
	var options = {"moves":[MOVE], "end_year":true}
	var settled = tiles.run(start, {})
	var social = JSON.parse_string(FileAccess.get_file_as_string("res://labs/civilization/populations/origin_world.json"))
	var setup = Model.create_from_packs(social.layout, social.packs)
	var crops = tiles.run(setup.state, {"transport":false})
	var exodus = Model.after_tiles(setup.state, crops, social.options)
	_check(exodus.ok and exodus.events[0].data.decision.basis == "settled"
		and exodus.events[0].data.count == 3 and exodus.events[1].data.count == 2
		and exodus.state.tiles.east.food == crops.state.tiles.east.food, "联调使用实缺和余粮，库存不重扣")
	var sources = exodus.events[0].data.decision.source_ids
	_check(crops.events.filter(func(e): return e.kind == "tile_settlement" and e.id in sources).size() == 2,
		"自动迁移引用两端结算依据")
	var dying = tiles.run(setup.state, {"transport":false,"famine_percent":40})
	var survivors = Model.after_tiles(setup.state, dying, social.options)
	_check(survivors.ok and survivors.world.after.total == 11 and survivors.events.size() == 2
		and survivors.events[1].data.count == 3 and Model.census(survivors.state).ok,
		"饥荒死亡后只迁移仍受影响的居民，更新分组")
	var aided = Model.after_tiles(start, settled, {"auto_migrate":true})
	_check(aided.ok and aided.events.is_empty(), "调运补足实缺后不重复迁出")
	var base = Model.after_tiles(start, settled, options)
	_check(base.ok and base.state.tiles.a.food == 6 and base.state.tiles.b.food == 0
		and base.state.tiles.c.food == 3 and base.world.after.total == 20 and base.events.size() == 1,
		"地块调粮 4 后迁移 1，库存只结算一次")
	_check(not Model.after_tiles(base.state, settled).ok, "不能在迁移后复用期初结算")
	var land = start.duplicate(true)
	land.tiles.a["land"] = {"terrain":"test","food_capacity":12,"development":{"road_limit":2}}
	var works = tiles.run(land, {"projects":{"a":{"road":1}}})
	var joined = Model.after_tiles(land, works)
	_check(joined.ok and joined.state.tiles.a.land_state.road == 1
		and joined.state.tiles.a.land_state == works.state.tiles.a.land_state, "保留地块扩展状态")
	var balanced = tiles.run(start, {"death_percent":50,"birth_percent":100})
	var equal = Model.after_tiles(start, balanced)
	_check(equal.ok and equal.world.after.total == equal.world.before.total and equal.world.flows.births == 10
		and equal.world.flows.deaths == 10 and equal.state.tiles.b.mix.group_b.unrecorded > 0,
		"全年净变化为零也要分别同步死亡和出生构成")
	var options_bad = {"moves":[MOVE.merged({"count":99},true)]}
	var rollback = Model.after_tiles(start, settled, options_bad)
	_check(not rollback.ok and rollback.state == start and rollback.events == [], "联调迁移失败回退至结算之前")
	var shortage = tiles.run(start, {"transport":false,"famine_percent":50})
	var hungry = Model.after_tiles(start, shortage, options)
	_check(hungry.ok and hungry.world.flows.deaths == 2 and hungry.world.after.total == 18
		and hungry.tiles.after.b.groups.group_b.count == 1, "饥荒减员后仍可按剩余构成迁移")
	var state = start
	for year in range(1, 7):
		state.year = year
		var snapshot = state.duplicate(true)
		var annual = tiles.run(state, {"birth_percent":50, "death_percent":25,"famine_percent":50})
		var original = annual.duplicate(true)
		var result = Model.after_tiles(state, annual, {"end_year":true})
		_check(result.ok and state == snapshot and original == annual, "两端输入隔离 %d" % year)
		_check(result.world.flows.births == annual.world.births and result.world.flows.deaths == annual.world.deaths
			and result.world.after.total == annual.world.pop_after, "逐年核对生死与总人口 %d" % year)
		for place in state.tiles:
			_check(result.state.tiles[place].food == annual.state.tiles[place].food
				and result.state.tiles[place].people == annual.state.tiles[place].people,
				"逐地核对人数和库存 " + place)
		for event in result.events:
			if event.kind in ["birth", "death"]:
				var matches = annual.events.filter(func(e): return e.id == event.data.source_id)
				_check(matches.size() == 1 and matches[0].kind == "tile_settlement"
					and matches[0].tiles == event.tiles, "变动引用唯一地块结算记录")
		_check(Model.census(result.state).ok, "结算后分组完整")
		if year == 1:
			_check(result.world.after.total == 23, "公共样例指定生死率首年 20 → 23")
			var reverse = annual.duplicate(true)
			reverse.events.reverse()
			_check(Model.after_tiles(state, reverse, {"end_year":true}) == result, "打乱地块事件仍可重演")
		state = JSON.parse_string(JSON.stringify(result.state))
	for issue in ["duplicate","changed","missing","wrong_year","changed_mix","changed_rules","counts"]:
		var broken = settled.duplicate(true)
		var record = broken.events.filter(func(e): return e.kind == "tile_settlement")[0]
		match issue:
			"duplicate": broken.events.append(record)
			"changed": broken.state.tiles.a.people.group_a += 1
			"missing": broken.events.erase(record)
			"wrong_year": record.year = 2
			"changed_mix": broken.state.tiles.b.mix.group_b = {"甲":3}
			"changed_rules": broken.state.countries.tuomatou["required_primary"] = "group_b"
			"counts": record.data.births += 1
		var denied = Model.after_tiles(start, broken, options)
		_check(not denied.ok and denied.state == start and denied.events == [], "拒绝无效地块凭据 " + issue)
	print("tiles    six years  ", JSON.stringify(Model.census(state).world))
	return true


func _eight() -> Dictionary:
	var trial = JSON.parse_string(FileAccess.get_file_as_string("res://labs/civilization/populations/eight_world.json"))
	trial.packs.append({"species":Scenarios.basic_species()})
	return trial


func _species() -> bool:
	var input = _eight()
	var setup = Model.create_from_packs(input.layout, input.packs)
	_check(setup.ok and setup.state.species.size() == 8, "独立种族包与新国家组装")
	_check(setup.events[0].data.mix.hill.newt.female == 2, "建国记录保留构成")
	var original = setup.state.duplicate(true)
	var result = Model.run(setup.state, input.options)
	_check(result.ok and setup.state == original and result.state.species == original.species, "种族定义独立于迁移")
	_check(result.world.before == result.world.after and result.world.after.total == 22, "八族按族守恒")
	_check(result.tiles.before.hill.total == 12 and result.tiles.after.hill.total == 12
		and result.tiles.after.bay.total == 10, "地块人口汇总")
	_check(result.events[0].data.mix.female == 2 and result.state.tiles.hill.mix.newt.female == 0
		and result.state.tiles.bay.mix.newt.female == 2, "迁移记录和两端构成一致")
	_check(result.tiles.after.hill.groups.sign.mix == {"unrecorded":2}
		and not result.state.tiles.hill.mix.has("sign"), "无记录仅在查询时显示，不创建假数据")
	var extended = original.duplicate(true)
	extended.species.newt["terms"] = {"custom":{"source":"external","values":[1,2]}}
	extended.species.sign["skills"] = ["external"]
	var with_data = Model.run(extended, input.options)
	_check(with_data.state.species == extended.species and with_data.tiles == result.tiles
		and with_data.events == result.events, "扩展资料透传，通用层不执行词条")
	with_data.tiles.after.hill.groups.newt.mix.male = 77
	_check(with_data.state.tiles.hill.mix.newt.male == 2, "查询数据与地块人口隔离")
	print("eight    ", JSON.stringify(result.world.after))
	return true


func _composition() -> bool:
	var input = _eight()
	var state = Model.create_from_packs(input.layout, input.packs).state
	var order = input.options.moves[0].duplicate(true)
	order.erase("mix")
	var auto = Model.run(state, {"moves":[order]})
	_check(auto.events[0].data.mix == {"female":1,"male":1}
		and auto.tiles.after.bay.groups.newt.mix == {"female":1,"male":3}, "自动分配，按地块统计构成")
	var back = JSON.parse_string(JSON.stringify(auto.state))
	var replay = Model.run(back, {})
	_check(replay.tiles.after == auto.tiles.after and replay.events == [], "读档后重算无叠加")
	var untracked = state.duplicate(true)
	untracked.tiles.hill.erase("mix")
	var mixed = Model.run(untracked, {"moves":[order]})
	_check(mixed.state.tiles.bay.mix.newt.unrecorded == 2
		and mixed.tiles.after.bay.groups.newt.mix.unrecorded == 2, "构成未知不臆造比例")
	for invalid in [{"female":3}, {"female":1}, {"female":-1,"male":3}, {"male":0.5,"female":1.5}, {"other":2}]:
		var failure = Model.run(state, {"moves":[order.merged({"mix":invalid})]})
		_check(not failure.ok and failure.state == state and failure.events.is_empty(), "构成错误整批回滚")
	var bad = state.duplicate(true)
	bad.tiles.hill.mix.newt.male = 3
	_check(not Model.run(bad, {}).ok, "拒绝地块构成与总人数不符")
	var custom = {"year":1,"countries":{"x":{"name":"测试国"}},
		"species":{"p":{"name":"自建族"}},
		"tiles":{"a":{"owner":"x","near":["b"],"people":{"p":6},"mix":{"p":{"甲":1,"乙":3,"丙":2}}},
			"b":{"owner":"x","near":["a"],"people":{}}}}
	var built = Model.create(custom)
	for n in range(1, 7):
		var move = {"from":"a","to":"b","species":"p","count":n}
		var moved = Model.run(built.state, {"moves":[move]})
		var start = custom.tiles.a.mix.p
		var end = moved.state.tiles
		var total = 0
		for key in start:
			var received = end.b.mix.p.get(key, 0)
			total += received
			_check(received >= 0 and end.a.mix.p[key] + received == start[key], "自建分组跨地守恒")
		_check(total == n, "分组人数之和等于指令人数")
		var sorted = custom.duplicate(true)
		sorted.tiles.a.mix.p = {"丙":2,"乙":3,"甲":1}
		_check(Model.run(Model.create(sorted).state, {"moves":[move]}) == moved, "调换分组顺序结果不变")
	return true


func _player_world() -> bool:
	var input = JSON.parse_string(FileAccess.get_file_as_string("res://labs/civilization/populations/player_world.json"))
	var original = input.duplicate(true)
	var setup = Model.create_from_packs(input.layout, input.packs)
	_check(setup.ok and setup.events.size() == 2 and not setup.state.countries.has("haven"),
		"按地图选国，不要求所有模板参演")
	var reversed = input.packs.duplicate()
	reversed.reverse()
	_check(Model.create_from_packs(input.layout, reversed) == setup, "定义顺序不影响跨包引用")
	var state = JSON.parse_string(JSON.stringify(setup.state))
	var moved = Model.run(state, input.options)
	_check(moved.ok and moved.world.before == moved.world.after and moved.world.after.total == 9,
		"纯自建世界存取和迁移")
	_check(moved.reports.ridge.after.total==5 and moved.reports.delta.after.total==4,"跨境人口合计")
	_check(moved.state.species.reed.traits.habitat == ["水岸","湿地"]
		and moved.state.countries == setup.state.countries, "自定义结构化特性和制度原样保留")
	var alternative = input.options.duplicate(true)
	alternative.moves[0].species = "echo"
	var shifted = Model.run(state, alternative)
	_check(shifted.ok and shifted.state.tiles.east.people.echo==2,"自建种族同样可以跨境迁移")
	_check(input == original, "不改写地图、内容包和指令")
	input.packs[0].species.reed.traits.habitat.clear()
	_check(setup.state.species.reed.traits.habitat.size() == 2,
		"修改模板不影响已开局快照")
	var packs = original.packs.duplicate(true)
	packs.append({"species":{"haven":{"name":"浮石"}}})
	var layout = {"year":7,"tiles":{"孤岛":{"owner":"haven","people":{"haven":3,"lichen":1}}}}
	var island = Model.create_from_packs(layout, packs)
	_check(island.ok and island.state.countries.size() == 1 and island.state.species.size() == 4
		and island.reports.haven.after.total == 4,
		"新地图复用旧定义，同编号跨表独立，无需国徽、制度或译笔")
	var renamed = island.state.duplicate(true)
	renamed.species.haven.name = "新族名"
	renamed.countries.haven.name = "新国名"
	_check(Model.run(renamed, {}).reports.haven.after == island.reports.haven.after, "改名不影响结算")
	var split = original.layout.duplicate(true)
	split.tiles.west.people["haven"] = 2
	var added = Model.create_from_packs(split, packs)
	_check(added.reports.delta.after.total == 8, "后加族群计入总数")
	for conflict in [{"species":{"reed":{"name":"重复"}}},{"countries":{"haven":{"name":"重复"}}}]:
		var result = Model.create_from_packs(layout, packs + [conflict])
		_check(not result.ok and result.events == [] and result.error.contains("编号重复"), "拒绝同表覆盖")
	var invalid = original.packs.duplicate(true)
	invalid[1].countries.ridge.required_primary = "missing"
	var rejected = Model.create_from_packs(original.layout, invalid)
	_check(not rejected.ok and rejected.error.contains("主体族"), "主体族须已登记")
	_check(not Model.create_from_packs(original.layout, [original.packs[0]]).ok, "缺失国家包")
	_check(not Model.create_from_packs(original.layout, [original.packs[1]]).ok, "缺失种族包")
	print("custom   ", JSON.stringify(moved.reports.ridge.after))
	return true


func _expanded() -> bool:
	var pack = {"species":{}, "countries":{}}
	var layout = {"year":8, "tiles":{}}
	var moves = []
	var size := 24
	for i in size:
		var id = str(i)
		var prev = str(posmod(i - 1, size))
		var next = str((i + 1) % size)
		pack.countries[id] = {"name":"同名国"}
		pack.species[id] = {"name":"同名族"}
		layout.tiles[id] = {"owner":id, "people":{id:3}, "near":[prev, next]}
		moves.append({"from":id, "to":next, "species":id, "count":1})
	var setup = Model.create_from_packs(layout, [pack])
	var result = Model.run(setup.state, {"moves":moves, "end_year":true})
	_check(result.ok and result.world.after.total == 3 * size and result.world.before == result.world.after
		and result.events.size() == size, "24 国环形迁移按族守恒")
	for id in pack.countries:
		var report = result.reports[id]
		_check(report.after.people[id] == 2 and report.after.people.size() == 2
			and report.delta == 0 and report.event_ids.size()==2,
			"同名国、族、地块按编号独立结算 " + id)
	return true


func _bare(sample: Dictionary) -> bool:
	var founded = Model.create(sample)
	var raw = Model.run(sample, {"moves":[MOVE]})
	_check(founded.ok and raw.ok and raw.world.after.total == 20, "公共样例直接建国和迁移")
	_check(not raw.reports.leviathan.after.has("rights"),"国家报告不按身份拆分")
	_check(raw.reports.tuomatou.pen == "" and raw.state.countries == sample.countries, "不推断国家附属字段")
	return true


func _migration(sample: Dictionary) -> bool:
	var input = sample.duplicate(true)
	input["other_module"] = {"future":[{"x":12}]}
	input.tiles.b["industry"] = {"tools":2}
	var snapshot = input.duplicate(true)
	var options = {"moves":[MOVE.duplicate()]}
	var result = Model.run(input, options)
	_check(result.ok and input == snapshot and options == {"moves":[MOVE]}, "不得改写调用方数据")
	var expected = snapshot.duplicate(true)
	expected.tiles.b.people.group_b = 2
	expected.tiles.c.people.group_b = 5
	expected["population_seq"] = 1
	_check(result.state == expected, "除乙族两地人数、事件序号外完整保留快照")
	_check(result.events.size() == 1, "跨境只记一笔")
	var entry = result.events[0]
	var d = entry.data
	var port = result.reports.tuomatou
	var sea = result.reports.leviathan
	_check(entry.kind == "migration" and entry.year == 1 and entry.tiles == ["b", "c"]
		and entry.countries == ["tuomatou", "leviathan"], "公共事件字段")
	_check(port.event_ids == [entry.id] and sea.event_ids == [entry.id], "两国同源")
	_check(port.pen == "tuomatou" and sea.pen == "leviathan", "译笔按国家选择")
	_check(d.species == "group_b" and d.count == 1 and d.from_country == "tuomatou"
		and d.to_country == "leviathan" and [d.from_before,d.from_after,d.to_before,d.to_after] == [3,2,4,5],
		"逐地、逐族追溯")
	_check([port.before.total, port.after.total, port.delta, sea.before.total, sea.after.total, sea.delta]
		== [14, 13, -1, 6, 7, 1], "国别净变化")
	_check(result.world.before == result.world.after and result.world.after.total == 20
		and result.world.after.people == {"group_a":11,"group_b":9}, "世界按族守恒")
	print("b -> c  ", JSON.stringify(entry))
	print("reports  ", JSON.stringify(result.reports))
	print("world    ", JSON.stringify(result.world))
	var shuffled = input.duplicate(true)
	shuffled.tiles = {"c":input.tiles.c, "b":input.tiles.b, "a":input.tiles.a}
	_check(Model.run(shuffled, options) == result, "调换地块顺序结果不变")
	_check(Model.run(input, options) == result, "相同输入可重演")
	var restored = JSON.parse_string(JSON.stringify(result.state))
	var back = Model.run(restored, {"moves":[{"from":"c","to":"b","species":"group_b","count":1}]})
	# JSON 把整数读作 float，字典深比较区分两者，两边都按读档格式核对。
	_check(JSON.parse_string(JSON.stringify(back.state.tiles)) == JSON.parse_string(JSON.stringify(input.tiles)),
		"同年迁返恢复各地人数")
	_check(back.events[0].id != entry.id, "同年读回编号不重用")
	result.state.other_module.future[0].x = 77
	_check(input == snapshot, "返回值与原数据深层隔离")
	return true


func _orders(sample: Dictionary) -> bool:
	var idle = Model.run(sample, {})
	_check(idle.ok and idle.state == sample and idle.events.is_empty(), "空操作")
	var custom = sample.duplicate(true)
	custom.countries.leviathan["pen"] = "custom"
	var open_state = Model.create(custom).state
	var accepted = Model.run(open_state, {"moves":[MOVE]})
	_check(accepted.reports.leviathan.pen == "custom", "保留自选译笔")
	var grown = accepted.state.duplicate(true)
	grown.year += 1
	grown.countries.leviathan.tech += 1
	var next = Model.run(grown, {"changes":[{"kind":"birth", "tile":"c", "species":"group_a", "count":8}]})
	_check(next.ok and next.state.countries.leviathan.tech == open_state.countries.leviathan.tech + 1
		and next.reports.leviathan.after.total == 15, "成长和新增居民分别结算")
	for value in [0, -1, 1.25, "1", true, null, INF, NAN, 4]:
		var order = MOVE.duplicate()
		order.count = value
		var invalid = Model.run(sample, {"moves":[order]})
		_check(not invalid.ok and invalid.state == sample and invalid.events == [], "拒绝人数 %s" % value)
	for diff in [{"from":"a"}, {"from":"c"}, {"from":"z"}, {"to":"z"}, {"species":"z"}]:
		var invalid = Model.run(sample, {"moves":[MOVE.merged(diff, true)]})
		_check(not invalid.ok and invalid.state == sample, "拒绝错误路径或族号 " + str(diff))
	var rollback = Model.run(sample, {"moves":[MOVE, MOVE.merged({"count":3}, true)]})
	_check(not rollback.ok and rollback.state == sample and rollback.events == []
		and rollback.error.begins_with("moves[1]"), "第二笔超额整批回滚")
	var domestic = Model.run(sample, {"moves":[MOVE.merged({"to":"a"}, true), MOVE]})
	_check(domestic.events[0].countries == ["tuomatou"] and domestic.reports.tuomatou.delta == -1
		and domestic.reports.tuomatou.event_ids.size() == 2, "国内迁移不重复计账")
	return true


func _handoff() -> bool:
	var pack = Scenarios.preset_pack("single")
	var layout = {"year":23, "seed":712, "tiles":{
		"delta":{"owner":"tuomatou","origin":"tuomatou","near":["bay"],"food":71,"land":{"terrain":"plain"}},
		"bay":{"owner":"leviathan","origin":"leviathan","near":["delta","hill"],"food":9},
		"hill":{"near":["bay"],"land_state":{"road":2}}}}
	var snapshot = layout.duplicate(true)
	var copy = pack.duplicate(true)
	var start = Model.create_from_packs(layout, [pack])
	_check(start.ok and layout == snapshot and pack == copy and not pack.has("tiles"),
		"只读取预设内容，保留调用方地图")
	_check(start.state.people_per_point == 100 and start.state.year == 23 and start.state.seed == 712
		and start.state.countries.size() == 2 and start.state.species.size() == 8
		and start.world.after.total == 500 and start.events.size() == 2, "按地图选国，起源只换算一次")
	_check(start.state.tiles.hill.people.is_empty() and start.state.tiles.hill.owner == ""
		and start.state.tiles.hill.land_state.road == 2 and start.state.tiles.delta.food == 71
		and start.state.tiles.delta.land == layout.tiles.delta.land, "空地不生成居民，原有土地与库存不变")
	var reloaded = JSON.parse_string(JSON.stringify(start.state))
	var result = Model.run(reloaded, {"moves":[{"from":"delta","to":"bay","species":"human","count":1}]})
	_check(result.ok and result.state.people_per_point == 100 and result.state.year == 23
		and result.species.after.human.countries == {"tuomatou":254,"leviathan":41}
		and result.reports.tuomatou.event_ids == result.reports.leviathan.event_ids,
		"存读后实际迁移一人且不自行推进年份")
	for invalid in [0, -1, 0.2, "100", 10]:
		var mismatch = Model.create_from_packs(layout.merged({"people_per_point":invalid}), [pack])
		_check(not mismatch.ok and mismatch.events.is_empty(), "拒绝无效或冲突的人口单位")
	var custom = {"countries":{"isle":{"name":"自建国"}},"species":{"custom":{"name":"自建族"}}}
	var more = layout.duplicate(true)
	more.tiles.hill.merge({"owner":"isle","people":{"custom":7}})
	var mixed = Model.create_from_packs(more, [pack, custom])
	_check(mixed.ok and mixed.world.after.total == 507 and mixed.reports.isle.after.total == 7,
		"玩家自建居民和预设居民同局不重复换算")
	var vacant = {"year":1,"countries":{},"species":{},"tiles":{"field":{"people":{},"owner":""}}}
	var empty = Model.run(vacant, {"end_year":true})
	_check(empty.ok and empty.state == vacant and empty.events.is_empty(), "无人世界无需建国")
	print("handoff year=", result.state.year, " scale=", result.state.people_per_point,
		" population=", result.world.after.total, " moved=", result.events[0].data.count)
	return true


func _creation() -> bool:
	_check(not Model.create(Scenarios.preset_draft("")).ok, "二刺螈仌无默认定案")
	var species = Scenarios.basic_species()
	_check(Scenarios._allocate({"human":1, "elf":1, "dwarf":1}, 5, species)
		== {"dwarf":2, "elf":2, "human":1}, "无法整分时按余数与族号分配")
	for invalid in [{}, {"unknown":1}, {"elf":0}, {"human":-2}, {"elf":0.1}, {"dwarf":"1"}]:
		_check(Scenarios._allocate(invalid, 300, species).is_empty(), "拒绝无效权重或未知族号")
	for mode in ["single", "ruling"]:
		var legacy = Model.create(Scenarios.five_draft(mode))
		_check(legacy.ok and legacy.world.after.total == 18 and legacy.reports.tuomatou.after.people.group_b == 1,
			"旧成长试算仍用原来的 18 单位")
		var draft = Scenarios.preset_draft(mode)
		var snapshot = draft.duplicate(true)
		var setup = Model.create(draft)
		_check(setup.ok and draft == snapshot and setup.events.size() == 5, "五国创建 " + mode)
		_check(setup.world.after.total == 1800 and setup.state.people_per_point == 100
			and setup.world.before == setup.world.after, "旧人口点仅在建局时乘 100")
		_check(setup.state.species == species and species.size() == 8, "五国只引用八族名录")
		_check(setup.reports.tuomatou.after.people == {"human":255,"merfolk":24,"dwarf":15,"elf":6}
			and setup.reports.leviathan.after.people == {"merfolk":160,"human":40}, "四族港口与鲛人为主的海上城邦")
		var shared = Model.run(setup.state, {"moves":[{"from":"home_tuomatou","to":"home_leviathan",
			"species":"human","count":1}], "end_year":true})
		_check(shared.ok and shared.world.after.total == 1800
			and shared.species.after.human.countries == {"tuomatou":254,"leviathan":41}
			and shared.species.after.merfolk.countries == {"tuomatou":24,"leviathan":160},
			"一名居民跨境不放大人数，鲛人不变")
		_check(shared.events.size() == 1
			and shared.reports.tuomatou.event_ids == [shared.events[0].id]
			and shared.reports.leviathan.event_ids == [shared.events[0].id], "两国引用同一笔跨境迁移")
		for id in setup.reports:
			var report = setup.reports[id]
			var country = setup.state.countries[id]
			_check(report.pen == id and country.crest == id
				and not country.story.is_empty() and not country.has("pop"), "原文、国徽、译笔 " + id)
			print("preset ", mode, " ", country.name, " ", report.after.total, " ", JSON.stringify(report.after.people))
		_check(setup.reports.chong.after.people == {"swarm":600}
			and setup.reports.mingmingming.after.people == {"sign":400}, "两个特殊单族")
		var newts = setup.reports.niciyuan.after
		if mode == "ruling":
			_check(newts.people == {"newt":200,"orc":100}, "混居方案初始人数单独第一")
			var exit = Model.run(setup.state, {"moves":[{"from":"home_niciyuan","to":"home_mingmingming",
				"species":"orc","count":1}]})
			_check(exit.reports.mingmingming.after.people.orc==1, "跨境保留族别")
		else:
			_check(newts.people == {"newt":300}, "单族方案")
		print("five ", mode, "  ", JSON.stringify(setup.world.after))
		var moved = Model.run(setup.state, {"moves":[{"from":"home_chong","to":"home_leviathan",
			"species":"swarm","count":1}]})
		_check(moved.state.species == draft.species and moved.reports.leviathan.after.people.swarm == 1
			and moved.reports.leviathan.pen == "leviathan", "新到族群保留特性且不移植国家译笔")
	var base = Scenarios.preset_draft("single")
	base.tiles.home_tuomatou.people = {"human":7, "sign":2}
	var revised = Model.create(base)
	_check(revised.ok and revised.reports.tuomatou.after.total == 9, "可指定初始多族人数")
	_check(not Model.create(revised.state).ok, "不能重复建国")
	for problem in ["unknown", "count", "empty", "owner", "primary", "name", "pop", "nested"]:
		var bad = base.duplicate(true)
		match problem:
			"unknown": bad.tiles.home_chong.people["missing"] = 2
			"count": bad.tiles.home_chong.people.swarm = 0.5
			"empty": bad.tiles.home_chong.people = {}
			"owner": bad.tiles.home_chong.owner = "missing"
			"primary": bad.countries.tuomatou.required_primary = "missing"
			"name": bad.countries.chong.name = ""
			"pop": bad.countries.chong["pop"] = 6
			"nested": bad.countries.chong["stats"] = {"pop":6}
		var rejected = Model.create(bad)
		_check(not rejected.ok and rejected.events == [] and rejected.state == bad, "建国校验 " + problem)
	return true


func _refuge() -> bool:
	var input = JSON.parse_string(FileAccess.get_file_as_string("res://labs/civilization/populations/refuge_world.json"))
	input.packs.append({"species":Scenarios.basic_species()})
	var setup = Model.create_from_packs(input.layout, input.packs)
	var start = setup.state
	_check(start.countries.haven.standby and setup.events.size() == 2, "预设城邦开局无居民，不能凭空立国")
	var safe = Model.run(start, {"end_year":true})
	_check(safe.events.is_empty() and safe.state == start, "全国 3、2、2，未过半但单独第一")
	var pending = Model.run(start, {"changes":input.options.changes})
	_check(not pending.state.countries.niciyuan.has("fallen_year"), "中途并列等到年末裁定")
	var result = Model.run(start, input.options)
	_check(result.ok and result.state.countries.niciyuan.fallen_year == 1, "全国并列第一触发灭国")
	var fall = result.events[1]
	_check(fall.kind == "fall" and fall.data.reason == "lost_primary" and fall.data.primary_count == 2
		and fall.data.largest_other == 2 and fall.data.population == 6, "保存判定时全国分族人数")
	_check(result.world.after.total == 9 and result.world.after.displaced == 4 and result.world.after.unowned == 4
		and result.reports.niciyuan.flows.released == 6 and result.reports.port.flows.arrivals == 2,
		"流民是无主居民子集，不重复记账")
	var migration = result.events.filter(func(e): return e.kind == "migration")[0]
	_check(migration.data.path == ["plain","crossing","bank"] and migration.data.source_id == fall.id
		and migration.id in result.reports.port.event_ids and migration.id in result.reports.niciyuan.event_ids,
		"跨无主地投靠接收国，双方共用记录")
	_check(result.state.tiles.fort.food == 6 and result.tiles.after.fort.groups.newt.mix == {"甲":1,"乙":1}
		and result.state.tiles.fort.displaced.origin == "niciyuan", "无法迁居时粮食和构成留在原地")
	var retry = Model.run(result.state, {"end_year":true})
	_check(retry.events.is_empty() and retry.state == result.state, "同年重复结算不重试")
	var later = JSON.parse_string(JSON.stringify(result.state))
	later.year = 2
	var city = Model.run(later, {"end_year":true})
	_check(city.ok and city.events.size() == 1 and city.events[0].data.reason == "refuge_city"
		and city.state.tiles.fort.owner == "haven" and city.reports.haven.flows.gained == 4
		and city.world.after.displaced == 0 and city.state.countries.size() == start.countries.size(),
		"次年仍无接收国，只激活预设城邦")
	_check(city.world.after.total == 9 and city.species.after.newt.countries == {"haven":2}
		and city.reports.haven.after.people.newt == 2, "城邦接收不改族别与总人数")
	var no_city = input.layout.duplicate(true)
	no_city.tiles.fort.erase("refuge_city")
	var ordinary = Model.create_from_packs(no_city, input.packs)
	var stuck = Model.run(ordinary.state, input.options)
	for year in [2,3,4]:
		stuck.state.year = year
		stuck = Model.run(stuck.state, {"end_year":true})
		_check(stuck.events.size() == 1 and stuck.events[0].kind == "refuge_wait"
			and stuck.state.countries.size() == 2 and stuck.world.after.displaced == 4, "没有预设就继续等待")
	var available = input.packs.duplicate(true)
	var open_layout = input.layout.duplicate(true)
	open_layout.tiles.bank.erase("deep_allowed")
	var all_open = Model.create_from_packs(open_layout, available)
	var admitted = Model.run(all_open.state, input.options)
	_check(admitted.world.after.displaced == 0 and admitted.reports.port.after.total == 9
		and admitted.state.tiles.bank.mix.newt == {"甲":1,"乙":1} and admitted.state.countries.haven.standby,
		"有接收国时优先迁走并保留分组")
	var five = Model.create(Scenarios.preset_draft("ruling"))
	var lost = Model.run(five.state, {"changes":[{"kind":"birth","tile":"home_niciyuan",
		"species":"orc","count":100}],"end_year":true})
	_check(lost.ok and lost.state.countries.niciyuan.fallen_year == 1 and lost.world.after.total == 1900
		and lost.state.countries.size() == 5 and lost.reports.niciyuan.after.total == 0, "五国样例二刺猿并列第一灭国")
	var wait_state = stuck.state.duplicate(true)
	wait_state.year += 1
	wait_state.tiles.plain.deep_allowed = {"human":true}
	var bridge = {"kind":"ownership","tile":"plain","from":"","to":"port"}
	var later_port = Model.run(wait_state, {"changes":[bridge],"end_year":true})
	_check(later_port.world.after.displaced == 4, "即使国境已相邻也遵守适居限制")
	var relink = input.layout.duplicate(true)
	relink.tiles.bank.near = []
	relink.tiles.crossing.near = ["plain"]
	var isolated = Model.create_from_packs(relink, available)
	var cut = Model.run(isolated.state, input.options)
	_check(cut.world.after.displaced == 6 and cut.world.after.total == 9, "没有通路时不能跨海迁入")
	cut.state.year = 2
	var reachable = Model.run(cut.state, {"changes":[{"kind":"ownership","tile":"crossing",
		"from":"","to":"port"}],"end_year":true})
	_check(reachable.reports.port.flows.arrivals == 6 and reachable.state.countries.haven.standby
		and reachable.world.after.displaced == 0, "次年通路恢复，预设城邦让位于可达的接收国")
	var chain_packs = available.duplicate(true)
	chain_packs[0].countries.port.required_primary = "elf"
	var chain_layout = no_city.duplicate(true)
	chain_layout.tiles.bank.erase("deep_allowed")
	chain_layout.tiles.bank.people.elf = 2
	var chain_start = Model.create_from_packs(chain_layout, chain_packs)
	var chain = Model.run(chain_start.state, input.options)
	_check(chain.ok and chain.state.countries.port.fallen_year == 1
		and chain.world.after.displaced == 8 and chain.world.after.total == 8,
		"接收国并列后也按同一规则判定，全部灭国仍保留人口")
	var reordered = chain_start.state.duplicate(true)
	reordered.tiles.plain.near.reverse()
	reordered.countries = {"port":reordered.countries.port,"niciyuan":reordered.countries.niciyuan}
	_check(Model.run(reordered,input.options).events == chain.events, "颠倒邻接和国家顺序不改流民事件")
	var invalid = input.layout.duplicate(true)
	invalid.tiles.fort.refuge_city = "port"
	_check(not Model.create_from_packs(invalid,input.packs).ok, "拒绝冒用普通国家作预备城邦")
	print("refuge   ", JSON.stringify(result.world.after), " next ", JSON.stringify(city.world.after))
	return true


func _fall(sample: Dictionary) -> bool:
	var state = sample.duplicate(true)
	state.tiles.a.people = {}
	state.tiles.b.people = {"group_b":1}
	var deferred = Model.run(state, {"moves":[MOVE]})
	_check(deferred.events.size() == 1 and deferred.state.tiles.b.owner == "tuomatou", "等待年末")
	var result = Model.run(state, {"moves":[MOVE], "end_year":true})
	_check(result.events.size() == 2 and result.events[1].kind == "fall"
		and result.events[1].tiles == ["a","b"] and result.reports.leviathan.event_ids.size() == 1, "失地与末年记录")
	_check(result.state.tiles.a.owner == "" and result.state.tiles.b.owner == ""
		and result.state.tiles.b.food == 1 and result.state.countries.tuomatou.fallen_year == 1, "释放辖地，保留库存与国家档案")
	_check(result.state.species == state.species and result.world.after.people.group_b == 5
		and result.reports.leviathan.after.people.group_b == 5, "灭国后同族存续")
	var repeat = Model.run(result.state, {"end_year":true})
	_check(repeat.ok and repeat.events.is_empty() and repeat.state == result.state, "不重复灭国")
	var edge = sample.duplicate(true)
	edge.tiles.a.owner = null
	var unowned = Model.run(edge, {})
	_check(unowned.world.after.unowned == 8 and unowned.world.after.total == 20
		and unowned.reports.tuomatou.after.total == 6, "无主居民只计世界")
	print("fall     ", JSON.stringify(result.events[1]), " surviving group_b=", result.world.after.people.group_b)
	return true
