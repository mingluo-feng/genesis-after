extends "res://tests/workshop.gd"
const Works = preload("res://game/world/works.gd")
const K = Works.K
var shelf
var editor
var f

func focus_node(indices):
	var item = f.tree.get_root()
	for i in indices: item = item.get_child(i-1)
	item.select(0)
	f._picked()
	assert(f.path==indices)

func op(key):
	for i in f.operator.item_count:
		if f.operator.get_item_metadata(i)==key:
			f.operator.select(i)
			f._wrap()
			return
	assert(false,key)

func leaf(index,v):
	f.source.select(index)
	f._source(index)
	if f.choice.visible: f.choice.select(v)
	else: f.literal.text = str(v)
	f._leaf()

func capture(label):
	for i in 3: await process_frame
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png("user://"+label+".png")==OK)

func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	menu = screen.menu
	panel = menu.settings
	shelf = menu.shelf
	menu.open_workshop()
	menu.tools["通用特性库"].pressed.emit()
	shelf.title.text = "气候"
	for item in [["魔力","无"],["灵气","无"],["温度","20"],["水分","50"],["产量","0"]]:
		shelf.field.text = item[0]
		shelf.base.text = item[1]
		shelf._attribute()
	shelf._manage()
	var manager = shelf.manager
	manager._policy()
	manager.policy.fields.ore_target.value = 47
	await capture("policy")
	manager.policy._apply()
	manager._commit()
	shelf._compose()
	editor = shelf.composer
	f = editor.formula
	editor.name_input.text = "复合生长"
	editor.attr.select(4)
	editor.op.select(1)
	editor._action_formula()
	await process_frame
	leaf(5,2)
	op("+")
	focus_node([2])
	leaf(5,0)
	focus_node([])
	op("*")
	focus_node([2])
	leaf(5,3)
	f._accept()
	assert(not f.visible and editor.pending.size()==1)
	editor._action_formula(true)
	leaf(0,10)
	op("avg")
	focus_node([2])
	leaf(5,0)
	focus_node([])
	f._append_arg()
	focus_node([3])
	leaf(0,20)
	assert("15" in f.hint.text,f.hint.text)
	f._accept()
	assert(editor.pending.size()==2 and editor.pending[1].expr[0]=="avg")
	editor._erase()
	assert(editor.pending.size()==1 and editor.pending[0].expr[0]=="*")
	editor._test_formula("when")
	leaf(5,0)
	op(">")
	focus_node([2])
	leaf(0,10)
	focus_node([])
	op("or")
	focus_node([2])
	leaf(5,1)
	op(">")
	focus_node([2,2])
	leaf(0,10)
	focus_node([])
	op("and")
	focus_node([2])
	leaf(5,3)
	op(">")
	focus_node([2,2])
	leaf(0,30)
	await capture("formula")
	assert("真" in f.hint.text,f.hint.text)
	f._accept()
	editor._test_formula("where")
	leaf(5,3)
	op(">")
	f._accept()
	editor.branch.select(1)
	editor._show_rows(1)
	editor.value.text = "-7"
	editor._add()
	editor._expand()
	editor._expand()
	editor._commit()
	assert(not editor.visible,editor.hint.text)
	shelf._save()
	assert(shelf.works.has("气候"),shelf.note.text)
	shelf._new()
	for i in shelf.list.item_count:
		if shelf.list.get_item_text(i)=="气候": shelf._select(i)
	var p = shelf._parse()
	var rid = p.rules.keys()[0]
	var first = p.rules[rid]
	shelf._compose()
	editor._load_rule()
	assert(editor.query.tests.when==first.when and editor.query.tests.where==first.select.where)
	editor._action_formula()
	focus_node([1])
	op("avg")
	f._append_arg()
	f._undo()
	f._undo()
	assert(f.expr==first.actions[0].expr)
	f._accept()
	await capture("formula-rule")
	editor._commit()
	var after = shelf._parse()
	assert(after.rules.size()==1 and after.rules[rid]==first)
	shelf._verify()
	assert("1000" in shelf.result_text,shelf.note.text)
	shelf.close()
	assert(shelf.unsaved.visible)
	shelf.unsaved.custom_action.emit("discard")
	menu.tools["世界模板"].pressed.emit()
	menu.worlds.starts["月影之森"].pressed.emit()
	assert(await _ready_map())
	assert(not Works.apply(panel,"trait_pack",[after],"world"))
	assert(await _ready_map())
	panel.checks.values()[0].button_pressed = true
	var snapshot = panel.frozen_draft().duplicate(true)
	shelf.edit_world(panel)
	shelf._verify()
	assert(shelf.result_text.contains("正式地图") and shelf.result_text.contains("1000") and panel.frozen_draft()==snapshot,shelf.note.text)
	shelf.close()
	var w = panel.prepare_world(panel.frozen_draft())
	assert(w and w.Automatic.active(w).ore_target==47)
	w.step()
	var output = after.defs.keys()[4]
	assert(w.genesis.peek("world",output)==1000)
	var restored = Records.restore(Records.store(w))
	assert(restored and Records.fingerprint(w)==Records.fingerprint(restored))
	w.step()
	var fork = Records.branch(w,1)
	assert(fork)
	fork.step()
	assert(fork.history.back().genesis==w.history.back().genesis)
	print("GENESIS FORMULA PASS ",OS.get_user_data_dir())
	quit()
