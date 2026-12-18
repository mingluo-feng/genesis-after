extends AcceptDialog
const ObserverStyle = preload("res://game/ui/observer_style.gd")
## 判定详情只读封存的证据。国家名称来自本局开局副本，地区归属取行动当时的记录。
const C = preload("res://game/history/chronicle.gd")
const Reader = preload("res://game/history/ui/evidence_reader.gd")
const LABELS = {"moves":"行动力","pop":"人口","food":"粮食","ore":"矿产","beast":"驼兽","land":"地区数"}
var heading
var result
var details
var colors
var screen


func build(host):
	title = "行动判定"
	ok_button_text = "返回战报"
	exclusive = true
	screen = host
	colors = host.colors
	ObserverStyle.dialog(self,20)
	var body = host._box(self,true,true,12)
	heading = host._label(body,"",17,"text_dim",true)
	result = host._label(body,"",23,"text",true)
	ObserverStyle.rule(body)
	details = RichTextLabel.new()
	details.selection_enabled = true
	details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_theme_font_size_override("normal_font_size",17)
	details.add_theme_constant_override("line_separation",6)
	body.add_child(details)


func _section(label,lines):
	details.push_color(ObserverStyle.MINT)
	details.add_text(label+"\n")
	details.pop()
	details.push_color(Color(colors.text))
	details.add_text("\n".join(lines)+"\n\n")
	details.pop()


func show_record(entry,races,date):
	if not entry.data.has("check"):
		_show_accounts(entry,races,date)
		return
	title = "行动判定"
	var d = entry.data
	var check = d.check
	var explore = entry.kind == "explore"
	var owner = races[check.owner].name if check.owner else "无主"
	heading.text = "%s    %s    〔%s〕    %s    ·    %s" % [
		races[entry.country].name,date,C.ref_no(entry),"玩家手操" if entry.actor == "player" else "国家自主行动",check.version]
	result.text = "%s%s    %s    ·    行动前%s" % [
		"探索" if explore else "扩张","成功" if d.success else "失败",d.region+"（"+d.terrain+"）",owner]
	result.add_theme_color_override("font_color",Color(colors.green if d.success else colors.red))
	details.clear()
	var inputs = ["%s %d  %s  %s %d  =  目标 %d" % [("基础值" if check.has("formula") else C.STATS[check.stat]),check.base,
		"+" if check.modifier >= 0 else "−","此前探索次数" if explore else "相邻领地修正",
		abs(check.modifier),d.target]]
	if check.has("formula"): inputs.append("世界公式　"+check.formula)
	if explore:
		inputs.append("本国第 %d 次探索此地，第 %d 次起保底成功。" % [check.attempt,check.exploreGuaranteedAt])
	else:
		inputs.append("共边的本国地区每区 +1，外国地区每区 −1，无主地区不计。")
		for item in check.neighbors:
			inputs.append("  %s  %s   %+d" % [item.region,races[item.country].name,item.delta])
	_section("目标值怎么算",inputs)
	var outcome = {
		"auto_success":"目标达到自动成功门槛，掷点不改变结果。",
		"roll":"掷点未超过目标，且未掷出必败点数，判定成功。",
		"guarantee":"通常判定未通过，探索次数达到保底门槛，改判成功。",
		"auto_fail":"掷出必败点数，且没有适用的保底，判定失败。",
		"above_target":"掷点超过目标，且没有适用的保底，判定失败。"}
	_section("为何%s" % ("成功" if d.success else "失败"),[
		"第 %d 次掷骰  ·  %d 面骰掷出 %d    /    目标 %d" % [check.draw,check.die,d.roll,d.target],
		"目标 ≥ %d 自动成功。否则掷出 %d 时通常判定失败。" % [check.autoSuccessAt,check.autoFail],
		outcome[check.reason]])
	var changes = []
	if explore and d.success:
		for key in check.goods:
			changes.append("%s产出%s %s × 探索倍率 %s" % [
				d.terrain,LABELS.get(key,key),C.num(check.goods[key]),C.num(check.multiplier)])
	elif explore:
		changes.append("探索失败，损失 %d 人。" % check.cost.pop)
	else:
		var sent = "，成功后外派 %d 人" % check.get("settlers",check.cost.pop) if d.success else "，未派出人口"
		changes.append("尝试扩张消耗 %s 粮%s。" % [C.num(check.cost.food),sent])
	var local = entry.get("evidence",{}).get("inputs",{})
	if local.has("origin") and local.residents:
		changes.append("%s%s　%s。" % [local.origin,"派出的探员" if explore else "迁出的居民",C.Regional.residents(local.residents)])
	for key in LABELS:
		if d.before[key] != d.after[key]:
			var label = LABELS[key]
			changes.append("%s    %s → %s" % [label,C.num(d.before[key]),C.num(d.after[key])])
	_section("这次行动改变了什么",changes)
	if entry.has("evidence") and entry.evidence.decision.has("eligible"):
		_section("为何选择这里",Reader.site(entry))
	details.scroll_to_line(0)
	popup_centered_clamped(Vector2i(720,660),0.9)


func _show_accounts(entry,races,date):
	title = Reader.TITLES[entry.kind]
	var actor = {"ai":"国家自主决策","player":"玩家手操"}.get(entry.actor,"世界规则")
	heading.text = "%s    %s    〔%s〕    %s    ·    %s" % [
		races[entry.country].name,date,C.ref_no(entry),actor,entry.evidence.version]
	result.text = title
	if entry.kind == "settlement":
		var d = entry.data
		result.text += "    ·    余粮 %s    存矿 %s    人口 %d" % [C.num(d.after.food),C.num(d.after.ore),d.after.pop]
	result.add_theme_color_override("font_color",ObserverStyle.MINT)
	details.clear()
	for section in Reader.sections(entry,races,screen.calendar):
		_section(section[0],section[1])
	details.scroll_to_line(0)
	popup_centered_clamped(Vector2i(790,714),0.93)
