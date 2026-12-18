extends PanelContainer
## 封页逐实例检索，不读取当前结算器，回看截止所选年份。
const UI = preload("observer_style.gd")
var hud
var list = ItemList.new()
var text = RichTextLabel.new()
var locations = {}


static func describe(r):
	var target = r.target+" · "+r.feature+"/"+r.field if r.has("field") and r.has("feature") else r.target
	var detail = "%s　%s　申请 %s，实际 %s" % [r.rule,target,str(r.amount),str(r.actual)]
	if r.target.ends_with("损失千分比") or r.target=="仓损千分比":
		var unit = "粮" if r.target=="仓损千分比" else ("格" if r.target=="农牧损失千分比" else "点")
		detail = "%s　申请 %.1f%%，实际损失 %d %s"%[r.rule,r.amount/10.0,r.actual,unit]
	if r.has("center"): detail = "波及"+r.region+"　"+detail
	if r.target=="邻区评分":
		detail = "%s　%s → %s　评分 %s" % [r.rule,r.region,r.get("to","—"),str(r.amount)]
	if r.get("reason","")=="等待地块回执": return "%s　%s　申请 %s（独立试验）" % [r.rule,target,str(r.amount)]
	if r.get("reason",""): detail += "（"+r.reason+"）"
	return detail


static func summary(s):
	var words = ["存续 %d 年" % s.age]
	for key in s.values: words.append(key+" "+str(s.values[key]))
	return "　".join(words)


func build(parent):
	hud = parent
	add_theme_stylebox_override("panel",UI.surface(Color("071f2df8"),22))
	var page = hud.host._box(self,true,true,16)
	var head = hud.host._box(page)
	hud.host._label(head,"实体观测",23)
	head.add_spacer(false)
	UI.action(head,"定位地区",_locate)
	UI.action(head,"关闭",hud.close)
	var row = hud.host._box(page,false,true,18)
	row.add_child(list)
	list.custom_minimum_size.x = 226
	UI.index_list(list)
	list.add_theme_constant_override("v_separation",12)
	list.item_selected.connect(_read)
	row.add_child(text)
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	UI.reading(text,17)
	hide()


func open():
	hud.host.timer.stop()
	hud.host._refresh()
	hud.reveal(self)
	locations.clear()
	list.clear()
	var host = hud.host
	var defs = host.sim.world_setup.get("wonders",{}).get("definitions",{})
	var titles = {}
	for i in host.frame.round+1:
		if not host.sim.history[i].has("wonders"): continue
		var page = host.sim.history[i].wonders
		for r in page.audit:
			if r.target=="诞生": titles[r.id] = defs[r.entity].name
	for row in host.frame.get("entity_countries",[]):
		if not row.has("realm"): continue
		var index = list.add_item(row.collection if row.collection else "内化宇宙")
		list.set_item_metadata(index,"realm/"+row.id)
		if row.archive: locations["realm/"+row.id] = row.archive.back().place
	for id in titles:
		var s = host.frame.wonders.instances.get(id)
		var index = list.add_item("%s · %s%s" % [titles[id],id,"" if s else "（已消亡）"])
		list.set_item_metadata(index,id)
		if s: locations[id] = s.region
	text.text = "截至本年，尚无实体诞生。"
	if list.item_count:
		list.select(0)
		_read(0)


func _read(index):
	var id = list.get_item_metadata(index)
	var host = hud.host
	if id.begins_with("realm/"):
		for row in host.frame.entity_countries:
			if id=="realm/"+row.id:
				_read_realm(host,row)
				return
	var lines = []
	for i in range(host.frame.round,-1,-1):
		var page = host.sim.history[i].wonders
		var s = page.instances.get(id)
		var facts = page.audit.filter(func(r): return r.id==id)
		if not facts and not s: continue
		lines.append("%s　%s" % [host.calendar.date(i),host.map.observed.place_name(s.region) if s else "已消亡"])
		if s: lines.append(summary(s))
		for r in facts: lines.append(describe(r))
		lines.append("")
	text.text = "\n".join(lines)
	text.scroll_to_line(0)


func _read_realm(host,row):
	var r = row.realm
	var lines = ["%s　·　%s"%[row.collection,host.calendar.date(host.frame.round)],
		"累计收纳 %d 人　　内界居民 %d 人"%[row.inside,r.people],
		"本年进入 %d 人　　内界新生 %d 人"%[r.arrivals,r.get("born",0)],
		"科技 %d　文化 %d　余粮 %d　收获 %d"%[r.tech,r.culture,r.food,r.get("harvest",0)],
		"植被 %d 点　兽群 %d 只"%[r.plants,r.animals],"","内界聚落"]
	var names = host.frame.nations
	for cid in r.nations:
		var nation = r.nations[cid]
		var groups = []
		for sid in nation.people:
			groups.append("%s %d"%[host.sim.local_state.species[sid].name,nation.people[sid]])
		lines.append("%s　%d 座聚落　科技 %d　文化 %d"%[names.get(cid,{}).get("name","无主地区"),nation.villages,nation.tech,nation.culture])
		lines.append("　"+"、".join(groups))
	if not r.nations: lines.append("尚无居民进入")
	lines.append("\n生态收纳累计")
	for k in r.ecology:
		var unit = "点" if k=="林草" else ("只" if k in ["野兽","驼兽"] else "格")
		lines.append("%s　%d %s"%[k,r.ecology[k],unit])
	if not r.ecology: lines.append("尚未收纳动植物")
	lines.append("\n居民收纳记录　·　由近至远")
	for i in range(row.archive.size()-1,-1,-1):
		var f = row.archive[i]
		lines.append("%s第 %d 天　%s · %s　%s %d 人"%[host.calendar.date(ceili(f.day/365.0)),1+(f.day-1)%365,
			names.get(f.owner,{}).get("name","无主地区"),host.map.observed.place_name(f.place),host.sim.local_state.species[f.species].name,f.count])
	text.clear()
	for i in lines.size():
		var heading = i==0 or lines[i].begins_with("\n") or lines[i]=="内界聚落"
		if heading: text.push_color(UI.MINT)
		text.add_text(lines[i]+"\n")
		if heading: text.pop()
	text.scroll_to_line(0)


func _locate():
	if not list.is_anything_selected(): return
	var id = list.get_item_metadata(list.get_selected_items()[0])
	if locations.has(id):
		hud.close()
		hud._locate_entity(locations[id])
	elif id.begins_with("realm/"): hud.notify("尚无居民收纳地点。")
	else: hud.notify("该实体已消亡。可先回看它仍存在的年份。")
