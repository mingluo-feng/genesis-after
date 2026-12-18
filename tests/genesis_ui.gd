extends SceneTree
const Scene = preload("res://world.tscn")
const Works = preload("res://game/world/works.gd")
var failed = false

func _initialize():
	run.call_deferred()

func check(ok,what):
	if not ok:
		failed = true
		push_error(what)

func shot(title):
	for i in 3: await process_frame
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("user://"+title+".png")==OK,title)

func run():
	var scene = Scene.instantiate()
	root.add_child(scene)
	await process_frame
	var menu = scene.menu
	var panel = menu.settings
	menu.open_workshop()
	await shot("libraries")
	for name in Works.CATEGORIES:
		for kind in Works.CATEGORIES[name]:
			var d = JSON.parse_string(JSON.stringify(Works.example(kind,panel)))
			var err = Works.issue(kind,d,panel)
			check(not err,kind+" · "+err)
	menu.tools["通用特性库"].pressed.emit()
	var shelf = menu.shelf
	var label = "试作"+str(Time.get_ticks_usec())
	shelf._example()
	shelf.title.text = label
	shelf.field.text = "水分"
	shelf.base.text = "50"
	shelf.delta.text = "-1"
	shelf._attribute()
	shelf._save()
	check(shelf.works.has(label),shelf.note.text)
	await shot("traits")
	shelf.close()
	menu.tools["创造世界"].pressed.emit()
	await process_frame
	check(not panel.desk.save_copy.disabled and panel.map_pending,"空白世界")
	panel.desk.buttons["从库中导入"].pressed.emit()
	for i in shelf.list.item_count:
		if shelf.list.get_item_text(i)==label: shelf._select(i)
	shelf._apply()
	check(not shelf.visible and panel.genesis_pack.defs.size()==2,shelf.note.text)
	await shot("desk")
	var saved = Works.L.extract("world",panel.frozen_draft(),{})
	check(not Works.L.save("world",label,saved),"保存空白世界")
	var read = Works.L.list_entries("world")[label]
	check(read.map_pending and read.genesis.defs.size()==2 and not panel.presets.world_problem(read),panel.presets.world_problem(read))
	var Package = preload("res://game/world/world_package.gd")
	check(not Package.export_world("user://blank.world",panel),"空白世界包")
	var empty = Package.read("user://blank.world",panel)
	check(empty.has("data") and empty.data.map_pending and empty.data.genesis==read.genesis,"导入空白世界 "+empty.get("error",""))
	panel.desk.buttons["演化规律"].pressed.emit()
	shelf._verify()
	check(shelf.note.text.contains("2 项"),shelf.note.text)
	await shot("kernel")
	shelf._compose()
	var editor = shelf.composer
	editor.name_input.text = "取水"
	editor.attr.select(1)
	editor.op.select(3)
	editor.value.text = "10"
	editor._add()
	editor.rows.select(0)
	editor.transform.select(3)
	editor.parameter.text = "1"
	editor._transform()
	check(editor.pending[0].expr==["*",10.0,1.0],"动作公式")
	await shot("actions")
	check(editor.size.y<root.size.y,"动作编辑窗口高度")
	editor._commit()
	shelf._verify()
	check(shelf.note.text.contains("3 项") and shelf.result_text.contains("39"),shelf.note.text)
	shelf._compose()
	editor._expand()
	editor.scope.select(1)
	editor.query.kind.select(2)
	editor.query.limit.value = 3
	editor.query.check.select(3)
	editor.query.condition.text = "0"
	editor.op.select(5)
	editor._operation(5)
	editor.value.text = "20"
	editor._add()
	await shot("selector")
	editor._commit()
	var custom = shelf._parse()
	var last = custom.rules.values().back()
	check(last.select.kind=="tile" and last.select.where==[">",["fact","people"],0.0] and last.actions[0].port=="yield_percent","筛选地区申请")
	shelf.close()
	var countries = []
	for i in 2:
		var c = JSON.parse_string(JSON.stringify(Works.example("nation",panel)))
		c.name = "试国"+str(i)
		countries.append(c)
	var prior = panel.frozen_draft()
	check(Works.apply(panel,"nation",[countries[0],countries[0]],"world")!="","批量拒绝重复")
	check(panel.frozen_draft()==prior,"导入失败保留草稿")
	var issue = Works.apply(panel,"nation",countries,"world")
	check(not issue and panel.bundled.size()==2,"批量导入 "+issue)
	var host = "country/"+countries[0].id
	var feature = JSON.parse_string(JSON.stringify(Works.example("trait_pack",panel)))
	check(not Works.apply(panel,"trait_pack",[feature],host),"国家装配")
	var pack = Works.K.Pack.extract(panel.genesis_pack,host)
	check(pack.defs.size()==1 and pack.objects.size()==1 and pack.rules.size()==1,"只带该国引用")
	var nation = panel.bundled[countries[0].id].duplicate(true)
	nation.genesis = pack
	panel._fill(panel.presets.world_plan(read.duplicate(true)))
	issue = Works.apply(panel,"nation",[nation],"world")
	check(not issue and panel.genesis_pack.defs.size()==3 and panel.genesis_pack.objects.has(host),"跨世界国家 "+issue)
	var scenario = Works.K.new()
	check(not scenario.start(panel.genesis_pack,"seed") and not scenario.advance(1) and scenario.peek(host,feature.defs.keys()[0])==10,"跨世界演化")
	shelf.open("通用特性库",panel)
	await shot("import")
	shelf.close()
	var people = {"name":"夜语族","description":"","traits":[]}
	check(not Works.apply(panel,"people",[people],"world"),"加入种族")
	var sid = "species/"+Works.L.Species.key(people)
	var accent = Works.example("accent",panel)
	var book = Works.example("trait_pack",panel)
	book.traits.values()[0].style = {"kind":"accent","data":accent}
	issue = Works.apply(panel,"trait_pack",[book],sid)
	check(not issue,"特性引用口吻 "+issue)
	var changed = panel.world_species.values().filter(func(row):return row.profile.name=="夜语族")[0].profile
	check(accent.skill in changed.traits and panel.genesis_pack.objects.has("species/"+Works.L.Species.key(changed)),"种族口吻跟随实际居民")
	var ent = Works.example("entity",panel)
	var before = panel.genesis_pack.objects.size()
	check(not Works.apply(panel,"entity",[ent],host) and panel.genesis_pack.objects.size()==before,"导入定义不自动放置")
	shelf.edit_world(panel)
	for i in shelf.hosts.item_count:
		if shelf.hosts.get_item_metadata(i)==host: shelf.hosts.select(i)
	shelf._manage()
	var mgr = shelf.manager
	mgr._calendar()
	mgr.initial.text = "500"
	mgr._set_value(true)
	mgr._mount(true)
	mgr._mount(false)
	mgr._place()
	mgr.edge.text = "结盟"
	mgr._relation()
	mgr._connect_pair()
	await shot("holders")
	mgr._commit()
	custom = shelf._parse()
	check(custom.units.year==8640 and custom.objects.size()==before+3 and custom.objects[host].initial.values()==[500.0],"时间、国家初值与实体放置")
	check(not scenario.start(custom,"seed") and not scenario.advance(8640),"按年推进")
	shelf._apply()
	check(panel.genesis_pack.units.year==8640 and not shelf.visible,shelf.note.text)
	for category in ["地图库","文风库","种族库","国家库","通用实体库"]:
		shelf.open(category)
		for i in shelf.subtype.item_count:
			shelf.subtype.select(i)
			shelf._kind(i)
			var kind = shelf.kind
			if kind=="entity":
				var blank = shelf._parse()
				check(blank!=null and not blank.defs and blank.templates.size()==1,"空白实体")
				shelf.title.text = "灯塔"
				shelf._save()
				check(shelf.holder(shelf._parse()).name=="灯塔","实体名称")
				continue
			shelf._studio()
			if kind in ["nation","people"]:
				await shot(kind)
				check(menu.editor.visible and not shelf.visible,kind+" 工作区")
				menu.editor.hide()
				menu.finish_edit()
				check(shelf.visible and shelf._parse()!=null,kind+" 返回草稿")
				if kind=="people":
					shelf._design()
					shelf._manage()
					mgr._reference()
					mgr.demand.value = 10
					mgr._needs()
					await shot("needs")
					mgr._commit()
					shelf._apply()
					var imported = shelf._parse()
					check(imported.genesis.rules.size()==2 and imported.genesis.defs.size()==1,"种族需求不复制供给来源")
					var pkt = imported.genesis
					var stock = pkt.defs.keys()[0]
					var who = pkt.objects.keys()[0]
					pkt.objects["tile/x"] = {"kind":"tile"}
					for value in [null,0,30]:
						pkt.defs[stock].base = value
						check(not scenario.start(pkt,"s"),"生存规则")
						scenario.links = {who:{"location":["tile/x"]}}
						check(not scenario.advance(1) and scenario.trace.size()==(0 if value==null else (2 if value==0 else 1)),"无、零与充足供给")
					check(scenario.peek("tile/x",stock)==20,"实扣一次")
			elif kind=="narrative":
				await shot("narrative")
				check(shelf.narrative_form.visible,"叙事包工作区")
				shelf.narrative_form._save()
				check(not shelf.narrative_form.visible and shelf._parse()!=null,"叙事包带回作品")
			elif kind=="voice":
				await shot("voice")
				check(shelf.voice_form.visible,"语言包工作区")
				shelf.voice_form.hide()
			elif kind in ["activity","wonder_def","facility"]:
				await shot(kind)
				shelf.get_child(-1)._apply()
				check(shelf._parse()!=null,"奇观定义")
			else:
				if kind=="partition_plan":
					shelf.options.pad.points = [[0.1,0.4],[0.25,0.2],[0.5,0.3],[0.7,0.1],[0.9,0.8],[0.5,0.6],[0.3,0.9]]
					shelf.options.pad.queue_redraw()
					await shot("outline")
				if kind=="fill":
					shelf.options.inputs.basis.select(1)
					var formula = shelf.options.scoring
					var field = shelf.options.preferences.values()[0][1]
					field.text = "max(A.湿度,10) + A.随机 * 0.5"
					formula.location(field,"位置评分")
					await shot("fill-formula")
					assert(formula.expr[0]=="+" and formula.expr[1][0]=="max")
					formula._accept()
					check(Works.G.code(field.text)==Works.G.code("max(A.湿度,10) + A.随机 * 0.5"),"位置评分回写")
					await shot("fill")
				if kind=="relations":
					shelf.options.inputs.blend.select(2)
				if kind=="view":
					shelf.options._insert()
					assert(shelf.options.data.stack=="MMLM")
					shelf.options._move(-1)
					assert(shelf.options.data.stack=="MMML")
					shelf.options.alpha.value = 36
					await shot("layers")
				shelf.options._accept()
				check(not shelf.options.visible and shelf._parse()!=null,kind+" 表单 "+shelf.options.hint.text)
				if kind=="relations": assert(shelf._parse().blend=="screen")
				shelf.options.hide()
				if kind in ["space","complete","fill"]:
					shelf.title.text = label
					shelf._save()
					check(shelf.works.has(label),kind+" "+shelf.note.text)
					if kind!="fill": check(shelf.works.get(label,{}).has("fixed_map"),"地图锁定")
		shelf.close()
	var sim = Works.S.new(false)
	var map = Works.S.RegionWorld.new()
	map.build("夕照",6,58,80,sim.cfg.world_maps.regional)
	var program = Works.example("trait_pack",panel)
	check(sim.set_world({"regions":map,"genesis":program}) and sim.configure_templates(sim.catalog.initial),"关系面板开局")
	sim.start("夕照")
	var live = preload("res://game/ui/evolution/live_panel.gd").new()
	root.add_child(live)
	var site = sim.nations[sim.order[0]].land[0]
	live.open(sim,-1,site,sim.order[0])
	live.mode.select(live.ACTIONS.size())
	live._form(live.mode.selected)
	var stamp = sim.snapshot()
	live._preview()
	assert(live.inspect.visible and live.inspect.selected>0)
	live._inspect(live.inspect.selected)
	check(stamp==sim.snapshot() and not live.confirm.disabled,"关系预览只读")
	await shot("intervene")
	live._commit()
	check(sim.genesis.objects["tile/"+site].traits==program.traits.keys(),"局内装配")
	sim.step()
	var history_state = sim.snapshot().duplicate(true)
	live.open(sim,1,site,sim.order[0])
	await shot("inspection")
	assert(sim.snapshot()==history_state)
	assert("魔力" in live.network.get_parsed_text())
	check(live.history_mode and "装配特性" in live.audit.get_parsed_text(),"历史装配记录")
	live.queue_free()
	print("GENESIS UI ", "FAIL" if failed else "PASS",OS.get_user_data_dir())
	quit(int(failed))
