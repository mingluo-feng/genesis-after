extends SceneTree
const Sim = preload("res://simulation/core/simulation.gd")
const Records = preload("res://game/history/records.gd")
const Journal = preload("res://game/history/chronicle.gd")
const Model = Sim.Production
const PACK = {"rows":[
	{"id":"fishing","name":"渔业","work":"direct","outputs":{"粮食":240}},
	{"id":"ship","name":"造船","work":"direct","outputs":{"物料":10,"船只":5}},
	{"id":"school","name":"航海学","work":"direct","outputs":{"研究":3}},
	{"id":"trade","name":"商贸","work":"direct","outputs":{"矿产":2,"驼兽":1,"贝币":18}}]}
const PREFS = {"fishing":60,"ship":20,"school":10,"trade":10}


static func make(pack,preferences):
	var w = Sim.new(false)
	var map = Sim.RegionWorld.new()
	var regional = w.cfg.world_maps.regional
	map.build_tiles("渔港",int(regional.sea),int(regional.hills),60,regional)
	var stock = w.rules.STARTING_STOCK.duplicate()
	stock.foodPerPop = 0
	assert(w.set_world({"regions":map,"production":pack,"stock":stock}))
	var p = w.Packs.builtin("tuomatou").duplicate(true)
	p.industries = preferences
	assert(w.configure({"tuomatou":p}))
	w.start("渔港")
	return w


func _migration():
	var upgrade = preload("res://game/world/world_upgrade.gd")
	var lib = upgrade.Library
	var title = "海港转换"
	var path = lib.ROOT+"world/"+title.sha256_text()+".json"
	assert(not DirAccess.dir_exists_absolute(lib.ROOT),"请在新的隔离目录运行")
	assert(DirAccess.make_dir_recursive_absolute(lib.ROOT+"world")==OK)
	var source = JSON.parse_string(FileAccess.get_file_as_string("res://data/worlds/无名之地.json"))
	assert(not lib.Openings.unpack(source.data))
	source.version = 2
	source.title = title
	source.id = title.sha256_text().left(32)
	source.catalog.id = source.id
	source.data.erase("production")
	source.data.erase("basis")
	var catalog = Model.new()
	for p in source.data.bundled.values(): p.industries = catalog.target(p.industries)
	assert(not lib._write(path,source))
	var digest = FileAccess.get_sha256(path)
	assert(not upgrade.upgrade_worlds())
	assert(FileAccess.get_sha256(lib.ROOT+"originals/world/"+digest+".json")==digest)
	var ids = {}
	var migrated = lib.list_entries("world",ids)[title]
	assert(ids[title]==source.id and migrated.production==Model.defaults())
	assert(migrated.basis==Sim.WorldBasis.defaults())
	assert(migrated.bundled.tuomatou.industries.farm==65)
	var after = FileAccess.get_sha256(path)
	assert(after!=digest and not upgrade.upgrade_worlds() and FileAccess.get_sha256(path)==after)
	# 上一版已有世界基底但没有能力效果。
	source.data = migrated.duplicate(true)
	source.data.basis.erase("effects")
	source.data.basis.skills.tech.cost = 2.0
	assert(not lib._write(path,source))
	assert(not upgrade.upgrade_worlds())
	var updated = lib.list_entries("world")[title]
	assert(updated.basis.effects==Sim.WorldBasis.Effects.catalog() and updated.basis.skills.tech.cost==2)
	source.data = updated.duplicate(true)
	source.data.basis.effects = Sim.WorldBasis.Effects.DEFAULTS.duplicate()
	source.data.basis.effects.explore = "A.统治 * 2"
	assert(not lib._write(path,source))
	assert(not upgrade.upgrade_worlds())
	var converted = lib.list_entries("world")[title]
	assert(converted.basis.effects.explore.formula=="A.统治 * 2")
	assert(converted.basis.effects.explore.target=="explore")
	converted.basis.erase("metrics")
	converted.basis.erase("templates")
	converted.basis.actions.explore = "A.科技 - 1"
	source.data = converted
	assert(not lib._write(path,source))
	assert(not upgrade.upgrade_worlds())
	converted = lib.list_entries("world")[title]
	assert(converted.basis.templates==Sim.WorldBasis.Templates.defaults() and not converted.basis.metrics)
	assert(converted.basis.actions.explore=="A.科技 - 1")
	converted.basis.actions.clear()
	converted.basis.templates.clear()
	converted.basis.effects.clear()
	source.data = converted
	assert(not lib._write(path,source))
	assert(not upgrade.upgrade_worlds())
	assert(lib.list_entries("world")[title].basis.effects.is_empty() and not lib.list_entries("world")[title].basis.templates)
	var w = make(Model.defaults(),[65,20,15])
	w.step()
	var slot = Records.read_slot(Records.store(w))
	slot.world_setup.erase("production")
	slot.world_setup.erase("basis")
	slot.civilizations.tuomatou.industries = [65,20,15]
	var loaded = Records.restore_data(slot)
	assert(loaded and loaded.world_setup.production==Model.defaults() and loaded.history==w.history)


func _initialize():
	_migration()
	var plan = {"bundled":{"a":{"industries":[65,20,15]}}}
	assert(not Model.convert(plan))
	assert(plan.bundled.a.industries=={"farm":65.0,"mine":20.0,"lab":15.0})
	assert(not Model.convert(plan))
	var bad = PACK.duplicate(true)
	bad.rows[0].outputs["粮食"] = -1
	assert(Model.problem(bad))
	bad.rows[0] = bad.rows[1]
	assert(Model.problem(bad))
	var w = make(PACK,PREFS)
	var c = w.nations.tuomatou
	assert(c.shares.map(func(v):return int(v))==[60,20,10,10])
	var before = Records.fingerprint(w)
	var b = w.preview(c,c.shares)
	assert(Records.fingerprint(w)==before)
	assert(b.crew==[180,60,30,30] and b.active==b.crew and b.idle==0)
	assert(b.products["粮食"]==432 and b.harvest==432 and b.goods["船只"]==3 and b.goods["贝币"]==5.4)
	assert(b.study==0.9 and b.mined==0.6 and b.herd==0.3 and b.materials_made==6)
	var rev = PACK.duplicate(true)
	rev.rows.reverse()
	var other = make(rev,PREFS)
	var d = other.nations.tuomatou
	assert(d.shares.map(func(v):return int(v))==[10,10,20,60])
	assert(other.preview(d,d.shares).products==b.products)
	assert(w.take(c.id))
	assert(not w.hand.act(w,["shares",[10,20,70]]))
	assert(w.hand.act(w,["shares",[50,20,20,10]]))
	var save = Records.store(w)
	var loaded = Records.restore(save)
	assert(loaded and Records.fingerprint(loaded)==Records.fingerprint(w))
	w.hand.finish(w)
	var plan_event = w.journal.pages[1][c.id].filter(func(e):return e.kind=="plan")[0]
	assert("造船" in Journal.describe(plan_event))
	assert(c.balance.study==1.8 and c.goods["船只"]==3)
	var record = w.journal.pages[1][c.id].filter(func(e):return e.kind=="settlement")[0]
	assert(record.evidence.accounts.ore.flows["定额生产"]==0.6)
	assert(record.evidence.accounts["product/船只"].after==3)
	w.step()
	var copy = Records.restore(Records.store(w))
	assert(copy and copy.history==w.history)
	assert(Records.branch(w,1).history.back()==w.history[1])
	var single = make({"rows":[PACK.rows[0]]},PREFS)
	single.step()
	assert(single.nations.tuomatou.shares[0]==100)
	print("WORLD PRODUCTION PASS")
	quit()
