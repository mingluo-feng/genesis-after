extends RefCounted
## 借用世界设置的地形预览。仅将用户确认的分组和种子带回制作草稿。
const Source = preload("group_from_map.gd")
var editor
var panel
var context = {}
var added = {}
var confirm = ConfirmationDialog.new()


func setup(owner):
	editor = owner
	panel = owner.panel
	panel.add_child(confirm)
	editor.UI.dialog(confirm,20)
	confirm.title = "按底图重新分组"
	confirm.dialog_text = "将替换当前分组、空间和分布规律。重新生成后，原地图的局部修改会清除。\n已有的基础地块定义会保留。"
	confirm.ok_button_text = "替换分组"
	confirm.confirmed.connect(_adopt)


func open():
	if context or not editor.visible or editor.stage!=0: return
	context = {"plan":panel.frozen_draft(),"view":panel.layers.snapshot(),
		"entry":panel.entry,"section":panel.section,"undo":panel.before_regeneration,
		"tooltip":panel.back_button.tooltip_text}
	editor.hide()
	var land = panel.defaults.duplicate(true)
	land.bundled = {}
	land.key = editor.seed_text
	for field in ["sea","hills"]:
		land[field] = context.plan[field]
	panel.entry = "base"
	panel._fill(land)
	panel._tab(3)
	panel.pages[3].scroll_vertical = 0


func ask():
	if not panel.map_ready or panel.generating.is_started(): return
	if editor.draft.rows or context.plan.has("generator"):
		confirm.popup_centered()
	else:
		_adopt()


func _adopt():
	if not context or not panel.map_ready or panel.generating.is_started(): return
	var result = Source.from_map(panel.sample)
	if result.has("error"):
		panel.hint.text = result.error
		return
	var recipe = result.recipe
	var tiles = context.plan.get_or_add("world_tiles",{})
	for id in recipe.types:
		if not tiles.has(id): continue
		var existing = editor.Types.independent(tiles[id])
		var source = editor.Types.independent(recipe.types[id])
		if (existing.params.surface=="水域")!=(source.params.surface=="水域"):
			panel.hint.text = "「%s」与底图的水陆类型不同，请先检查本世界地块。" % existing.name
			return
		recipe.types[id] = tiles[id]
	var issue = editor.Gen.problem(recipe)
	if issue:
		panel.hint.text = issue
		return
	if not editor.original:
		editor.original = context.plan.duplicate(true)
		editor.original_view = context.view
	for id in recipe.types:
		if not tiles.has(id):
			added[id] = recipe.types[id].duplicate(true)
			tiles[id] = recipe.types[id]
	editor.draft = recipe.groups
	editor.seed_text = panel.current_spec()[0]
	editor.selected = editor.draft.rows.front()
	editor.collapsed.clear()
	editor.icons.clear()
	editor.search = ""
	leave()


func leave():
	var previous = context
	context = {}
	panel.entry = previous.entry
	panel._fill(previous.plan)
	panel._tab(previous.section)
	panel.before_regeneration = previous.undo
	panel.undo_map.visible = not previous.undo.is_empty()
	panel.back_button.tooltip_text = previous.tooltip
	panel.layers.apply_view(previous.view)
	editor.move_to_front()
	editor.show()
	editor._page(0)


func rollback(tiles,collection):
	# 取消地图时仍保留用户单独保存的分组方案及其引用的地块。
	for saved in collection.get("groups",{}).values():
		for group in saved.plan.rows: added.erase(group.tile)
	for id in added:
		if tiles.get(id)==added[id]: tiles.erase(id)
