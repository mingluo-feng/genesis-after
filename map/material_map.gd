extends RefCounted
## 每张地图的静态材质仅烘焙一次。主势能使用真实视图已求出的值与有效域。
const Land = preload("material_field.gd")
const Ink = preload("visual_material.gd")
const Cover = preload("cover_field.gd")
var shape_keys = {}
var recipes = {}
var base
var coating
var sample
var initialized = false
var bound = false
var builds = 0
var ids
var cached_key = ""
var cached_zones = {}
var table
var linked_cover = false

static func _palette(row,id,v,tones):
	var m = v.material
	if m.pattern=="覆盖":
		var coat = Ink.COVER_INK.merged(m,true)
		row.set_pixel(id,6,Color(Color(coat.glint),coat.waves))
		row.set_pixel(id,7,Color(Color(coat.foam),coat.froth))
		row.set_pixel(id,8,Color(coat.line_depth,0,0))
		row.set_pixel(id,0,Color(2,0,0,0))
		for i in 4: row.set_pixel(id,i+1,Color(m.colors[i]))
		row.set_pixel(id,5,Color(m.ramp[0],m.ramp[1],m.ramp[2],m.opaque))
		return
	var grid = Ink.GRID_INK.merged(m,true)
	row.set_pixel(id,12,Color(grid.pin))
	row.set_pixel(id,13,Color(grid.seam))
	var inks = tones.duplicate()
	inks[m.pattern] = m.colors
	var grass = inks.get("草甸",["d09951","a0ad40"])
	var pairs = [inks.get("林冠",["536d1b","07351e"]),grass,inks.get("浅滩",grass),inks.get("岩纹",["474531","5b5957"])]
	row.set_pixel(id,0,Color(1,float(v.noise[0]=="格纹"),float(inks.has("林冠")),float(m.profile=="起伏")))
	for i in 4:
		for j in 2: row.set_pixel(id,1+i*2+j,Color(pairs[i][j]))
	row.set_pixel(id,11,Color(float(v.permeability==0),float(v.field[0]=="无" or v.field[1]==0),float(v.noise[0]=="关闭" or v.noise[1]==0),0))
	row.set_pixel(id,9,Color(Color(m.edge),m.frost))
	row.set_pixel(id,10,Color(Color(m.snow),m.imprint))

func install(m,regions,shader):
	var tiles = {}
	var shapes = {}
	var surfaces = {}
	var covers = {}
	var tones = {}
	var zones = {}
	var biomes = m.frozen.get("biomes",{}) if "frozen" in m else {}
	var canvas = m.frozen.get("scale_data",{}).get("canvas",{}) if "frozen" in m else {}
	linked_cover = false
	for t in biomes.get("sites",{}):
		if not m.index.has(t): continue
		var k = biomes.sites[t]
		var tile = biomes.types[k]
		if not tile.has("drawing"): continue
		var v = tile.drawing.visual
		if not v: continue
		var id = m.index[t]
		tiles[id] = [k,v]
		shapes[k] = [v.material.pattern,v.material.get("profile"),v.noise,v.diffusion,v.permeability,v.field]
		zones[id] = int(canvas.members[id-1])+1 if canvas else 1
		if v.material.pattern=="覆盖":
			covers[k] = v
			linked_cover = linked_cover or v.field[0]=="主势能"
		else:
			surfaces[k] = v
			tones[v.material.pattern] = v.material.colors
	if not tiles:
		recipes = {}
		shape_keys = {}
		base = null
		coating = null
		table = null
		ids = null
		sample = null
		for key in ["material_rows","land_field","cover_field"]: shader.set_shader_parameter(key,null)
		shader.set_shader_parameter("has_materials",false)
		return
	var redraw = cached_key!=m.key or regions!=ids or zones!=cached_zones or shapes!=shape_keys
	if not redraw:
		for id in tiles:
			if not recipes.has(id) or recipes[id][0]!=tiles[id][0]:
				redraw = true
				break
	if tiles!=recipes or redraw:
		recipes = tiles.duplicate(true)
		cached_key = m.key
		cached_zones = zones
		ids = regions.duplicate()
		table = Image.create_empty(256,14,false,Image.FORMAT_RGBAF)
		for id in tiles:
			var v = tiles[id][1]
			_palette(table,id,v,tones)
			if v.material.pattern=="覆盖": _palette(table,0,v,tones)
	if redraw:
		builds+=1
		shape_keys = shapes.duplicate(true)
		base = Land.new().build(m,surfaces,ids,zones) if surfaces else null
		coating = Cover.new().build(m,covers,ids,zones) if covers else null
	sample = null
	initialized = false
	bound = false
	shader.set_shader_parameter("has_materials",true)
	shader.set_shader_parameter("material_rows",ImageTexture.create_from_image(table))
	shader.set_shader_parameter("land_field",ImageTexture.create_from_image(base) if base else null)
	shader.set_shader_parameter("cover_field",ImageTexture.create_from_image(coating) if coating else null)
	shader.set_shader_parameter("has_cover",coating!=null)
	shader.set_shader_parameter("bound_height",false)

func follow(shader,field,selected):
	if not selected: field = null
	if not recipes or (selected==bound and field==sample and (not linked_cover or initialized)): return
	initialized = true
	sample = field
	bound = selected
	shader.set_shader_parameter("bound_height",bound)
	var land = base.duplicate() if base and bound else base
	var coat = coating.duplicate() if coating and linked_cover else coating
	if bound or linked_cover:
		var w = base.get_width() if base else coating.get_width()
		for i in ids.size():
			if not recipes.has(ids[i]): continue
			var v = recipes[ids[i]][1]
			var x = i%w
			var y = i/w
			var valid = bound and field and field.domains[i]
			if v.material.pattern=="覆盖":
				if v.field[0]!="主势能": continue
				var pixel = coat.get_pixel(x,y)
				pixel.r = Cover.thickness(v.field[1],field.surface[i]) if valid else 0.
				pixel.a = float(valid and pixel.r>0.)
				coat.set_pixel(x,y,pixel)
			elif bound:
				var pixel = land.get_pixel(x,y)
				var h = clampf(field.surface[i]*.01*v.field[1],0,1) if valid and v.field[0]=="主势能" else 0.
				pixel.r = (128.+126.*h)/255.
				land.set_pixel(x,y,pixel)
	if land: shader.set_shader_parameter("land_field",ImageTexture.create_from_image(land))
	if coat: shader.set_shader_parameter("cover_field",ImageTexture.create_from_image(coat))
