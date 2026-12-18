extends VBoxContainer
## 所有参数直接属于当前作品。换页和切换样地不重建草稿。
const Profile = preload("res://simulation/tiles/tile_profiles.gd")
const UI = preload("res://game/ui/observer_style.gd")
var studio
var rows = {}
var tags = {}
var limits = {}
var surface = OptionButton.new()
var priority
var tabs = {}
var panels = {}
var suffix = LineEdit.new()
var note
const NOTES = {
	"生产与自然":"水量按每格毫米填写。开局植被为初值加当地森林占比乘以系数。水压超过 45 后，每点减容同时扣减产粮上限和居住容量。",
	"开垦与道路":"开垦或道路上限设为 0 可关闭对应工程。寿命决定多少年后需要维护。",
	"工程成本":"各项工程独立计费。用工至少 1 人，材料可以为 0。",
	"产业与适应":"多种产业可以共存。采矿容量限制采矿人数。探索收益取粮、矿和驼兽数值。勾选适应标签可触发对应的种族特性。",
	"分布条件":"按环境匹配时，先筛选水陆和各项范围，再取最高优先级。并列时按地图设置的权重抽取。"
}


func build(editor):
	studio = editor
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",15)
	var bar = studio.host._box(self,false,false,10)
	for key in NOTES:
		tabs[key] = UI.action(bar,key,_select.bind(key),0,18)
		var pane = studio.host._box(self,true,true,14)
		panels[key] = pane
		if key=="分布条件":
			_distribution(pane)
			continue
		var grid = _grid(pane)
		for field in Profile.FIELDS[key]:
			var spec = Profile.FIELDS[key][field]
			var row = studio.host._box(grid,false,true,10)
			studio.menu._text(row,spec[0],18,UI.TEXT).size_flags_horizontal = SIZE_EXPAND_FILL
			rows[field] = _spin(row,spec[1],spec[2],spec[3])
		if key=="产业与适应":
			var line = studio.host._box(pane,false,false,12)
			studio.menu._text(line,"适应标签",17,UI.DIM)
			for tag in Profile.SKILLS:
				var check = CheckBox.new()
				check.text = Profile.SKILLS[tag]
				UI.check(check)
				line.add_child(check)
				check.toggled.connect(studio._changed)
				tags[tag] = check
		if key=="生产与自然":
			var line = studio.host._box(pane,false,false,12)
			studio.menu._text(line,"地名后缀",18,UI.TEXT)
			line.add_child(suffix)
			suffix.custom_minimum_size = Vector2(280,40)
			suffix.max_length = 32
			suffix.text_changed.connect(studio._changed)
			studio.menu._text(line,"在「命名」中选择作品词库后生效",16,UI.DIM)
	note = studio.menu._text(self,"",16,UI.DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_select("生产与自然")


func _select(key):
	for name in tabs:
		studio._highlight(tabs[name],key==name)
		panels[name].visible = key==name
	note.text = NOTES[key]


func _grid(parent):
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",38)
	grid.add_theme_constant_override("v_separation",13)
	parent.add_child(grid)
	return grid


func _spin(row,value,low,high):
	var spin = studio._number(row,value,low,high)
	spin.custom_minimum_size = Vector2(116,40)
	return spin


func _distribution(parent):
	var bar = studio.host._box(parent,false,false,14)
	studio.menu._text(bar,"分布范围",18,UI.TEXT)
	studio._picker(bar,surface,155)
	for option in Profile.SURFACES: surface.add_item(option)
	surface.item_selected.connect(studio._changed)
	studio.menu._text(bar,"优先级",18,UI.TEXT)
	priority = _spin(bar,0,0,100)
	var grid = _grid(parent)
	for field in Profile.P.ENVIRONMENT:
		var row = studio.host._box(grid,false,true,10)
		studio.menu._text(row,field,18,UI.TEXT).size_flags_horizontal = SIZE_EXPAND_FILL
		var low = _spin(row,0,0,100)
		studio.menu._text(row,"至",16,UI.DIM)
		limits[field] = [low,_spin(row,100,0,100)]


func load_params(p):
	for key in rows: rows[key].set_value_no_signal(p[key])
	for tag in tags: tags[tag].set_pressed_no_signal(tag in p.skills)
	for key in limits:
		var pair = p.limits.get(key,[0,100])
		for i in 2: limits[key][i].set_value_no_signal(pair[i])
	surface.select(Profile.SURFACES.find(p.surface))
	priority.set_value_no_signal(p.priority)
	suffix.text = p.suffix
	_select("生产与自然")


func draft():
	var p = {"surface":surface.text,"priority":int(priority.value),"limits":{},"skills":[],"suffix":suffix.text}
	for key in rows: p[key] = int(rows[key].value)
	for key in limits:
		var pair = [int(limits[key][0].value),int(limits[key][1].value)]
		if pair!=[0,100]: p.limits[key] = pair
	for tag in tags:
		if tags[tag].button_pressed: p.skills.append(tag)
	return p
