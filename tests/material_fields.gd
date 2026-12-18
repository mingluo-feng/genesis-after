extends SceneTree
const MapPaint = preload("res://map/material_map.gd")
const V = preload("res://map/visual_material.gd")
const Plans = preload("res://game/world/opening_plans.gd")
const F = preload("res://map/potential.gd")

func _initialize():
	var v = V.create(V.PRESETS["森林"])
	var water = V.create(V.PRESETS["近海"])
	assert(V.valid(v) and V.valid(water))
	assert(not V.valid(v.merged({"permeability":-1},true)))
	assert(not V.valid(water.merged({"noise":["格纹",2,0]},true)))
	var types = {"a":{"drawing":{"visual":v}},"b":{"drawing":{"visual":water}}}
	var m = {"W":40,"H":20,"key":"绘制验证","index":{"a":1,"b":2},
		"frozen":{"biomes":{"types":types,"sites":{"a":"a","b":"b"}}}}
	var ids = PackedByteArray()
	ids.resize(m.W*m.H)
	for p in ids.size(): ids[p] = 1 if p%m.W<20 else 2
	var spec = ["种子",0,0,2,{},{"types":types}]
	var old = Plans.map_id(spec)
	var painter = MapPaint.new()
	var shader = ShaderMaterial.new()
	shader.shader = preload("res://map/paper.gdshader")
	painter.install(m,ids,shader)
	var before = painter.base.get_data()
	v.material.colors[0] = "111122"
	painter.install(m,ids,shader)
	assert(painter.builds==1 and painter.base.get_data()==before and old==Plans.map_id(spec))
	assert(MapPaint.Cover.thickness(10,null)==null)
	for pair in [[12,0],[10,0],[7,3],[0,10]]:
		assert(MapPaint.Cover.thickness(10,pair[0])==pair[1])
	water.field = ["主势能",10,-50]
	painter.install(m,ids,shader)
	var f = F.new()
	f.domains.resize(ids.size())
	f.surface.resize(ids.size())
	f.surface.fill(90)
	for i in ids.size():
		if i>=m.W: f.domains[i] = 1
		if ids[i]==2: f.surface[i] = 0.
	painter.follow(shader,f,true)
	var cover = shader.get_shader_parameter("cover_field").get_image()
	var ground = shader.get_shader_parameter("land_field").get_image()
	assert(cover.get_pixel(30,0).a==0 and cover.get_pixel(30,1).r==10)
	assert(is_equal_approx(ground.get_pixel(10,0).r,128./255.))
	assert(ground.get_pixel(10,1).r>.8)
	assert(painter.base.get_data()==before)
	var texture = shader.get_shader_parameter("land_field")
	painter.follow(shader,f,true)
	assert(shader.get_shader_parameter("land_field")==texture)
	painter.install({"frozen":{}},ids,shader)
	assert(not painter.recipes and not painter.base and not painter.coating)
	assert(not shader.get_shader_parameter("has_materials"))
	var land = MapPaint.Land.new()
	land.width = 5
	land.count = 5
	land.land = PackedByteArray([1,1,2,3,3])
	land.zones = {1:1,2:1,3:1}
	land.mask = PackedFloat32Array([1,1,0,1,1])
	var seed = PackedFloat32Array([1,0,0,0,0])
	var layer = land.soften(seed,4)
	assert(layer[1]>0 and layer[2]==0 and layer[3]==0)
	land.mask[2] = 1
	land.zones[3] = 2
	layer = land.soften(seed,4)
	assert(layer[2]>0 and layer[3]==0)
	print("MATERIAL FIELDS PASS")
	quit()
