extends "res://game/world/country_choice.gd"
## 读档时使用固定列宽。首列与数值一起响应点击，不随表格排序更改行动顺序。
const C = preload("res://game/history/chronicle.gd")
const NAME_WIDTH = 220
const COLUMNS = {
	"pop":["人口",80,"人口 / 人口上限"],
	"land":["领地",54,"领地数量（区）"],
	"food":["粮食",81,"粮食库存"],
	"ore":["矿石",81,"矿石库存"],
	"beast":["驼兽",77,"驼兽库存"],
	"rule":["统治",52,"统治"],
	"tech":["科技",52,"科技"],
	"culture":["文化",52,"文化"],
	"moves":["行动力",82,"剩余行动力 / 每年行动力"],
	"points":["点数",55,"未分配成长点数"]
}
const SKILL_COLUMNS = ["rule","tech","culture"]
var displayed = {}
var skills = []
var stats
var cells = {}


static func headers(host,parent,sort_fn):
	var bar = host._box(parent,false,false,0)
	var buttons = {}
	for key in ["order"]+COLUMNS.keys():
		var text = "国家" if key == "order" else COLUMNS[key][0]
		var width = NAME_WIDTH if key == "order" else COLUMNS[key][1]
		var b = UI.action(bar,text,sort_fn.bind(key),width,16)
		b.clip_text = true
		# 窄列也为排序箭头保留位置。
		for state in ["normal","pressed","hover","focus"]:
			var style = b.get_theme_stylebox(state)
			style.content_margin_left = 1
			style.content_margin_right = 1
		if key == "order":
			b.text = "  国家  ·  行动顺序"
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.tooltip_text = "恢复原本的行动顺序"
		else:
			b.tooltip_text = COLUMNS[key][2]+"，点击排序"
		buttons[key] = b
	return buttons


func fill(host,values,basis):
	stats = values
	subtitle.text = basis.policy_summary(civilization.policy)
	for id in basis.ordered():
		var field = "housing" if id=="pop" else id
		var available = values.has(field) or values.get("abilities",{}).has(id)
		var amount = basis.level(values,id) if available else -1
		skills.append(basis.skills[id].name+" "+(str(int(amount)) if available else "—"))
		if skills.size()<=3: displayed[SKILL_COLUMNS[skills.size()-1]] = amount
	row.add_theme_constant_override("separation",0)
	row.offset_right = 0
	var identity = host._box(row,false,false,10)
	identity.custom_minimum_size.x = NAME_WIDTH-row.offset_left
	identity.mouse_filter = MOUSE_FILTER_IGNORE
	row.get_child(0).reparent(identity)
	info.reparent(identity)
	tag.reparent(info)
	tag.add_theme_font_size_override("font_size",13)
	subtitle.add_theme_font_size_override("font_size",14)
	title.add_theme_font_size_override("font_size",18)
	for key in COLUMNS:
		var label = host._label(row,_number(key),17)
		label.custom_minimum_size.x = COLUMNS[key][1]
		label.clip_text = true
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.add_theme_color_override("font_color",Color("f3dca7") if key in ["food","ore","beast"] else UI.TEXT)
		if key == "pop" and not stats.pop: label.add_theme_color_override("font_color",Color("ffa889"))
		if label.text.length() > 7: label.add_theme_font_size_override("font_size",14)
		if key in Packs.PRIORITIES: label.visible = SKILL_COLUMNS.find(key)<skills.size()
		cells[key] = label


func value(key):
	return stats.land.size() if key == "land" else displayed.get(key,stats[key])


func _number(key):
	if key == "pop": return "%d/%d" % [stats.pop,stats.limit]
	if key == "moves": return "%d/%d" % [stats.moves,stats.ap]
	var n = value(key)
	if n<0 and key in Packs.PRIORITIES: return "—"
	if n >= 1000000: return C.num(roundf(n/1000.0)/10.0)+"万"
	if n > 0 and n < 0.001: return "<0.001"
	return C.num(roundf(n*1000)/1000)


func highlight(active,participating=true):
	super.highlight(active,participating)
	if not stats: return
	var badge = "本国" if active else ("存档本国" if original else "")
	if not stats.pop: badge = ("已灭亡" if stats.has("fell") else "人口归零")+(" · "+badge if badge else "")
	if stats.has("awaiting"): badge = "待建国"
	tag.text = badge
	tag.visible = not badge.is_empty()
	subtitle.add_theme_color_override("font_color",UI.MINT if active else UI.DIM)
	if stats.has("awaiting"):
		tooltip_text = title.text+"　待建国 · 预定首都 "+stats.awaiting
		return
	tooltip_text = "%s　%s %s\n人口 %d / %d　领地 %d 区\n粮食 %s　矿石 %s　驼兽 %s\n%s\n剩余行动力 %d / %d　成长点数 %d\n累计研究 %s　农业改良 %d 级" % [
		title.text,"故都" if stats.has("fell") else "首都",stats.former_capital if stats.has("fell") else stats.land[0],stats.pop,stats.limit,stats.land.size(),C.num(stats.food),C.num(stats.ore),C.num(stats.beast),
		"　".join(skills),stats.moves,stats.ap,stats.points,C.num(stats.research),stats.level]
	tooltip_text += "\n"+subtitle.text
