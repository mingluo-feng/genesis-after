extends SceneTree
const Scene = preload("res://world.tscn")
const Transfer = preload("res://game/ui/work_transfer.gd")
const L = Transfer.Library

func _initialize():
	if DirAccess.dir_exists_absolute(L.ROOT):
		push_error("请使用空白隔离目录")
		quit(1)
		return
	var t = Transfer.new()
	root.add_child(t)
	t.build(null)
	t.finished.connect(func(msg,_label):print(msg))
	var a = {"name":"甲族","description":"","traits":[]}
	var b = a.merged({"name":"乙族"},true)
	assert(not L.save("people","甲",a))
	assert(not L.save("people","乙",b))
	var idx = {}
	var rows = L.list_entries("people",null,idx)
	var raw = Transfer.encode("people",rows,idx)
	assert(not L.manage("people",rows,idx))
	t.read_pack("people",raw)
	var check = {}
	assert(L.list_entries("people",null,check)==rows)
	assert(check["甲"].id==idx["甲"].id)
	assert(not L.manage("people",{"甲":a},check,"新标题"))
	assert(L.list_entries("people",null,check)["新标题"]==a)
	assert(check["新标题"].id==idx["甲"].id)
	assert(not L.update_work("people","乙",b,a))
	assert(L.manage("people",{"新标题":a,"乙":b},check))
	assert(L.list_entries("people").has("新标题"))
	assert(t.inspect("people","{"))
	var malformed = JSON.parse_string(raw)
	malformed.works["乙"] = {"name":"损坏"}
	assert(t.inspect("people",JSON.stringify(malformed)))
	var earlier = L.list_entries("people")
	t._confirm()
	assert(L.list_entries("people")==earlier)
	var blocked = L.ROOT+"people/"+"受阻".sha256_text()+".json"
	assert(DirAccess.make_dir_recursive_absolute(blocked)==OK)
	assert(not t.inspect("people",Transfer.encode("people",{"先写":a,"受阻":b})))
	t._confirm()
	assert(L.list_entries("people")==earlier and not FileAccess.file_exists(L.ROOT+"people/"+"先写".sha256_text()+".json"))
	assert(DirAccess.remove_absolute(blocked)==OK)
	assert(not t.inspect("people",Transfer.encode("people",{"新甲":a,"新乙":b})))
	assert(not L.save("people","外部新增",b))
	t._confirm()
	assert(L.list_entries("people")==earlier.merged({"外部新增":b}))
	var pack = Transfer.Works.K.Pack.blank()
	var attr = Transfer.Works.K.A.define(pack.defs,{"name":"魔力","type":"int","base":null})
	var bundle = JSON.parse_string(Transfer.encode("trait_pack",{"法则甲":pack,"法则乙":pack}))
	assert(bundle.pool.size()==1)
	bundle.pool.values()[0].base = 0
	assert(t.inspect("trait_pack",JSON.stringify(bundle)))
	var changed = pack.duplicate(true)
	changed.defs[attr].base = 100
	assert(t.inspect("trait_pack",Transfer.encode("trait_pack",{"法则甲":pack,"法则乙":changed})))
	assert(not L.list_entries("trait_pack"))
	var bad = a.duplicate(true)
	bad.genesis = pack
	pack.objects["species/other"] = {"kind":"species"}
	assert(t.inspect("people",Transfer.encode("people",{"错配":bad})))
	print("WORK CATALOG PASS")
	quit()
