extends SceneTree
const F = preload("res://map/potential.gd")
const A = F.A
func _initialize():
	var defs = {}
	var keys = []
	for label in ["高度","崎岖","崎岖","高度"]:
		keys.append(A.define(defs,{"name":label,"type":"real","base":0}))
	var a = keys[0]
	var b = keys[1]
	var c = keys[2]
	var d = keys[3]
	var program = {"objects":{"tile/t":{"initial":{a:0}}},"tile_types":{"one":{"initial":{a:80,b:90}}}}
	var before = program.duplicate(true)
	var h = F.holder(program,{},"t","one")
	assert(F.sample(defs,h,a)==[true,0] and F.sample(defs,h,b)==[true,90])
	var frame = {"genesis":{"objects":{"tile/t":{"removed":{a:true}}}}}
	assert(F.sample(defs,F.holder(program,frame,"t","one"),a)==[false,null])
	assert(F.sample(defs,F.holder(program,{"genesis":{}},"t","one"),a)==[false,0])
	assert(F.sample(defs,{"values":{a:null}},a)==[false,null])
	assert(F.sample(defs,F.holder(program,{"round":0},"t","one"),b)==[false,0])
	assert(program==before)
	var rows = {}
	for v in [{a:80,b:0},{a:80,b:90},{a:80,c:90},{d:80,c:90},{d:80,b:90},{a:0,b:90},{a:-15,b:0},{a:null,b:90}]:
		var row = {"values":{},"zone":1}
		for id in keys: row.values[id] = F.sample(defs,{"values":v},id)
		rows[rows.size()+1] = row
	assert(rows[5].values[b]==[true,90] and rows[5].values[a]==[false,0])
	assert(F.ratio(0,100,rows[5].values[b][1])>.95)
	defs[a].base = 12
	assert(F.sample(defs,{},a)==[false,12])
	rows[9] = {"zone":1,"values":{a:F.sample(defs,{},a),b:[true,90]}}
	defs[a].base = null
	assert(F.sample(defs,{},a)==[false,null])
	print("READ PASS")
	var cfg = F.recipe(a,b)
	cfg.defs = {a:defs[a],b:defs[b]}
	assert(not F.problem(cfg))
	var f = F.new()
	var ids = PackedInt32Array()
	for p in 144000: ids.append(1+(p%480)/48)
	rows[6].zone = 2
	rows[7].zone = 3
	var start = Time.get_ticks_msec()
	f.build(480,ids,rows,cfg,"trial","ridge")
	print("field ms ",Time.get_ticks_msec()-start)
	var original = f.surface.duplicate()
	var ridges = f.inspect.duplicate()
	var peaks = [0,0]
	for p in ids.size():
		var v = original[p]
		match ids[p]:
			1,3: assert(v==80)
			2: peaks[0]+=int(v>120)
			4,5: assert(v==0)
			6: peaks[1]+=int(v>40)
			7: assert(v==-15)
			8,10: assert(is_nan(v))
			9: assert(v==12)
	assert(peaks.min()>0)
	cfg.enabled = false
	f.build(480,ids,rows,cfg,"trial")
	assert(is_nan(f.surface[0]))
	cfg.enabled = true
	cfg.steps.insert(2,cfg.steps.pop_at(3))
	f.build(480,ids,rows,JSON.parse_string(JSON.stringify(cfg)),"trial")
	assert(f.surface.to_byte_array()==original.to_byte_array())
	rows[1] = rows[2].duplicate(true)
	f.build(480,ids,rows,cfg,"trial","ridge")
	assert(f.inspect==ridges)
	ids.fill(2)
	var full = f.surface.duplicate()
	f.build(480,ids,rows,cfg,"trial")
	for p in ids.size():
		if p%480<96: assert(f.surface[p]==full[p])
	ids.fill(8)
	f.build(480,ids,rows,cfg,"trial")
	assert(is_nan(f.surface[0]) and f.domains.count(0)==ids.size())
	print("FIELD PASS ",peaks)
	quit()
