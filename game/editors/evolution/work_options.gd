extends ConfirmationDialog
## 只编辑当前作品的副本。地图空间与填充权重分别编制。
const W = preload("res://game/world/works.gd")
const UI = preload("res://game/ui/observer_style.gd")
var shelf
var form
var hint
var data
var inputs = {}
var tiles = {}
var weights = {}
var scoring = preload("genesis_formula.gd").new()
var packages = {}
var preferences = {}
var pad
func build(source):
	shelf = source
	add_child(scoring)
	scoring.build(shelf.menu)
	UI.dialog(self,18)
	var body = VBoxContainer.new()
	add_child(body)
	var scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(665,453)
	body.add_child(scroll)
	form = shelf.menu.host._box(scroll,true,true,12)
	hint = shelf.menu._text(body,"",16,shelf.menu.PAPER)
	hint.clip_text = true
	ok_button_text = "应用到作品"
	cancel_button_text = "取消"
	dialog_hide_on_ok = false
	confirmed.connect(_accept)

func _row(label):
	var row = shelf.menu.host._box(form,false,false,18)
	shelf.menu._text(row,label,18,shelf.menu.WHITE).custom_minimum_size.x = 186
	return row

func _control(key,label,choices={}):
	var v = data[key]
	var node
	if choices:
		node = OptionButton.new()
		node.fit_to_longest_item = false
		for k in choices:
			node.add_item(str(choices[k]))
			node.set_item_metadata(node.item_count-1,k)
			if k==v: node.select(node.item_count-1)
	elif v is bool:
		node = CheckBox.new()
		node.button_pressed = v
		node.text = "启用"
	elif key in ["color","high","low"]:
		node = ColorPickerButton.new()
		node.edit_alpha = false
		node.color = Color(v)
	else:
		node = LineEdit.new()
		node.text = str(v)
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row(label).add_child(node)
	inputs[key] = node

func _fill():
	_control("basis","按比例分配",{"count":"地区数量","area":"地区面积"})
	_control("seed","分布种子")
	tiles = data.types.duplicate(true)
	for tile in W.L.list_entries("tile").values()+W.G.Types.natural():
		if W.issue("tile",tile,shelf.menu.settings) or tiles.has(tile.id): continue
		var entry = tile.duplicate(true)
		if entry.has("genesis"):
			packages[entry.id] = entry.genesis
			entry.erase("genesis")
		tiles[entry.id] = entry
	for id in tiles:
		var n = SpinBox.new()
		n.max_value = 999
		n.value = data.choices.get(id,{}).get("weight",0)
		n.custom_minimum_size.x = 94
		var row = _row(tiles[id].name)
		row.add_child(n)
		weights[id] = n
		var preference = data.choices.get(id,W.G.defaults(tiles[id]))
		var group = SpinBox.new()
		group.max_value = 100
		group.value = preference.cluster
		group.prefix = "聚集"
		row.add_child(group)
		var formula = LineEdit.new()
		formula.text = preference.formula
		formula.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		formula.tooltip_text = "位置评分，例如 A.湿度 + A.随机"
		row.add_child(formula)
		shelf.menu.plain_button(row,"公式",scoring.location.bind(formula,tiles[id].name+" · 位置评分"),16,shelf.menu.MINT)
		preferences[id] = [group,formula]
	hint.text = "权重为 0 的地块不参与分配。填充保留母图边界。"

func open(d):
	data = d
	pad = null
	inputs.clear()
	weights.clear()
	packages.clear()
	preferences.clear()
	for child in form.get_children():
		form.remove_child(child)
		child.queue_free()
	hint.text = "应用后可继续校验、保存或加入世界。"
	title = shelf.subtype.get_item_text(shelf.subtype.selected)
	match shelf.kind:
		"space","partition_plan","complete":
			_control("key","地图种子")
			_control("sea","海面变化")
			_control("hills","山地阈值")
			var counts = {}
			for n in shelf.menu.settings.maps.regional.counts: counts[n] = str(n)
			counts[data.regions] = str(int(data.regions))
			_control("regions","地区数",counts)
			if shelf.kind!="complete" and not d.has("fixed_map"):
				pad = preload("res://game/editors/map/outline_pad.gd").new()
				pad.points = d.get("outline",[]).duplicate(true)
				pad.custom_minimum_size = Vector2(400,200)
				form.add_child(pad)
				hint.text = "左键绘制外轮廓，右键撤回。留空使用自然地形参数。"
			if data.has("fixed_map"):
				for item in inputs.values():
					if item is LineEdit: item.editable = false
					else: item.disabled = true
				hint.text = "定稿空间已锁定。可另存副本或在世界中更换填充。"
		"fill": _fill()
		"accent": _control("skill","居民口吻",W.accents())
		"pen": _control("skill","国家译笔",W.S.Packs.pen_skills())
	popup_centered(Vector2i(710,590))

func _accept():
	var d = data.duplicate(true)
	for key in inputs:
		var node = inputs[key]
		if node is OptionButton: d[key] = node.get_selected_metadata()
		elif node is CheckBox: d[key] = node.button_pressed
		elif node is ColorPickerButton: d[key] = node.color.to_html(false)
		elif d[key] is String: d[key] = node.text
		else:
			if not node.text.is_valid_float():
				hint.text = "请检查数值。"
				return
			d[key] = node.text.to_float()
	if pad:
		d.erase("outline")
		if pad.points: d.outline = pad.points.duplicate(true)
	if weights:
		d.types = {}
		d.choices = {}
		for id in weights:
			if weights[id].value<=0: continue
			d.types[id] = tiles[id]
			d.choices[id] = {"weight":int(weights[id].value),"cluster":int(preferences[id][0].value),"formula":preferences[id][1].text}
		var selected = {}
		for id in d.types: selected[id] = id
		var attached = W.K.Pack.extract_map(data.get("genesis",{}),selected,false)
		for id in d.types:
			if not packages.has(id): continue
			var result = W.K.Pack.merge_pack(attached,packages[id])
			if result.error:
				hint.text = result.error
				return
			attached = result.pack
		d.erase("genesis")
		if attached.get("tile_types",{}): d.genesis = attached
	var issue = W.issue(shelf.kind,d,shelf.menu.settings)
	if issue:
		hint.text = issue
		return
	shelf._present(shelf.title.text,d)
	shelf.note.text = "已应用到作品草稿。"
	hide()
