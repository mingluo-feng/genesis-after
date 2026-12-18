extends Control
## 国家图志只使用文明包与当前开局预览，不启动模拟。
const UI = preload("res://game/ui/observer_style.gd")
const Packs = preload("res://simulation/countries/civilizations.gd")
var art = TextureRect.new()
var heading
var crest
var lead
var synopsis
var values = {}
var skills
var selected_pack = {}
var mode = []
var settings


func build(panel):
	settings = panel
	var host = panel.host
	var menu = panel.menu
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	offset_left = panel.preview.offset_left
	mouse_filter = MOUSE_FILTER_STOP
	var ink = ColorRect.new()
	ink.color = Color("081821")
	add_child(ink)
	ink.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(art)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	art.offset_bottom = -174
	var shade = ColorRect.new()
	art.add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shader = Shader.new()
	shader.code = """
shader_type canvas_item;
void fragment(){
	float left = 1.0-smoothstep(0.,.29,UV.x);
	float bottom = smoothstep(.42,.995,UV.y);
	float top = .28*(1.-smoothstep(0.,.32,UV.y));
	COLOR = vec4(.0314,.094,.129,1.-(1.-left)*(1.-bottom)*(1.-top));
}"""
	shade.material = ShaderMaterial.new()
	shade.material.shader = shader
	var col = host._box(self,true,false,15)
	col.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	col.offset_left = 106
	col.offset_right = -72
	col.offset_top = -474
	col.offset_bottom = -128
	var row = host._box(col,false,false,20)
	crest = UI.seal(row,84)
	crest.size_flags_vertical = SIZE_SHRINK_CENTER
	var names = host._box(row,true,true,3)
	lead = host._label(names,"",18,"text",true)
	lead.add_theme_color_override("font_color",UI.MINT)
	heading = host._label(names,"",46,"text",true)
	heading.add_theme_font_override("font",menu.serif)
	heading.add_theme_color_override("font_color",UI.WHITE)
	for label in [lead,heading]:
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_color_override("font_outline_color",Color("0418248c"))
		label.add_theme_constant_override("outline_size",4)
	synopsis = host._label(col,"",18)
	synopsis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	synopsis.max_lines_visible = 2
	synopsis.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	synopsis.custom_minimum_size.y = 55
	synopsis.add_theme_constant_override("line_spacing",4)
	synopsis.add_theme_color_override("font_color",UI.TEXT)
	var attributes = host._box(col,false,false,17)
	for pair in [["pop","人口"],["ap","行动力"]]:
		var item = host._box(attributes,false,false,10)
		var key = pair[0]
		var badge = UI.seal(item,30)
		badge.size_flags_vertical = SIZE_SHRINK_CENTER
		var icon = "action" if key == "ap" else key
		var path = preload("res://game/game_files.gd").artwork("assets/icon-"+icon+".svg")
		var image = Image.load_from_file(path) if FileAccess.file_exists(path) else null
		badge.visible = image != null
		if image: badge.texture = ImageTexture.create_from_image(image)
		menu._text(item,pair[1],17,"b9cfd3")
		values[key] = menu._text(item,"",23,"ffefd1")
	var scroll = panel._scroll(col)
	scroll.custom_minimum_size.y = 60
	skills = panel.openings.flow(scroll)
	UI.rule(col)
	row = host._box(col,false,false,18)
	var label = host._label(row,"开局方式",18,"text",true)
	label.add_theme_color_override("font_color",UI.DIM)
	var options = host._box(row,false,false,6)
	for i in 2:
		var button = UI.action(options,["自主演化","首年亲政"][i],set_mode.bind(i == 1),146,18)
		button.tooltip_text = ["各国自主行动，随时可以接管本国","第一年就由你决定本国的行动"][i]
		button.custom_minimum_size.y = 46
		mode.append(button)
	set_mode(false)
	hide()


func set_mode(manual):
	settings.manual = manual
	for i in 2:
		var active = (i == 1) == manual
		mode[i].add_theme_stylebox_override("normal",UI.surface(UI.MINT if active else Color("112d38"),6,8,Color.TRANSPARENT if active else UI.LINE))
		mode[i].add_theme_color_override("font_color",Color("07262e") if active else UI.TEXT)
	settings.update_choice_label()


func display(pack,seal,location):
	if selected_pack != pack:
		selected_pack = pack
		art.texture = settings.menu.pack_picture(pack)
		heading.text = pack.name
		crest.texture = seal
		synopsis.text = (pack.flavor if pack.flavor else pack.story).strip_edges().replace("\n"," ")
		synopsis.tooltip_text = synopsis.text
		for key in values:
			var n = Packs.Base.Core.opening_ap(pack,settings.host.sim.initial_action_points()) if key == "ap" else int(pack.stats[key])
			values[key].text = str(n * (100 if key == "pop" else 1))
	var basis = settings.Simulation.WorldBasis.new(settings.basis_pack)
	lead.text = "本国   /   "+basis.policy_summary(pack.policy)+("      ·      "+location if location else "")
	lead.tooltip_text = lead.text
	settings.openings.show_measures(skills,settings.openings.skill_values(pack.id,false))
	var data = settings.openings.abilities.get(pack.id,{})
	if data:
		values.pop.text = str(data["人口"])
		values.ap.text = str(int(data["行动力"]))
	show()
