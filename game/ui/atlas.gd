extends Control

signal picked(region)
signal inspected(region)
signal magnification(value)

var sim
var observed
var frame: Dictionary
var palette := {}
var seals := {}
var selected := ""
var focus := ""
var political := true
var labels := true
var show_places := false
const Chart = preload("res://map/chart.gd")
var chart = Chart.new()
var strength = 55.0


func _ready():
	chart.live_map = true
	add_child(chart)
	chart.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	chart.magnification.connect(magnification.emit)
	chart.annotation.draw.connect(_draw_places)
	chart.picked.connect(func(id):
		if id:
			picked.emit(chart.world.regions[id].name))
	chart.pointed.connect(func(id): inspected.emit(chart.world.regions[id].name if id else ""))


func setup(w,real_view={}):
	var names = chart.name_recipe
	if not chart.setup_preview:
		var data = w.creation.get("data",{})
		if data is Dictionary and data.get("view_layers",{}) is Dictionary:
			chart.reality.set_layers(data.get("view_layers",{}).get("draws",[]))
		else: chart.reality.set_layers([])
		real_view = data.get("real_view",{}) if data is Dictionary else {}
		names = data.get("naming",{}) if data is Dictionary else {}
		if not names is Dictionary or (names and preload("res://map/landmark_rules.gd").validate(names)): names = {}
	var fields = {}
	for obj in w.world_setup.get("tile_laws",{}).get("objects",[]):
		if obj.kind not in ["地块","水域"] or not obj.get("scope","").begins_with("@") or not obj.get("start",true): continue
		for key in obj.values:
			if key.begins_with("图_"): fields.get_or_add(key.substr(2),{})[obj.scope.substr(1)] = obj.values[key]
	var changed = chart.name_recipe!=names or chart.name_fields!=fields
	chart.name_recipe = names.duplicate(true)
	chart.name_fields = fields
	selected = ""
	sim = w
	chart.attribute_names.clear()
	var defs = w.world_setup.get("genesis",{}).get("defs",{})
	chart.attribute_defs = defs.duplicate(true)
	for id in defs:
		if defs[id].type in ["int","real"]: chart.attribute_names["attr/"+id] = defs[id].name+" · "+id.left(6)
	chart.species_names.clear()
	if w.local_state:
		for id in w.local_state.species:
			chart.species_names[id] = w.local_state.species[id].name
	chart.wonder_layer.definitions = w.world_setup.get("wonders",{}).get("definitions",{})
	observed = w.geography
	palette.clear()
	seals.clear()
	for cid in w.order:
		palette[cid] = Color(w.cfg.colors[w.order.find(cid)])
		seals[cid] = preload("res://simulation/countries/civilizations.gd").pack_crest(w.races[cid])
	if chart.world != w.geography:
		chart.install(w.geography)
	elif changed: chart.rebuild_names()
	chart.reality.bind(real_view,w.world_setup.get("genesis",{}))
	chart.paint.bind(w.world_setup.get("tile_laws",{}))


func refresh_view():
	if sim and frame.has("terrain"):
		observed = sim.geography_at(frame,observed)
		var data = sim.terrain_cycle.base if chart.ground.mode==1 else observed
		if chart.world!=data:
			chart.install(data,true)
			chart.paint.bind(sim.world_setup.tile_laws)
	chart.shader.set_shader_parameter("tint_strength",strength/100.0)
	chart.set_nations(political)
	var journal = sim.journal if sim and chart.display.subject and not chart.setup_preview else null
	chart.present(frame,palette,seals,selected,focus,labels,journal)


func reset():
	chart.reset()


func center(region):
	chart.center_region(chart.world.index[region])


func zoom_at(pos,ratio):
	chart.zoom_at(pos,ratio)


func region_at(pos):
	var id = chart.at(pos)
	return chart.world.regions[id].name if id else ""


# 在对局地图原有标记之后排地名，沿用同一变换和裁剪，不拦截点选。
func _draw_places():
	if not chart.world: return
	if selected:
		var layers = chart.ground.rows()
		for i in range(layers.size()-1,-1,-1):
			var layer = layers[i]
			if layer.opacity>0 and layer.source.begins_with("species/"):
				_draw_migration(layer.source.get_slice("/",1))
				break
	if not show_places: return
	var k = chart.root_map.scale.x
	if k <= 0: return
	var ink = chart.annotation
	var view = Rect2(-chart.root_map.position,chart.size)
	var font = get_theme_default_font()
	var px = roundi(clampf(16 + (chart.zoom-1)*2,16,22))
	var outline = Color("0c212bee")
	var color = Color("fff8e8")
	var occupied = chart.label_boxes
	var markers = {}
	if chart.display.level("capitals")>0:
		for id in chart.ruins: markers[id] = 13
		var compact = chart.capital_ids.size() > 12 and chart.zoom < 2
		for id in chart.capital_ids: markers[id] = 7 if compact else 22
	ink.draw_set_transform(Vector2.ZERO,0,Vector2.ONE/k)
	var order = markers.keys()
	for id in range(1,chart.world.regions.size()):
		if not markers.has(id): order.append(id)
	for id in order:
		var region = chart.world.regions[id]
		var pt = region.center*k
		if not view.has_point(pt): continue
		var label = chart.world.place_name(region.name)
		var extent = font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,px)
		var offset = markers.get(id,0)+extent.y/2+5
		var shifts = [offset,-offset] if markers.has(id) else [0,-px,px]
		for dy in shifts:
			var center = pt+Vector2(0,dy)
			var box = Rect2(center-extent/2,extent).grow(3)
			if not view.encloses(box) or occupied.any(func(r): return r.intersects(box)): continue
			if dy and not markers.has(id) and chart.at(center+chart.root_map.position) != id: continue
			occupied.append(box)
			var start = (box.position+Vector2(3,3+font.get_ascent(px))).round()
			ink.draw_string_outline(font,start,label,HORIZONTAL_ALIGNMENT_LEFT,-1,px,4,outline)
			ink.draw_string(font,start,label,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)
			break
	ink.draw_set_transform(Vector2.ZERO)


# 只画已封存、与选区相连的迁移。两端用地区稳定编号定位。
func _draw_migration(sid):
	var ink = chart.annotation
	var k = chart.root_map.scale.x
	if k<=0: return
	for e in frame.get("annual",{}).get("transfers",[]):
		if e.kind!="migration" or e.species!=sid or selected not in [e.from,e.to]: continue
		if not chart.world.index.has_all([e.from,e.to]): continue
		var a = chart.world.regions[chart.world.index[e.from]].center
		var b = chart.world.regions[chart.world.index[e.to]].center
		if a.distance_to(b)*k<20: continue
		var axis = a.direction_to(b)/k
		var end = b-axis*9
		var tint = Color("8affce") if e.to==selected else Color("ffc175")
		ink.draw_line(a,end,Color("102432"),4/k,true)
		ink.draw_line(a,end,tint,2/k,true)
		ink.draw_colored_polygon(PackedVector2Array([end,end-axis*9+axis.orthogonal()*4,end-axis*9-axis.orthogonal()*4]),tint)
