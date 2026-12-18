extends Control

signal picked(id)
signal pointed(id)
var species_names = {}
var attribute_names = {}
var attribute_defs = {}
var biome_types = {}
var biome_slots = []
signal magnification(ratio)
const Geo = preload("res://map/geography.gd")
const Ink = preload("res://map/ink.gd")
const Packs = preload("res://simulation/countries/civilizations.gd")
const SPAN = Vector2(Geo.W,Geo.H)
const PEN = Color("24352f")
const PAPER = Color("fff0c9")
var world
var root_map = Node2D.new()
var canvas_clip = Control.new()
var canvas_origin = Node2D.new()
var canvas_choice = OptionButton.new()
var canvas_rect = Rect2(Vector2.ZERO,SPAN)
var canvas_bounds = []
var canvas_members = []
var base = Sprite2D.new()
var strokes = Ink.new()
var materials = preload("material_map.gd").new()
var reality = preload("real_view.gd").new()
var paint = preload("res://map/tile_paint.gd").new()
var ground = preload("res://map/surface_view.gd").new()
var display = preload("res://map/display_layers.gd").new()
var settlements = Node2D.new()
var entity_layer = preload("res://map/entity_layer.gd").new()
var wonder_layer = preload("wonder_layer.gd").new()
var relations = Node2D.new()
var above_names = Node2D.new()
var divisions = Node2D.new()
var label_bg = BackBufferCopy.new()
var label_mix = ShaderMaterial.new()
var subject_layer = preload("entity_focus.gd").new()
var annotation = Node2D.new()
var shader = ShaderMaterial.new()
var countries = []
var dyes = []
var entity_countries = []
var roster_size = 0
var owners = {}
var capital_ids = []
var ruins = []
var flags = []
var show_names = true
var landmarks = preload("res://map/landmarks.gd").new()
var name_recipe = {}
var name_fields = {}
var name_editor
signal naming_changed
var show_landmarks = true:
	set(value):
		show_landmarks = value
		_refresh_marks()
var place_obstacles = []
var label_boxes = []
var focus_id = -1
var live_map = false
var fullscreen_hud = false
var setup_preview = false
# 全屏预览的操作栏覆盖地图，独立图框的操作栏在地图外。
var framed_preview = false
var show_districts = false:
	set(value):
		show_districts = value
		_refresh_marks()
var hovered_district = 0:
	set(value):
		if hovered_district == value: return
		hovered_district = value
		shader.set_shader_parameter("hovered_district",float(value) if value else -1.0)
		_refresh_marks()
var borders = []
var district_ids = PackedByteArray()
var land_regions = 0
var show_nations := false
var selected := 0
var zoom := 1.0
var pan := Vector2.ZERO
var drag := false
var travel := 0.0
var face = SystemFont.new()


func _ready():
	clip_contents = true
	face.font_names = ["STKaiti","KaiTi","SimSun","Noto Serif CJK SC"]
	canvas_clip.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(canvas_clip)
	canvas_clip.add_child(canvas_origin)
	canvas_origin.add_child(root_map)
	add_child(canvas_choice)
	canvas_choice.fit_to_longest_item = false
	canvas_choice.clip_text = true
	canvas_choice.size = Vector2(184,38)
	canvas_choice.add_theme_font_size_override("font_size",17)
	preload("res://game/ui/observer_style.gd").picker(canvas_choice)
	canvas_choice.item_selected.connect(_choose_canvas)
	canvas_choice.hide()
	root_map.add_child(base)
	root_map.add_child(strokes)
	root_map.add_child(entity_layer)
	root_map.add_child(settlements)
	settlements.draw.connect(func():
		if world and root_map.scale.x>0: ground.draw(self,root_map.scale.x))
	root_map.add_child(divisions)
	divisions.draw.connect(_draw_borders)
	root_map.add_child(relations)
	label_mix.shader = preload("relation_mix.gdshader")
	label_bg.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	label_bg.hide()
	root_map.add_child(label_bg)
	root_map.add_child(annotation)
	root_map.add_child(above_names)
	root_map.add_child(wonder_layer)
	root_map.add_child(subject_layer)
	annotation.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	annotation.draw.connect(_marks)
	base.centered = false
	base.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	shader.shader = preload("res://map/paper.gdshader")
	shader.set_shader_parameter("setup_preview",setup_preview)
	base.material = shader
	resized.connect(_position)
	mouse_exited.connect(func(): pointed.emit(0))


func load_demo_countries():
	var catalog = Packs.catalog()
	var originals = {}
	for cid in catalog.templates:
		originals[cid] = Packs.builtin(cid)
	var defaults = Packs.initial_roster(catalog,originals)
	entity_countries = Packs.Behavior.examples()
	for pack in defaults.values():
		countries.append(pack.name)
		dyes.append(Color(pack.color))
	roster_size = countries.size()


func populate(amount: int, progress: float):
	world.settle(amount)
	# 超出内置阵容的席位只是实验场临时样例，不写入国家名单。
	while countries.size() < world.capitals.size():
		var index = countries.size()
		var serial = index-roster_size
		var name = Geo.FIRST[serial % Geo.FIRST.length()] + Geo.LAST[serial / Geo.FIRST.length()] + "国"
		if countries.has(name):
			name += str(index+1)
		countries.append(name)
		dyes.append(Color.from_hsv(fposmod(0.06+serial*0.618034,1.0),0.59,0.9))
	preview(progress)


func edit_names(clock=null):
	if not world: return
	if not name_editor:
		name_editor = preload("res://game/editors/map/landmark_editor.gd").new()
		add_child(name_editor)
	name_editor.open(self,clock)


func rebuild_names():
	if not world: return
	landmarks.build(world,name_recipe,name_fields)
	_refresh_marks()


func install(data,keep_camera=false):
	hovered_district = 0
	var same_pixels = world and world.terrain_image==data.terrain_image
	world = data
	_show_biomes(data.frozen if "frozen" in data else {})
	entity_layer.clear()
	wonder_layer.present(world,{},false)
	ground.last_mode = -1
	ground.places.clear()
	settlements.queue_redraw()
	shader.set_shader_parameter("annual_surface",false)
	shader.set_shader_parameter("show_tiles",false)
	owners.clear()
	capital_ids.clear()
	ruins.clear()
	base.texture = ImageTexture.create_from_image(world.terrain_image)
	district_ids = world.ids
	land_regions = world.regions.size()-1
	if "district_ids" in world and not world.district_ids.is_empty():
		district_ids = world.district_ids
		land_regions = world.frozen.locations.size()
	var image = Image.create_from_data(Geo.W,Geo.H,false,Image.FORMAT_R8,district_ids)
	shader.set_shader_parameter("region_ids",ImageTexture.create_from_image(image))
	_canvases(data.frozen.get("scale_data",{}).get("canvas",{}) if "frozen" in data else {},keep_camera)
	strokes.install(world)
	display.Water.apply(display.water,shader,strokes.rivers.material)
	reality.install(world,shader)
	paint.install(world,district_ids,base.texture,shader)
	materials.install(world,district_ids,shader)
	for key in ["fluid_table","region_ids","basins","has_basins"]:
		strokes.rivers.material.set_shader_parameter(key,shader.get_shader_parameter(key))
	rebuild_names()
	_edges()
	select(0)
	mouse_default_cursor_shape = CURSOR_ARROW
	if not same_pixels and not keep_camera: reset()
	else: _position()


func _canvases(data,keep_camera):
	var previous = canvas_choice.selected
	canvas_choice.clear()
	canvas_bounds.clear()
	canvas_members = []
	canvas_rect = Rect2(Vector2.ZERO,SPAN)
	shader.set_shader_parameter("canvas_gaps",not data.is_empty())
	canvas_choice.visible = data.get("separate",false) and data.zones.size()>1
	canvas_clip.clip_contents = canvas_choice.visible
	if not canvas_choice.visible: return
	canvas_members = data.members
	for z in data.zones:
		canvas_choice.add_item("画布 · "+z[1])
		canvas_bounds.append(Rect2())
	for p in district_ids.size():
		var id = district_ids[p]
		if not id: continue
		var i = int(canvas_members[id-1])
		var pixel = Rect2(Geo.point(p)-Vector2.ONE*0.5,Vector2.ONE)
		canvas_bounds[i] = canvas_bounds[i].merge(pixel) if canvas_bounds[i].has_area() else pixel
	var index = clampi(previous,0,canvas_bounds.size()-1) if keep_camera else 0
	canvas_choice.select(index)
	canvas_rect = canvas_bounds[index]


func _choose_canvas(i):
	canvas_choice.select(i)
	canvas_rect = canvas_bounds[i]
	hovered_district = 0
	pointed.emit(0)
	reset()


func _show_biomes(layout):
	shader.set_shader_parameter("use_biomes",layout.get("generated",false))
	if not layout.get("generated",false): return
	var biomes = layout.get("biomes",{"sites":{},"types":{}})
	if biomes.types!=biome_types:
		biome_types = biomes.types.duplicate()
		biome_slots = biomes.types.keys()
		var atlas = Image.create_empty(512,768,false,Image.FORMAT_RGBA8)
		for i in biome_slots.size():
			var art = Packs.Art.image(world.Types.ground_texture(biome_types[biome_slots[i]].image),"tile")
			if not art: continue
			art.convert(Image.FORMAT_RGBA8)
			art.resize(128,128,Image.INTERPOLATE_LANCZOS)
			atlas.blit_rect(art,Rect2i(0,0,128,128),Vector2i(i%4,i/4)*128)
		shader.set_shader_parameter("biome_atlas",ImageTexture.create_from_image(atlas))
	# 编号只参与查表。林冠与水陆标记用于混合相邻地块的视觉权重。
	var lookup = Image.create_empty(256,1,false,Image.FORMAT_RGBA8)
	for t in world.index:
		var slot = 0
		var forest = world.land[t]=="森林"
		if biomes.sites.has(t):
			slot = 1+biome_slots.find(biomes.sites[t])
			var tile = biomes.types[biomes.sites[t]]
			forest = world.supports(t,"森林") if world.independent() else (tile.foundation.id=="forest" if tile.has("foundation") else tile.get("base",world.land[t])=="森林")
		elif layout.get("paint",true) and world.land[t] in world.Types.TERRAIN_PRESETS:
			slot = 25+world.Types.TERRAIN_PRESETS.find(world.land[t])
		lookup.set_pixel(world.index[t],0,Color(slot/255.0,float(forest),float(world.land[t]=="水域")))
	shader.set_shader_parameter("biome_ids",ImageTexture.create_from_image(lookup))


func reset():
	_trim(relations,0)
	_trim(above_names,0)
	zoom = 1
	pan = Vector2.ZERO
	_position()


func _position():
	var span = canvas_rect.size
	var factor = minf(size.x/span.x,size.y/span.y)*zoom
	if canvas_bounds:
		factor*=0.82
		canvas_choice.position = Vector2(74,92) if setup_preview else Vector2((size.x-canvas_choice.size.x)*0.5,84)
	if fullscreen_hud:
		# 全图为两侧按钮预留海面，超宽窗口也保持相同的地理坐标和纵横比。
		factor *= .925
	if (fullscreen_hud or setup_preview) and factor > 0:
		shader.set_shader_parameter("ocean_margin",(size/(SPAN*factor)-Vector2.ONE).max(Vector2.ZERO)*.5)
	var extent = (span*factor-size).max(Vector2.ZERO)*0.5
	pan = pan.clamp(-extent,extent)
	root_map.scale = Vector2.ONE*factor
	_refresh_settlements()
	for layer in relations.get_children()+above_names.get_children(): layer.queue_redraw()
	wonder_layer.queue_redraw()
	subject_layer.queue_redraw()
	root_map.position = size*0.5-canvas_rect.get_center()*factor+pan
	canvas_clip.position = root_map.position+canvas_rect.position*factor if canvas_bounds else Vector2.ZERO
	canvas_origin.position = -canvas_clip.position
	canvas_clip.size = span*factor if canvas_bounds else size
	_refresh_marks()
	magnification.emit(zoom)


func zoom_at(pos: Vector2,ratio: float):
	var old = zoom
	zoom = clampf(zoom*ratio,1,5)
	pan = (pan+size*0.5-pos)*(zoom/old)+pos-size*0.5
	_position()


func center_region(id):
	if canvas_members and id and canvas_members[id-1]!=canvas_choice.selected:
		canvas_choice.select(int(canvas_members[id-1]))
		canvas_rect = canvas_bounds[canvas_choice.selected]
		_position()
	pan = (canvas_rect.get_center()-world.regions[id].center)*root_map.scale
	_position()


func at(pos: Vector2) -> int:
	if canvas_bounds and not canvas_clip.get_rect().has_point(pos): return 0
	if live_map and not setup_preview and subject_layer.visible:
		var hit = subject_layer.hit(pos)
		if hit and (not canvas_members or canvas_members[hit-1]==canvas_choice.selected): return hit
	var p = (pos-root_map.position)/root_map.scale
	if not world or not Rect2(Vector2.ZERO,SPAN).has_point(p):
		return 0
	return district_ids[int(p.x)+Geo.W*int(p.y)]


func select(id: int):
	selected = id
	shader.set_shader_parameter("selected",float(id) if id else -1.0)
	_refresh_marks()
	picked.emit(id)


func _gui_input(event):
	if not world:
		return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_at(event.position,1.22 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/1.22)
			if setup_preview: pointed.emit(at(event.position))
		elif event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_MIDDLE]:
			drag = event.pressed
			if drag:
				travel = 0.0
			elif travel < 5.0 and event.button_index == MOUSE_BUTTON_LEFT:
				var id = at(event.position)
				if live_map:
					if id:
						picked.emit(id)
				else:
					select(0 if id == selected else id)
	elif event is InputEventMouseMotion:
		if drag:
			travel += event.relative.length()
			pan += event.relative
			_position()
		var id = at(event.position)
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if id else CURSOR_ARROW
		pointed.emit(id)


func set_nations(enabled: bool):
	show_nations = enabled
	display.political = enabled
	shader.set_shader_parameter("show_nations",enabled)
	_refresh_marks()


# 年度着色独立于底图与疆域，切换图层不重建地理或改写年度状态。
func show_tiles(palette: Image):
	shader.set_shader_parameter("show_tiles",palette != null)
	if palette != null:
		shader.set_shader_parameter("tile_colors",ImageTexture.create_from_image(palette))


func preview(percent: float):
	if not world:
		return
	owners.clear()
	capital_ids = world.capitals.duplicate()
	var initial = world.capitals.size()
	var amount = initial+roundi((world.claims.size()-initial)*percent/100)
	for i in amount:
		var claim = world.claims[i]
		owners[claim.x] = claim.y
	_paint()


func _refresh_settlements():
	var alpha = display.alpha("settlements")
	if not display.overrides.has("settlements"):
		alpha *= smoothstep(1.,1.65,zoom)
	settlements.visible = alpha>0
	settlements.self_modulate.a = alpha
	settlements.queue_redraw()


# 对局和预览只读传入的那一帧。不可从实验场演示队列推测领土。
func present(frame,palette,seals,chosen,focus,labels,journal=null):
	display.mode = ground.mode
	display.Water.apply(display.water,shader,strokes.rivers.material)
	strokes.rivers.visible = display.level("rivers")>0
	strokes.rivers.self_modulate.a = display.alpha("rivers")
	shader.set_shader_parameter("texture_opacity",display.alpha("textures"))
	var observing = not display.subject.is_empty()
	shader.set_shader_parameter("entity_focus",observing)
	subject_layer.present(world,frame,wonder_layer.definitions,display.subject,journal)
	wonder_layer.present(world,frame,display.entities and not observing,display.level("other_wonders")>0)
	wonder_layer.self_modulate.a = .65 if ground.mode>=2 else .9
	# 国家借用地表存量时，默认只开对应纹样，不另画一层遗留物。
	display.linked_features = {}
	for row in frame.get("entity_countries",[]):
		if row.get("surface") is String: display.linked_features[row.surface] = true
	ground.present(self,frame)
	paint.present(self,frame)
	reality.present(self,frame)
	var cfg = reality.plan
	shader.set_shader_parameter("lighting",cfg.get("lighting",true))
	materials.follow(shader,reality.field,cfg.get("main","")!="" or not cfg.get("enabled",true))
	_project_relations(frame,display.relations)
	var activity_rows = frame.get("entity_countries",[]).filter(func(r): return not r.get("surface",false))
	if not observing and display.level("activity")>0 and activity_rows:
		entity_layer.material.set_shader_parameter("activity_opacity",display.alpha("activity"))
		entity_layer.shared(world,activity_rows)
	else:
		entity_layer.hide()
	owners.clear()
	countries.clear()
	dyes.clear()
	capital_ids.clear()
	ruins.clear()
	flags.clear()
	show_names = labels
	var order = []
	for cid in frame.nations:
		var c = frame.nations[cid]
		if c.has("awaiting"): continue
		if c.has("fell"): ruins.append(world.index[c.former_capital])
		else: order.append(cid)
	focus_id = order.find(focus)
	for cid in order:
		var nation = frame.nations[cid]
		countries.append(nation.name)
		dyes.append(palette[cid])
		flags.append(seals[cid])
		capital_ids.append(world.index[nation.land[0]])
	for region in frame.owners:
		owners[world.index[region]] = order.find(frame.owners[region])
	selected = world.index.get(chosen,0)
	_refresh_settlements()
	shader.set_shader_parameter("selected",float(selected) if selected else -1.0)
	_paint()


func _paint():
	var palette = Image.create(256,1,false,Image.FORMAT_RGBA8)
	palette.fill(Color.TRANSPARENT)
	for id in owners:
		palette.set_pixel(id,0,dyes[owners[id]])
	shader.set_shader_parameter("colors",ImageTexture.create_from_image(palette))
	_refresh_marks()


func _edges():
	# 一段边界由左右两区共用，国界跟随归属变化，不另存一套多边形。
	var pairs = {}
	borders.clear()
	for p in range(Geo.SIZE-Geo.W):
		for d in [1,Geo.W]:
			if d==1 and p%Geo.W==Geo.W-1: continue
			var a = district_ids[p]
			var b = district_ids[p+d]
			if a == b or ((not a or not b) and (world.ids[p] or world.ids[p+d])):
				continue
			var pair = Vector2i(mini(a,b),maxi(a,b))
			if not pairs.has(pair):
				pairs[pair] = {}
			var graph = pairs[pair]
			var x = Vector2i(p%Geo.W,p/Geo.W)+Vector2i.ONE
			var y = x-(Vector2i.DOWN if d == 1 else Vector2i.RIGHT)
			if not graph.has(x):
				graph[x] = []
			if not graph.has(y):
				graph[y] = []
			graph[x].append(y)
			graph[y].append(x)
	for pair in pairs:
		var graph = pairs[pair]
		var ends = graph.keys().filter(func(p): return graph[p].size() != 2)
		for p in ends + graph.keys():
			while not graph[p].is_empty():
				var path = PackedVector2Array([p])
				var u = p
				while not graph[u].is_empty():
					var v = graph[u].pop_back()
					graph[v].erase(u)
					path.append(v)
					u = v
				borders.append([pair,Ink.soften(Ink.relax(path,4))])


func _project_relations(frame,rows):
	var groups = {}
	for line in preload("relation_lines.gd").project(world,frame,rows):
		groups.get_or_add(line[3],[]).append(line)
	var items = ground.rows()
	var order = display.stack
	if not preload("view_settings.gd").matches(order,items.size(),rows.size(),reality.overlays.size()):
		order = "D".repeat(reality.overlays.size())+"M".repeat(items.size())+"R".repeat(rows.size())+"L"
	# 开头的连续数据层由地表统一着色。穿插在关系或标注之后的图层逐层绘制。
	var d = order.length()-order.lstrip("D").length()
	var limit = 5
	for i in range(d,reality.slots.size()):
		if reality.slots[i]>=0:
			limit = reality.slots[i]
			break
	shader.set_shader_parameter("real_limit",limit)
	order = order.lstrip("D")
	var tail = order.lstrip("M")
	var m = order.length()-tail.length()
	var r = 0
	var container = relations
	var used = 0
	for code in tail:
		if code=="L":
			_trim(container,used)
			container = above_names
			used = 0
		elif code=="D":
			if d<reality.slots.size() and reality.slots[d]>=0:
				_overlay(container,used).field(shader,reality.slots[d])
				used += 1
			d += 1
		elif code=="R":
			if groups.has(r):
				_overlay(container,used).present(world,groups[r],rows[r].get("blend","normal"))
				used += 1
			r += 1
		else:
			var item = items[m]
			m += 1
			if not ground.columns.has(item.source): continue
			var dye = ground.Metrics.palette(world,ground.columns,[item])
			if dye:
				_overlay(container,used).tint(shader.get_shader_parameter("region_ids"),dye,item.get("blend","normal"))
				used += 1
	_trim(container,used)
	var ink = display.lettering
	annotation.self_modulate.a = ink.get("opacity",100)*.01 if ink.get("enabled",true) else 0.
	label_bg.visible = annotation.self_modulate.a>0 and ink.get("blend","normal")!="normal"
	annotation.material = label_mix if label_bg.visible else null
	if label_bg.visible: label_mix.set_shader_parameter("multiply",ink.blend=="multiply")


func _overlay(container,index):
	if index==container.get_child_count(): container.add_child(preload("relation_overlay.gd").new())
	return container.get_child(index)


func _trim(container,count):
	while container.get_child_count()>count:
		var unused = container.get_child(-1)
		container.remove_child(unused)
		unused.queue_free()


func _refresh_marks():
	divisions.queue_redraw()
	annotation.queue_redraw()


func _draw_borders():
	if not world or root_map.scale.x<=0: return
	var k = root_map.scale.x
	var border_alpha = display.alpha("borders")
	for edge in borders:
		var pair = edge[0]
		var line = edge[1]
		var active = not display.subject and selected > 0 and (selected == pair.x or selected == pair.y)
		var foreign = owners.get(pair.x,-1) != owners.get(pair.y,-1)
		var blocked = false
		if "routes" in world and world.routes and pair.x and pair.y:
			var a = world.regions[pair.x].name
			blocked = world.regions[pair.y].name not in world.routes[a]
		var hovered = hovered_district > 0 and (hovered_district == pair.x or hovered_district == pair.y)
		if hovered and not active:
			divisions.draw_polyline(line,Color("08202e"),4.0/k,true)
			divisions.draw_polyline(line,Color("76ffe0"),2.1/k,true)
		elif blocked:
			divisions.draw_polyline(line,Color("d96338"),2.3/k,true)
		elif active:
			divisions.draw_polyline(line,PEN,3.5/k,true)
			divisions.draw_polyline(line,Color("ffcb52"),1.7/k,true)
		elif border_alpha>0 and foreign:
			divisions.draw_polyline(line,Color(PAPER,.76*border_alpha),3.0/k,true)
			divisions.draw_polyline(line,Color(Color("563931"),border_alpha),1.52/k,true)
		elif show_districts:
			divisions.draw_polyline(line,Color("09212f",.58),2.0/k,true)
			divisions.draw_polyline(line,Color("ccf6eb",.57),.9/k,true)
		elif border_alpha>0 and (world.land[world.regions[pair.y].name]=="水域" if "land" in world else pair.y>land_regions) and not owners.has(pair.y):
			divisions.draw_polyline(line,Color("90daec",.33*border_alpha),1.0/k,true)


func _marks():
	label_boxes.clear()
	landmarks.visible_names.clear()
	if not world or root_map.scale.x <= 0 or annotation.self_modulate.a<=0:
		return
	var k = root_map.scale.x
	annotation.draw_set_transform(Vector2.ZERO,0,Vector2.ONE/k)
	var icons = display.level("capitals")>0
	var names = show_names and (live_map or show_nations)
	if setup_preview:
		if icons or names:
			_draw_sites(k,icons,names)
		_geographic_names(k)
		annotation.draw_set_transform(Vector2.ZERO)
		return
	if icons or names:
		var dots = []
		var labels = []
		for id in ruins:
			if not icons: break
			var center = world.regions[id].center*k
			dots.append(Rect2(center-Vector2.ONE*12,Vector2.ONE*24))
			_ruin(center)
		var compact = capital_ids.size() > 12 and zoom < 2
		var marker = 20 if fullscreen_hud and not compact else 9
		if not icons: marker = 0
		for id in capital_ids:
			if not icons: break
			var center = world.regions[id].center*k
			dots.append(Rect2(center-Vector2.ONE*marker,Vector2.ONE*marker*2))
		for c in capital_ids.size():
			var pt = world.regions[capital_ids[c]].center*k
			var base_size = 30 if fullscreen_hud else (19 if live_map else 23)
			var font_size = roundi(clampf(base_size*pow(zoom,0.27),18,36)) if not compact else 17
			var title = countries[c]
			var width = face.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
			var start = pt + Vector2(-width/2,-marker-9-font_size*.27)
			start.x = clampf(start.x,12,SPAN.x*k-width-12)
			if start.y < font_size:
				start.y = pt.y+font_size+marker+9
			var label = Rect2(start-Vector2(5,font_size*0.86),Vector2(width+10,font_size*1.13))
			var space = label.grow(6)
			var clear = not (labels.any(func(r): return r.intersects(space)) or dots.any(func(r): return r.intersects(space)))
			if names and clear and (not compact or capital_ids.size() <= 20):
				labels.append(space)
				var outline = Color("12202a")
				var lettering = Color("fff8e8")
				annotation.draw_string_outline(face,start,title,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,4,outline)
				annotation.draw_string_outline(face,start,title,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,1,lettering)
				annotation.draw_string(face,start,title,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,lettering)
			if not icons: continue
			if compact:
				annotation.draw_circle(pt,5,PAPER,true,-1,true)
				annotation.draw_circle(pt,4,PEN,true,-1,true)
				annotation.draw_circle(pt,3,dyes[c],true,-1,true)
				continue
			if live_map and flags[c]:
				var radius = 14 if c == focus_id else 11
				if fullscreen_hud:
					radius = 20 if c == focus_id else 17
				annotation.draw_circle(pt,radius+2,PEN,true,-1,true)
				if fullscreen_hud:
					var disc = PackedVector2Array()
					var uv = PackedVector2Array()
					for i in 40:
						var direction = Vector2.from_angle(TAU*i/40.0)
						disc.append(pt+direction*radius)
						uv.append(Vector2.ONE*.5+direction*.5)
					annotation.draw_colored_polygon(disc,Color.WHITE,uv,flags[c])
				else:
					annotation.draw_texture_rect(flags[c],Rect2(pt-Vector2.ONE*radius,Vector2.ONE*radius*2),false)
				annotation.draw_circle(pt,radius+1,dyes[c],false,2,true)
				continue
			annotation.draw_circle(pt,10,PEN,true,-1,true)
			annotation.draw_circle(pt,8,PAPER,true,-1,true)
			annotation.draw_circle(pt,6,dyes[c],true,-1,true)
			var star = PackedVector2Array()
			for n in 10:
				star.append(pt+Vector2.UP.rotated(n*PI/5)*(5 if n%2 == 0 else 2.4))
			annotation.draw_colored_polygon(star,PEN)
		label_boxes.append_array(dots)
		label_boxes.append_array(labels)
	_geographic_names(k)
	annotation.draw_set_transform(Vector2.ZERO)


func _geographic_names(k):
	for control in place_obstacles:
		if control.is_visible_in_tree():
			var rect = control.get_global_rect()
			rect.position -= root_map.global_position
			label_boxes.append(rect.grow(4))
	if not show_landmarks: return
	var view = Rect2(-root_map.position,size).grow(-6)
	if setup_preview:
		view = view.grow_individual(-40,-45,-30,-16 if framed_preview else -103)
	elif not live_map:
		# 实验场左上方的罗盘和右下方落款。
		label_boxes.append(Rect2(view.position,Vector2(108,122)))
		label_boxes.append(Rect2(view.end-Vector2(124,42),Vector2(124,42)))
	if not view.has_area(): return
	if selected:
		label_boxes.append(Rect2(world.regions[selected].center*k,Vector2.ZERO).grow(12))
	landmarks.draw(self,label_boxes,view)


# 故都仅作地标，不参与国界或归属计算。残墙标记随视图缩放保持可读。
func _ruin(center):
	annotation.draw_circle(center,11,Color("302b26dc"),true,-1,true)
	annotation.draw_arc(center,11,0,TAU,32,Color("e5d9b8"),1.2,true)
	var wall = PackedVector2Array([Vector2(-6,5),Vector2(-6,-5),Vector2(-3,-5),Vector2(-3,-2),
		Vector2(0,-2),Vector2(0,1),Vector2(3,1),Vector2(3,-3),Vector2(6,-3),Vector2(6,5)])
	for i in wall.size(): wall[i] += center
	annotation.draw_colored_polygon(wall,PAPER)
	annotation.draw_rect(Rect2(center+Vector2(-3,2),Vector2(3,4)),PEN)


# 建国预览只标注本轮选址。优先向外排字，密集时保留圆点和悬停查询。
func _draw_sites(k,icons,names):
	var view = Rect2(-root_map.position,size)
	var area = view.grow_individual(-40,-16,-30,-16 if framed_preview else -103)
	var occupied = label_boxes
	var points = []
	for id in capital_ids:
		var point = world.regions[id].center*k
		points.append(point)
		if icons: occupied.append(Rect2(point-Vector2(10,10),Vector2(20,20)))
	var px = 23
	var dark = Color("07181ce0")
	var light = Color("f4f4ea")
	for i in points.size():
		var pt = points[i]
		if not view.has_point(pt):
			continue
		var right = 1 if pt.x > area.get_center().x else -1
		var title = countries[i]
		var width = face.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
		for dir in [Vector2(right,-1),Vector2(-right,-1),Vector2(right,1),Vector2(-right,1)]:
			if not names: break
			var end = pt+dir*(43 if icons else 6)
			var rect = Rect2(end+Vector2(-width if dir.x < 0 else 0,-14),Vector2(width,28))
			var bounds = rect.grow(8)
			if not area.encloses(bounds) or occupied.any(func(r): return r.intersects(bounds)):
				continue
			occupied.append(bounds)
			if icons:
				annotation.draw_line(pt,end-dir*5,dark,3,true)
				annotation.draw_line(pt,end-dir*5,light,1.35,true)
			var baseline = rect.position+Vector2(0,21)
			annotation.draw_string_outline(face,baseline,title,HORIZONTAL_ALIGNMENT_LEFT,-1,px,5,dark)
			annotation.draw_string_outline(face,baseline,title,HORIZONTAL_ALIGNMENT_LEFT,-1,px,1,light)
			annotation.draw_string(face,baseline,title,HORIZONTAL_ALIGNMENT_LEFT,-1,px,light)
			break
		if not icons: continue
		if i == focus_id:
			annotation.draw_circle(pt,19,Color("072532ce"),true,-1,true)
			annotation.draw_arc(pt,16,0,TAU,48,Color("56f6d2"),2.5,true)
		annotation.draw_circle(pt,7,dark,true,-1,true)
		annotation.draw_circle(pt,6,light,true,-1,true)
		annotation.draw_circle(pt,4.5,dyes[i],true,-1,true)
