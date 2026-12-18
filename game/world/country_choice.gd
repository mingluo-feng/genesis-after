extends Button
## 本国选择与是否参演各自响应点击。两处名单使用同一份国徽和国策。
const UI = preload("res://game/ui/observer_style.gd")
const Packs = preload("res://simulation/countries/civilizations.gd")
var tag
var info
var title
var country
var original = false
var crest
var civilization
var subtitle
var row


func build(host,id,pack,action,saved=false):
	country = id
	civilization = pack
	original = saved
	crest = host.menu.pack_crest(pack)
	custom_minimum_size.y = 66
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	pressed.connect(action.bind(id))
	row = host._box(self,false,false,12)
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -10
	var flag = UI.seal(row,44)
	flag.size_flags_vertical = SIZE_SHRINK_CENTER
	flag.texture = crest
	info = host._box(row,true,true,1)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	title = host._label(info,pack.name,19,"text",true)
	subtitle = host._label(info,Packs.policy_summary(pack.policy),15,"text_dim",true)
	if pack.has("entity_rules"):
		var skill = Packs.Behavior.entity_trait(Packs.Behavior.from_country(pack))
		subtitle.text = skill.get("name",pack.entity_rules.get("deposit",{}).get("name",""))
	if not Packs.needs_capital(pack):
		subtitle.text = "无国土 · "+(subtitle.text if subtitle.text else "无常住地区")
	subtitle.add_theme_color_override("font_color",UI.DIM)
	for label in [title,subtitle]:
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tag = host._label(row,"",15)
	tag.add_theme_color_override("font_color",UI.MINT)
	for control in [row,info,title,subtitle,tag]:
		control.mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("focus",UI.surface(Color.TRANSPARENT,0,8,UI.MINT))
	highlight(false)


func highlight(active,participating=true):
	var base = UI.surface(Color("12403f") if active else Color.TRANSPARENT,0,9,Color("55e1bf77") if active else Color.TRANSPARENT)
	add_theme_stylebox_override("normal",base)
	add_theme_stylebox_override("pressed",base)
	add_theme_stylebox_override("hover",UI.surface(Color("16464a") if active else Color("13333e"),0,9,UI.LINE))
	modulate.a = 1.0 if participating else 0.46
	title.add_theme_color_override("font_color",UI.MINT if active else UI.WHITE)
	tag.text = "本国" if active else ("存档本国" if original else "")
	tag.add_theme_color_override("font_color",UI.MINT if active else UI.DIM)
	tooltip_text = title.text+" · "+subtitle.text
	if not Packs.needs_capital(civilization):
		tooltip_text += "　点击选择起始地区，可与其他国家同区，不能接管"
		return
	if not participating: tooltip_text += "　点击加入本局并设为本国"
	elif not active: tooltip_text += "　点击设为本国"
