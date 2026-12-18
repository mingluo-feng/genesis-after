extends SceneTree
const Editor = preload("res://game/editors/tiles/laws/editor.gd")
const PACK = "res://labs/civilization/tiles/laws/三棵树.json"


func _initialize():
	call_deferred("_run")


func _run():
	var host = Control.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var font = SystemFont.new()
	font.font_names = ["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","SimHei"]
	host.theme = Theme.new()
	host.theme.default_font = font
	var editor = Editor.new()
	host.add_child(editor)
	editor.open_for({})
	if not _verify(editor):
		quit(1)
		return
	if DisplayServer.get_name()!="headless":
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://.tmp/laws")
		if root.get_texture().get_image().save_png("res://.tmp/laws/three_trees.png")!=OK:
			quit(1)
			return
	print("THREE TREES PASS")
	quit()


func _verify(editor):
	editor._path(PACK)
	assert(editor.pack.name=="三棵树" and editor._check())
	var pack = editor.pack.duplicate(true)
	editor.advance(1)
	var first = editor.frame.duplicate(true)
	for name in ["对照树","旱地树","护林树"]:
		var tree = first.state[name]
		assert(tree["木材"]==12 and tree["年龄"]==1)
		print(name," · 第一年生命 ",tree["生命"])
	assert(first.state["对照树"]["生命"]==100)
	assert(first.state["旱地树"]["生命"]==90)
	assert(first.state["护林树"]["生命"]==96)
	for name in ["甲国","旱地"]:
		assert(first.state[name]==editor.history[0].state[name])
	editor.advance(9)
	var ten = editor.frame.duplicate(true)
	assert(ten.state["护林树"]["生命"]==60 and ten.state["旱地树"]["生命"]==0)
	assert(ten.state["旱地树"]["年龄"]==9 and ten.state["对照树"]["年龄"]==10)
	var frames = editor.history + [editor.frame]
	var before = frames.duplicate(true)
	assert(Editor.Views.project(pack,pack.views[0],frames).lines.size()==3)
	assert(Editor.Views.project(pack,pack.views[1],frames).arrows.size()==3)
	assert(frames==before)
	editor._previous()
	editor.advance(1)
	assert(editor.frame==ten)

	var trial = pack.duplicate(true)
	trial.rules.reverse()
	editor._load(trial)
	editor.advance(10)
	assert(editor.frame==ten)
	for group in ["国家护林","地块缺水"]:
		trial = pack.duplicate(true)
		for item in trial.groups:
			if item.name==group: item.enabled=false
		editor._load(trial)
		editor.advance(1)
		var expected = 90 if group=="国家护林" else 100
		assert(editor.frame.state["旱地树"]["生命"]==expected)
		assert(editor.frame.state["护林树"]["生命"]==expected)
	# 只复制树和生长规律，不保留任何地块、国家、外部读数或关系。
	var single = Editor.P.empty()
	single.fields = pack.fields.slice(0,3)
	single.objects = [pack.objects[0]]
	single.groups = [pack.groups[0]]
	single.rules = [pack.rules[0]]
	editor._load(single)
	editor.advance(1)
	assert(editor.frame.state=={"对照树":first.state["对照树"]})
	editor._path(PACK)
	editor.advance(10)
	assert(editor.frame==ten)
	editor._select("rules",1)
	return true
