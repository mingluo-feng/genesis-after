extends SceneTree
## 用三地初值检查交互与非法输入，不加载地图渲染器。
const PanelUI = preload("res://game/ui/evolution/live_panel.gd")
const Changes = PanelUI.Changes
const Live = PanelUI.Live
const OUT = "res://.tmp/evolution-live/"
var turn = 1
var evolution_state = {}
var evolution_plan = {}
var world_setup = {}
var nations = {}
var surface_cycle
var geography = {"land":{"a":"平原","b":"平原","c":"平原"}}
var owners = {"a":"tuomatou"}
var local_state = JSON.parse_string(FileAccess.get_file_as_string("res://labs/civilization/case.json"))
var races = local_state.countries
var history = [{"round":0}]


func preview_evolution(orders):
	return Changes.preview(self,orders)


func apply_evolution(orders):
	return Changes.commit(self,orders)


func _initialize():
	DirAccess.make_dir_recursive_absolute(OUT)
	call_deferred("_run")


func _select(picker,key):
	for i in picker.item_count:
		if picker.get_item_metadata(i)==key:
			picker.select(i)
			picker.item_selected.emit(i)
			return
	assert(false,str(key))


func _run():
	var hosts = Live.registry(geography,races)
	world_setup.evolution_traits = Live.preset(hosts)
	evolution_plan = Live.compile_for(hosts,world_setup.evolution_traits)
	var ui = PanelUI.new()
	root.add_child(ui)
	ui.open(self,-1,"a","tuomatou")
	_select(ui.mode,"产生")
	ui._preview()
	assert(ui.confirm.disabled)
	for name_text in ["河谷农会","山间站"]:
		ui.input.text = name_text
		ui._preview()
		assert(not ui.confirm.disabled)
		ui._commit()
	_select(ui.mode,"建立")
	_select(ui.definition,null)
	ui.input.text = "联络"
	ui._preview()
	ui._commit()
	assert(evolution_state.graph.links.size()==1)
	_select(ui.mode,"断开")
	ui._preview()
	ui._commit()
	assert(not evolution_state.graph.links)
	assert(ui.ACTIONS.keys()==["产生","消亡","建立","断开","法则"])
	_select(ui.mode,"建立")
	_select(ui.definition,"粮田扩容")
	ui._preview()
	assert(not ui.confirm.disabled)
	await process_frame
	await process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(OUT+"preview.png")==OK)
	ui._commit()
	assert(evolution_state.graph.links.size()==1)
	assert(evolution_state.pack.groups["耕作"])
	_select(ui.mode,"消亡")
	ui._preview()
	assert("连带断开" in ui.result.get_parsed_text())
	ui._commit()
	assert(evolution_state.graph.objects.size()==1 and not evolution_state.graph.links)
	ui.hide()
	print("EVOLUTION PANEL PASS")
	quit()
