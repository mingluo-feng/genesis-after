extends SceneTree
const R = preload("res://map/real_view.gd")
const F = R.F

func _initialize():
	var a = F.A.uuid()
	var b = F.A.uuid()
	var defs = {a:{"name":"高","base":0,"type":"real"},b:{"name":"强","base":null,"type":"int"}}
	var cfg = F.recipe(a,b)
	cfg.defs = defs
	assert(not F.problem(cfg))
	for change in [{"main":b},{"defs":{}},{"output":"missing"},{"steps":[]},{"steps":[F.step("base","scale",["base"])]}]:
		assert(F.problem(cfg.merged(change,true)))
	var rows = {}
	for i in 6:
		rows[i+1] = {"zone":1 if i<3 else 2,"group":"end" if i==0 else "area","values":{a:[true,[-1,-1,2,7,7,7][i]],b:[false,null]}}
	var f = F.new()
	cfg.steps[1].enabled = false
	f.build(3,[1,2,3,4,5,6],rows,cfg,"x")
	assert(Array(f.surface)==[-1.,-1.,2.,7.,7.,7.])
	var p = R.Paths.new()
	for mode in ["down","up","target","off"]:
		cfg.line.mode = mode
		cfg.line.group = "end"
		cfg.line.count = 1
		p.build(f,rows,cfg.line)
		if mode=="target":
			assert(p.visits[0]==3 and p.visits[4]==0 and p.next[4]==-1)
		elif mode=="down":
			assert(p.next[2]==1 and p.next[1]==-1)
		elif mode=="up":
			assert(p.next[1]==2 and p.next[2]==-1)
		for i in [3,4,5]: assert(p.ink[i]==0)
	var band = R.BAND.merged({"source":a,"defs":{a:defs[a]}},true)
	var tile = {"drawing":{"band":band}}
	var map = {"frozen":{"biomes":{"sites":{"t":"one"},"types":{"one":tile}}},"index":{"t":1},"cells":{}}
	var renderer = R.new()
	renderer.tiles = {"t":band}
	var state = {"genesis":{"objects":{"tile/t":{"values":{a:80,b:85}}}}}
	var snapshot = state.duplicate(true)
	assert(renderer._rows(map,state,cfg)[1].mix==0)
	cfg.main = b
	assert(renderer._rows(map,state,cfg)[1].mix==R.weight(band,80))
	assert(renderer._rows(map,state,F.DEFAULT)[1].mix==R.weight(band,80))
	assert(state==snapshot)
	print("POTENTIAL EDGES PASS")
	quit()
