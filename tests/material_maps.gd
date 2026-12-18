extends SceneTree
const Map = preload("res://map/region_world.gd")
const Chart = preload("res://map/chart.gd")
var folder=ProjectSettings.globalize_path("res://").get_base_dir().get_base_dir()
var m=Map.new()
var chart
func _initialize(): start.call_deferred()

func save(k,x):
	assert(x.save_png(folder.path_join(k+".png"))==OK)
	print(k," ",x.get_size())
func capture(k):
	for n in 3: await process_frame
	await RenderingServer.frame_post_draw
	var shot=root.get_texture().get_image()
	save(k,shot)
	return shot
func start():
	var args=OS.get_cmdline_user_args()
	folder=args[args.find("--capture")+1] if "--capture" in args else "user://"
	print(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for title in ["无名之地","熔火原野","月影之森","云海洞天","铜海机境"]:
		if "--only" in args and args[args.find("--only")+1]!=title: continue
		await render_map(title)
		chart.queue_free()
		await process_frame
	print("MATERIAL MAPS PASS")
	quit()
func render_map(title):
	m=Map.new()
	var path="res://data/worlds/"+title+".json"
	var args=OS.get_cmdline_user_args()
	if "--staged" in args: path=folder.path_join(title+".json")
	var d=JSON.parse_string(FileAccess.get_file_as_string(path)).data
	for tile in d.generator.types.values():
		var issue=preload("res://simulation/tiles/tile_types.gd").problem(tile)
		assert(not issue,str(issue))
	Map.PartitionMap.prepare(m,d.key,int(d.regions),d.relief.partition,d.generator)
	if m.shape_error:
		print(m.shape_error)
		quit(1)
		return
	var count={}
	for tid in m.index:
		var k=m.frozen.biomes.sites[tid]
		count[k]=count.get(k,0)+1
	print("WORLD ",m.key," ",m.index.size()," ",count," ",m.land_count)
	assert(m.index.size()==(211 if title=="无名之地" else 120))
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	chart=Chart.new()
	root.add_child(chart)
	chart.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var start_ms=Time.get_ticks_msec()
	var before=m.terrain_image.get_data()
	var ids=m.district_ids.duplicate()
	chart.install(m)
	chart.show_landmarks=false
	chart.show_districts=false
	chart.set_nations(false)
	chart.present({"nations":{},"owners":{}},{},{},"","",false)
	chart.reset()
	print("VIEW ",chart.root_map.scale," ",chart.root_map.position," ",m.frozen.get("scale_data",{}).get("canvas",{}).keys())
	print("BAKE ",title," ms ",Time.get_ticks_msec()-start_ms)
	assert(chart.materials.builds==1)
	var cfg=chart.reality.F.recipe()
	if DisplayServer.get_name()!="headless":
		await capture(title)
		if "--detail" in args:
			chart.zoom_at(chart.size*.5,2.7)
			await capture(title+"·局部")
			chart.reset()
	cfg.lighting=false
	chart.reality.bind(cfg,{})
	chart.present({"nations":{},"owners":{}},{},{},"","",false)
	assert(not chart.shader.get_shader_parameter("lighting"))
	assert(chart.materials.builds==1)
	if DisplayServer.get_name()!="headless": await capture(title+"·底图")
	assert(before==m.terrain_image.get_data() and ids==m.district_ids)
