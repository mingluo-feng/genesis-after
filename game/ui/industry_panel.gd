extends ScrollContainer
## 仅查看已选年份的全国收支，建国时还没有结算，单列初始预览。
const UI = preload("res://game/ui/observer_style.gd")
var visible_model
var allocation_rows
var products
const SYMBOLS = ["grain","industry","research"]
const COLORS = [Color("f4d491"),Color("83c3ee"),Color("79e5c7")]
var host
var bars = []
var numbers = []
var goals = []
var effective = []
var ledger = []
var accounts
var resources = []
var target
var totals
var notes
var decision
var basis_button
var rationale
var breakdown
var chart
var result


static func color_for(i):
	return COLORS[i] if i<3 else Color.from_hsv(fmod(0.92+0.618*(i-3),1.0),0.41,1.0)


func _outputs(model,b):
	products.visible = not model.standard
	if model.standard: return
	var lines = []
	for item in model.rows:
		var yields = b.get("receipts",{}).get(item.id,{})
		var amounts = []
		for k in yields: amounts.append(("可供粮" if k=="粮食" else k)+" "+host.C.num(yields[k]))
		var detail = "　".join(amounts) if amounts else model.recipe(item)
		if amounts and item.work!="direct": detail = model.WORK[item.work]+"　"+detail
		lines.append(item.name+"　·　"+detail)
	if b.get("products",{}).get("粮食",0)>b.get("harvest",0): lines.append("收粮达到储备上限，按实际入仓量记账。")
	products.text = "\n".join(lines)


func build(screen):
	host = screen
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	size_flags_vertical = SIZE_EXPAND_FILL
	UI.scroll(get_v_scroll_bar())
	var col = host._box(self,true,true,15)
	var header = _row(col,"产业分配",["占比","偏好","投入"])
	header.size_flags_vertical = SIZE_SHRINK_BEGIN
	allocation_rows = host._box(col,true,false,12)
	products = _note(col,UI.DIM)
	UI.rule(col)
	_row(col,"生产收支",["产出","消耗","结余"])
	accounts = host._box(col,true,false,10)
	UI.rule(col)
	target = host._label(col,"",18)
	chart = Control.new()
	chart.custom_minimum_size.y = 148
	chart.draw.connect(_plot)
	chart.resized.connect(chart.queue_redraw)
	col.add_child(chart)
	UI.rule(col)
	totals = _note(col,UI.TEXT)
	decision = _note(col,UI.MINT)
	notes = _note(col,UI.DIM)
	basis_button = UI.action(col,"查看决策依据",_toggle_rationale,0,17,"down")
	rationale = _note(col,UI.TEXT)
	rationale.hide()
	var more = UI.action(col,"收支明细",_toggle_breakdown,0,17,"down")
	more.alignment = HORIZONTAL_ALIGNMENT_LEFT
	breakdown = _note(col,UI.TEXT)
	breakdown.hide()


func _industries(model):
	if visible_model==model: return
	visible_model = model
	for child in allocation_rows.get_children():
		allocation_rows.remove_child(child)
		child.queue_free()
	for child in accounts.get_children():
		accounts.remove_child(child)
		child.queue_free()
	for items in [bars,numbers,goals,effective,ledger]: items.clear()
	resources = ["粮食","矿产","研究"] if model.standard else ["粮食"]
	if not model.standard:
		for item in model.rows:
			var native = {"field":["驼兽","矿产"],"mine":["矿产","物料"],"lab":["研究","矿产"],"direct":[]}
			for k in native[item.work]+item.outputs.keys():
				if k not in resources: resources.append(k)
	if not host.sim.basis.standard:
		for row in host.sim.basis.stores.values():
			if row.name!="成长点" and row.name not in resources: resources.append(row.name)
	for i in resources.size():
		var row = host._box(accounts,false,false,6)
		if model.standard and i<SYMBOLS.size():
			_symbol(row,i,resources[i])
			row.add_spacer(false)
		else:
			var label = host._label(row,resources[i],16,"text",true)
			label.mouse_filter = MOUSE_FILTER_PASS
			label.tooltip_text = resources[i]
			label.clip_text = true
			label.add_theme_color_override("font_color",color_for(i))
		ledger.append([_value(row,UI.TEXT),_value(row,UI.DIM),_value(row,UI.WHITE)])
	for i in model.rows.size():
		var row = host._box(allocation_rows,false,false,6)
		var item = model.rows[i]
		var tint = color_for(i)
		if model.standard: _symbol(row,i,item.name)
		else:
			var label = host._label(row,item.name,16)
			label.clip_text = true
			label.custom_minimum_size.x = 78
			label.add_theme_color_override("font_color",tint)
			label.mouse_filter = MOUSE_FILTER_PASS
			label.tooltip_text = item.name+"　"+model.recipe(item)
		var bar = ProgressBar.new()
		bar.show_percentage = false
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.size_flags_vertical = SIZE_SHRINK_CENTER
		bar.custom_minimum_size.y = 8
		bar.add_theme_stylebox_override("background",UI.surface(Color("22404c"),0,3,Color.TRANSPARENT))
		bar.add_theme_stylebox_override("fill",UI.surface(tint,0,3,Color.TRANSPARENT))
		row.add_child(bar)
		bars.append(bar)
		numbers.append(_value(row,tint))
		goals.append(_value(row,UI.DIM))
		effective.append(_value(row,UI.TEXT))


func _row(col,caption,titles):
	var row = host._box(col,false,false,6)
	host._label(row,caption,20,"text",true).add_theme_font_override("font",host.menu.serif)
	for text in titles:
		_value(row,UI.DIM).text = text
	return row


func _symbol(row,i,caption):
	UI.seal(row,21).texture = UI.Icons.icon(SYMBOLS[i],21,"#"+COLORS[i].to_html(false))
	host._label(row,caption,17)


func _value(row,tint):
	var label = host._label(row,"",16)
	label.clip_text = true
	label.custom_minimum_size.x = 66
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.add_theme_color_override("font_color",tint)
	return label


func _note(col,tint):
	var label = host._label(col,"",16)
	label.add_theme_color_override("font_color",tint)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_constant_override("line_spacing",5)
	return label


func _toggle_rationale():
	rationale.visible = not rationale.visible
	if rationale.visible:
		await get_tree().process_frame
		await get_tree().process_frame
		if rationale.visible: scroll_vertical = roundi(basis_button.position.y)


func _toggle_breakdown():
	breakdown.visible = not breakdown.visible
	if breakdown.visible:
		ensure_control_visible.call_deferred(breakdown)


func _amount(value):
	return "0" if value <= 0 else String.num(value,2).trim_suffix(".0")


func refresh():
	var w = host.sim
	var c = host.frame.nations[host.focus]
	_industries(w.production)
	basis_button.hide()
	rationale.hide()
	if w.decision_index and host.frame.round>0:
		var page = w.journal.pages[host.frame.round].get(c.id,[])
		for i in range(page.size()-1,-1,-1):
			var entry = page[i]
			var proof = entry.evidence
			var report = proof.inputs.get("advice",proof.decision.get("supply",{}))
			if not report: continue
			var reader = preload("../history/ui/evidence_reader.gd")
			var advice = proof.inputs.has("advice")
			basis_button.text = "查看供需建议" if advice else "查看决策依据"
			basis_button.show()
			rationale.text = "\n".join(reader.decision_lines(report,advice))
			for skip in report.excluded: rationale.text += "\n"+"　".join(skip)
			break
	for i in bars.size():
		bars[i].value = c.shares[i]
		numbers[i].text = "%d%%" % c.shares[i]
		goals[i].text = "%d%%" % c.target[i]
	if c.has("awaiting") or (c.has("established") and c.balance.is_empty()):
		chart.hide()
		result = {}
		target.text = "建国计划" if c.has("awaiting") else "建国当年"
		totals.text = "预定首都 "+w.geography.place_name(c.awaiting) if c.has("awaiting") else "建国人口 %d 人" % c.pop
		decision.text = "待建国" if c.has("awaiting") else "次年开始生产"
		notes.text = "建国后下一年开始记录产业收支。"
		notes.add_theme_color_override("font_color",UI.DIM)
		breakdown.text = "暂无收支记录"
		_outputs(w.production,{})
		for row in ledger+[effective]:
			for cell in row:
				cell.text = "—"
				cell.tooltip_text = ""
		return
	var regions = c.land
	if c.has("fell"): regions = w.journal.pages[c.fell][c.id].back().data.regions
	var caps = w.economy.capacity(regions,w.land)
	var settled = not c.balance.is_empty()
	result = c.balance if settled else w.preview(c,c.shares)
	target.text = "历年产出" if settled else "初始计划预览"
	if c.has("fell"): target.text = host.calendar.date(c.fell)+"灭国 · 末年收支"
	chart.visible = settled
	chart.queue_redraw()
	var rows = []
	for key in resources:
		var spent = null
		var product = w.basis.product_ids.get(key,key)
		var balance = result.get("goods",{}).get(product,0)
		match key:
			"粮食":
				spent = result.eat-result.short+result.paid+result.overflow+result.get("loss",0)+result.get("spoilage",0)+result.get("released_food",0)+result.get("storm_loss",0)
				balance = result.food
			"矿产":
				spent = result.farm_cost+result.study_cost
				balance = result.ore
			"研究": balance = result.research
			"物料":
				spent = result.materials_used
				balance = result.materials
			"驼兽":
				spent = result.get("herd_loss",0)
				balance = c.beast if settled else c.beast+result.herd+result.get("beast_delta",0)
		var income = _yield_of(result,key)
		for amount in result.get("supply",{}).get("flows",{}).get(product,{}).values():
			if amount<0: spent = (spent if spent!=null else 0)-amount
		for change in result.get("basis",{}).get("changes",{}).values():
			if change.name!=key: continue
			if change.actual<0: spent = (spent if spent!=null else 0)-change.actual
			else: income += change.actual
		rows.append([income,spent,balance])
	_outputs(w.production,result)
	for i in bars.size():
		effective[i].text = _amount(result.active[i])
		effective[i].tooltip_text = "有效投入　"+host.C.num(result.active[i])
	for i in rows.size():
		for j in 3:
			var value = rows[i][j]
			var cell = ledger[i][j]
			cell.text = _amount(value) if value != null else "—"
			cell.tooltip_text = host.C.num(value) if value != null else ""
	ledger[0][1].tooltip_text = "含口粮、增长耗粮和溢出"
	if "研究" in resources: ledger[resources.find("研究")][2].tooltip_text = "累计研究　"+host.C.num(result.research)
	totals.text = "人口 %d / %d　 生产力 %s　 闲置 %s" % [c.pop,w._cap(c),_amount(result.power),_amount(result.idle)]
	decision.text = result.get("decision","初始计划")
	var warnings = result.limits.duplicate()
	if result.short > 0:
		warnings.push_front("缺粮 "+host.C.num(result.short))
	notes.text = " · ".join(warnings) if warnings else "本期未触发生产限制。"
	notes.add_theme_color_override("font_color",Color("ffa28f") if result.short > 0 else UI.DIM)
	breakdown.text = ("劳动效率 ×%s　平原 %s　林水 %s　工业 %s\n期末人口 %d　增长 %d　减员 %d\n口粮与工业需粮 %s　增长耗粮 %s　溢出 %s\n农业耗矿 %s　科研耗矿 %s\n农业改良 %d 级　驼兽 +%s" % [
		host.C.num(c.efficiency),host.C.num(caps.farm),host.C.num(caps.water+caps.forest),host.C.num(caps.industry),
		result.pop,result.born,result.lost,host.C.num(result.eat),host.C.num(result.paid),host.C.num(result.overflow),
		host.C.num(result.farm_cost),host.C.num(result.study_cost),result.level,host.C.num(result.herd)])
	if result.has("flows"):
		ledger[0][1].tooltip_text = "实食、调运、满仓损耗与辖地转出"
		if result.has("spoilage"):
			ledger[0][1].tooltip_text += "\n另计储粮损耗 %d，饥荒死亡 %d 人" % [result.spoilage,result.lost]
		breakdown.text = ("年末人口 %d　出生 %d　死亡 %d\n需粮 %d　实食 %d　调运损耗 %d\n物料生产 %d　工程用料 %d　余料 %d\n农具耗矿 %s　科研耗矿 %s\n农业改良 %d 级　驼兽 +%s" % [
			result.pop,result.born,result.flows.deaths,result.eat,result.eat-result.short,result.loss,
			result.materials_made,result.materials_used-result.get("mobilization",{}).get("materials",0),result.materials,host.C.num(result.farm_cost),
			host.C.num(result.study_cost),result.level,host.C.num(result.herd)])
		if result.has("mobilization"):
			var bill = result.mobilization
			decision.text += "　动员 %d 人，用料 %d" % [bill.workers,bill.materials]


func _yield_of(b,key):
	match key:
		"粮食": return b.harvest
		"矿产": return b.mined
		"研究": return b.study
		"物料": return b.materials_made
		"驼兽": return b.herd+b.get("herd_loss",0)
	var total = b.get("products",{}).get(key,0)
	var id = host.sim.basis.product_ids.get(key,key)
	for n in b.get("supply",{}).get("flows",{}).get(id,{}).values(): total += maxf(0,n)
	return total


func _plot():
	var last = host.frame.nations[host.focus].get("fell",host.frame.round)
	if last < 1 or chart.size.x < 80:
		return
	var first = maxi(host.frame.nations[host.focus].get("established",0)+1,last-11)
	if first>last: return
	var samples = []
	var peak = 1.0
	for year in range(first,last+1):
		var b = host.sim.history[year].nations[host.focus].balance
		var values = resources.map(func(k):return _yield_of(b,k))
		for change in b.get("basis",{}).get("changes",{}).values():
			if change.name in resources: values[resources.find(change.name)] += maxf(0,change.actual)
		for value in values:
			peak = maxf(peak,value)
		samples.append(values)
	peak = ceilf(peak)
	var box = Rect2(40,10,chart.size.x-50,chart.size.y-42)
	var font = get_theme_default_font()
	for i in 5:
		var y = box.end.y-box.size.y*i/4
		chart.draw_line(Vector2(box.position.x,y),Vector2(box.end.x,y),UI.LINE)
		chart.draw_string(font,Vector2(0,y+5),host.C.num(peak*i/4),HORIZONTAL_ALIGNMENT_LEFT,39,13,UI.DIM)
	for i in resources.size():
		var points = PackedVector2Array()
		for j in samples.size():
			var x = box.position.x+box.size.x*j/maxi(1,last-first)
			var pos = Vector2(x,box.end.y-box.size.y*samples[j][i]/peak)
			points.append(pos)
			chart.draw_circle(pos,2.7,color_for(i),true,-1,true)
			if i == 0 and (j%3 == 0 or first+j == last) and (j == 0 or first+j != last-1):
				chart.draw_string(font,Vector2(x-15,box.end.y+24),host.calendar.date(first+j,true),HORIZONTAL_ALIGNMENT_LEFT,-1,13,UI.DIM)
		if points.size() > 1:
			chart.draw_polyline(points,color_for(i),1.8,true)
