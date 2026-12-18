extends SceneTree
const P = preload("res://simulation/tiles/laws/presets.gd")
const World = preload("res://simulation/tiles/laws/world.gd")
const Formula = preload("res://simulation/tiles/laws/formula.gd")
const Views = preload("res://simulation/tiles/laws/views.gd")


func _initialize():
	_formula()
	_composites()
	_examples()
	_competition()
	_invalid()
	_cycle()
	_conflicts()
	_reference()
	_calendar()
	_groups_and_views()
	print("TILE LAWS PASS")
	quit()


func _formula():
	var scope = {"A":{"水":8},"B":{"水":4}}
	var refs = {"A.水":1,"B.水":1}
	for pair in [["A.水 + B.水 * 2",16],["-(A.水 - 2) / B.水",-1.5],["2*-(-4)",8],["1--2",3],["min(9,max(abs(-A.水),floor(2.2)))+round(0.6)",9]]:
		assert(Formula.calc(Formula.compile(pair[0],refs),scope)==pair[1])
	for text in ["","()","3(","A.水 B.水","A.水分","A.水+","()", "pow(2,3)","4/ /5","self","A.水()","(2,3)","min(1)","min(,3)","max(3,)","floor(1,2)","round()","abs 1","min(1,2,3)","min((1,2))","neg"]:
		assert(not Formula.compile(text,refs))
	assert(Formula.rename("A.水 + B.水量","水","雾")=="A.雾 + B.水量")


func _composites():
	var p=P.empty()
	p.fields=[P.field("霜"),P.field("露"),P.field("晶"),P.field("用量").merged({"reset":true})]
	p.objects=[P.object("丘","地块",{"霜":5}),P.object("谷","地块",{"霜":5})]
	p.actions=[{"name":"解冻","effects":[P.effect("转化","A.霜","A.露","6").merged({"record":"用量"}),
		P.effect("转化","A.霜","A.晶","4",2)]}]
	p.rules=[P.rule("消耗新露","自身","地块","全部",[P.condition("A.用量",">","2")],[P.effect("减少","A.露","","2")]).merged({"phase":3}),
		P.rule("初融","自身","地块","全部",[],[P.invoke("解冻")]),
		P.rule("再融","自身","地块","全部",[],[P.invoke("解冻")]).merged({"phase":2})]
	var world=World.new()
	assert(not world.prepare(JSON.parse_string(JSON.stringify(p))))
	var first=world.step(world.start())
	for name in first.state:
		var data=first.state[name]
		assert(data["霜"]==0 and data["露"]==1 and data["晶"]==4 and data["用量"]==3)
	assert(world.step(first).state["谷"]["用量"]==0)
	p.rules.reverse()
	assert(not world.prepare(p) and world.step(world.start())==first)
	p.rules[-1].effects[0].amount="1/0"
	assert(not world.prepare(p))
	var start=world.start()
	assert(world.step(start).error and start==world.start())
	p.rules[-1].effects[0].amount="1"
	for invalid in [0,100,1.5,"2"]:
		p.rules[-1].phase=invalid
		assert(world.prepare(p))
	p.rules[-1].phase=3
	p.actions[0].effects=[P.invoke("解冻")]
	assert(world.prepare(p))
	p.actions[0].effects=[P.effect("增加","","B.晶","1")]
	assert(world.prepare(p))
	p.actions[0].effects=[P.effect("增加","","A.晶","1")]
	p.actions[0].name="新名"
	assert(world.prepare(p))
	p.actions[0].name="解冻"
	p.actions[0].effects=[{"op":"入渗","role":"A","amount":"1"}]
	assert(world.prepare(p))


func _examples():
	for input in [P.valley(),P.crystal()]:
		var direct = World.new()
		var other = World.new()
		var pack = JSON.parse_string(JSON.stringify(input))
		pack.rules.reverse()
		pack.objects.reverse()
		pack.links.reverse()
		assert(not direct.prepare(input) and not other.prepare(pack))
		var frame = direct.start()
		var replay = other.start()
		for tick in range(1,101):
			frame = direct.step(frame)
			replay = other.step(replay)
			assert(not frame.error and frame==replay)
			var s = frame.state
			if input.name=="山谷水循环":
				assert(is_equal_approx(s["雨云"]["水量"]+s["山林"]["水量"]+s["河谷"]["水量"],215.0))
				if tick==1:
					assert(s["河谷"]["植被"]==15 and frame.events.size()==6)
				if tick==2: assert(s["河谷"]["植被"]>15)
			else:
				var energy = 0.0
				for o in s.values(): energy += o.get("魔力",0)+10*o.get("晶石",0)
				assert(is_equal_approx(energy,195.0))


func _competition():
	var p = P.empty()
	p.fields = [P.field("沙","守恒量"),P.field("霜"),P.field("晶")]
	p.objects = [P.object("北风","风",{"沙":100}),P.object("原野","陆地"),P.object("岩洞","陆地")]
	p.links = [P.link("吹向","北风","原野"),P.link("吹向","北风","岩洞")]
	p.rules = [
		P.rule("输送","吹向","风","陆地",[],[P.effect("转移","A.沙","B.沙","80")]),
		P.rule("返还","吹向","风","陆地",[],[P.effect("转移","B.沙","A.沙","10")]),
		P.rule("积霜","自身","陆地","全部",[P.condition("A.沙",">","10")],[P.effect("增加","","A.霜","8")]),
		P.rule("结晶","自身","陆地","全部",[],[P.effect("转化","A.霜","A.晶","10",0.5),P.effect("减少","A.霜","","6")])]
	var model = World.new()
	assert(not model.prepare(p))
	var initial = model.start()
	var first = model.step(initial)
	assert(first.state["北风"]["沙"]==0 and first.state["岩洞"]["沙"]==50 and first.state["原野"]["沙"]==50)
	assert(first.state["岩洞"].get("霜",0)==0 and first.state["原野"].get("晶",0)==0)
	assert(initial.state["北风"]["沙"]==100 and initial==model.start())
	var second = model.step(first)
	assert(second.state["北风"]["沙"]==20 and second.state["岩洞"]["霜"]==8)
	var third = model.step(second)
	assert(third.state["岩洞"]["晶"]==2.5 and third.state["岩洞"]["霜"]==8)


func _invalid():
	var model = World.new()
	for bad in [null,[],{},{"format":"tile-laws-1"}]:
		assert(model.prepare(bad))
	for key in ["fields","rules","objects","links"]:
		var p = P.valley()
		p[key].append(p[key][0])
		assert(model.prepare(p))
		p[key] = [null]
		assert(model.prepare(p))
	var p = P.valley()
	p.rules[0].effects = [P.effect("增加","","A.水量","2")]
	assert(model.prepare(p))
	p.rules[0].effects = [P.effect("转移","A.水量","B.植被","2")]
	assert(model.prepare(p))
	p.rules[0].effects = [P.effect("转移","A.水量","B.水量","1 / (B.水量 - 60)")]
	assert(not model.prepare(p))
	var start = model.start()
	assert(model.step(start).error and start==model.start())
	p.rules[0].effects[0].amount = "B.不存在"
	assert(model.prepare(p))
	p = P.valley()
	p.objects[0].values["水量"] = -1
	assert(model.prepare(p))
	p = P.valley()
	p.links[0].to = "不存在"
	assert(model.prepare(p))


func _cycle():
	var pack = P.mist()
	var model = World.new()
	assert(not model.prepare(pack))
	var replay = World.new()
	pack.rules.reverse()
	pack.objects.reverse()
	assert(not replay.prepare(JSON.parse_string(JSON.stringify(pack))))
	var frame = model.start()
	var copy = replay.start()
	assert(frame.state.size()==1 and not frame.links)
	for t in range(1,101):
		var before = frame.duplicate(true)
		var next = model.step(frame)
		copy = replay.step(copy)
		assert(not next.error and next==copy and before==frame and model.step(before)==next)
		frame = next
		match t:
			1,7:
				assert(frame.state["晨雾"]["浓度"]==30 and frame.links.size()==1)
				assert(frame.events[0].op=="产生" and frame.events[1].op=="建立")
			4:
				assert(frame.state["晨雾"]["浓度"]==0 and not frame.links)
				assert(frame.state["溪谷"]["湿度"]==45)
			5:
				assert(not frame.state.has("晨雾") and not frame.links)
				assert(frame.events[0].op=="消亡")
	var empty = P.empty()
	empty.objects = [P.object("陆地","地块").merged({"start":false})]
	empty.rules = [P.rule("造地","世界","全部","全部",[],[{"op":"产生","target":"陆地"}],2)]
	assert(not model.prepare(empty))
	frame = model.step(model.start())
	assert(not frame.state and model.step(frame).state.has("陆地"))


func _conflicts():
	var p = P.empty()
	p.fields = [P.field("水","守恒量")]
	p.objects = [P.object("雨","云",{"水":50}),P.object("池","地")]
	var edge = P.link("覆盖","雨","池")
	p.links = [edge]
	var model = World.new()
	p.rules = [P.rule("雨歇","覆盖","云","地",[],[{"op":"消亡","role":"A"}])]
	assert(not model.prepare(p))
	var blocked = model.step(model.start())
	assert(blocked.state["雨"]["水"]==50 and blocked.links and blocked.events[0].reason)
	p.rules[0].effects.append(P.effect("转移","A.水","B.水","50"))
	assert(not model.prepare(p))
	var gone = model.step(model.start())
	assert(not gone.state.has("雨") and not gone.links and gone.state["池"]["水"]==50)
	p.rules.append(P.rule("再生","世界","全部","全部",[],[{"op":"产生","target":"雨"},{"op":"建立","edge":edge}]))
	assert(not model.prepare(p))
	gone = model.step(model.start())
	assert(not gone.state.has("雨") and not gone.links)
	var again = model.step(gone)
	assert(again.state["雨"].get("水",0)==0 and again.links.size()==1)
	p.rules[0].effects = [{"op":"断开","edge":null}]
	assert(not model.prepare(p))
	var apart = model.step(model.start())
	assert(not apart.links and apart.state.size()==2)
	p.rules[1] = P.rule("复连","覆盖","云","地",[P.condition("A.水",">","B.水")],[{"op":"建立","edge":null}])
	p.rules[1].unlinked = true
	assert(not model.prepare(p))
	assert(model.step(apart).links.size()==1)
	p.rules[1].effects = [{"op":"消亡","target":"不存在"}]
	assert(model.prepare(p))
	p.rules[1].effects = [{"op":"断开","edge":P.link("途经","雨","池")}]
	assert(model.prepare(p))


func _reference():
	var p = P.mist()
	var model = World.new()
	p.species.append(P.species("雾灵",{"湿度":90}))
	p.rules[0].reference = "雾灵"
	assert(not model.prepare(p))
	assert(not model.step(model.start()).state.has("晨雾"))
	p.species = []
	assert(model.prepare(p))
	var legacy = P.valley()
	legacy.erase("species")
	legacy.erase("time_unit")
	for key in ["groups","views","space","outputs"]: legacy.erase(key)
	for r in legacy.rules: r.erase("group")
	legacy.format = "tile-laws-1"
	assert(not model.prepare(legacy) and model.profiles.has("基线") and not legacy.has("species"))
	for pack in [P.valley(),P.empty(),P.crystal(),P.mist(),P.upgrade(legacy)]:
		assert(pack.species[0].name=="基线" and not model.prepare(pack))
	legacy.links[2].name = "世界"
	legacy.rules[2].via = "世界"
	assert(not model.prepare(legacy) and model.step(model.start()).events.size()==6)
	p = P.valley()
	p.rules[0].effects[0].dst = "R.水量"
	assert(model.prepare(p))
	p = P.mist()
	p.links[0].start = true
	assert(model.prepare(p))


func _calendar():
	var model = World.new()
	var pack = P.settlement()
	assert(not model.prepare(pack))
	var f = model.start()
	assert(f.time["累计月"]==0)
	for month in range(1,25):
		var previous = f.duplicate(true)
		f = model.step(f)
		assert(not f.error and f==model.step(previous))
		assert(f.time["累计月"]==month and f.time["月份"]==(month-1)%12+1)
		assert(f.time["年份"]==(1 if month<=12 else 2) and f.time["时间尺度"]==1)
		var events = f.events.map(func(e):return e.rule)
		for e in f.events: assert(e.time==f.time)
		assert(("按季用粮" in events)==(month%3==0))
		assert(("九月秋收" in events)==(month%12==9))
		assert(("年末增户" in events)==(month%12==0))
		if month==12:
			assert(f.state["河谷聚落"]["存粮"]==120 and f.state["河谷聚落"]["户数"]==21)
		if month==24: assert(f.state["河谷聚落"]["存粮"]==136 and f.state["河谷聚落"]["户数"]==22)
	pack.time_unit="年"
	assert(model.prepare(pack).contains("需要"))
	pack.time_unit="日"
	assert(model.prepare(pack))
	pack = P.empty()
	pack.fields = [P.field("年份")]
	pack.objects = [P.object("聚落","族群")]
	pack.rules = [P.rule("记录","自身","全部","全部",[P.condition("T.年份",">","0")],
		[P.effect("增加","","A.年份","T.时间尺度 + T.累计月")],12,"月")]
	assert(not model.prepare(pack))
	f = model.step(model.start())
	assert(f.state["聚落"]["年份"]==24 and f.events.size()==1 and f.time["时间尺度"]==12)
	assert(Formula.rename("T.年份 + A.年份","年份","年数")=="T.年份 + A.年数")
	pack.rules[0].effects[0].dst = "T.年份"
	assert(model.prepare(pack))
	pack.rules[0].effects[0].dst = "A.年份"
	pack.rules[0].unit="日"
	assert(model.prepare(pack))
	var legacy = P.valley()
	legacy.format = "tile-laws-2"
	legacy.erase("time_unit")
	for key in ["groups","views","space","outputs"]: legacy.erase(key)
	for r in legacy.rules:
		r.erase("unit")
		r.erase("group")
	assert(not model.prepare(legacy) and model.time_unit=="年" and not legacy.has("time_unit"))
	var modern = World.new()
	assert(not modern.prepare(P.valley()))
	f = model.start()
	var replay = modern.start()
	for i in 25:
		f = model.step(f)
		replay = modern.step(replay)
		assert(f.state==replay.state and f.links==replay.links and f.time==replay.time and f.events.size()==replay.events.size())


func _groups_and_views():
	var m = World.new()
	var p = P.valley()
	for pack in [p,P.crystal(),P.mist(),P.settlement(),P.empty()]:
		assert(not m.prepare(pack) and not Views.problem(pack))
		var frames = [m.start()]
		for i in 15: frames.append(m.step(frames.back()))
		var before = frames.duplicate(true)
		for v in pack.views:
			for i in [1,3,7,16]:
				assert(not Views.project(pack,v,frames.slice(0,i)).has("error"))
		assert(before==frames)
	assert(not m.prepare(p))
	var frames = [m.start()]
	for i in 15: frames.append(m.step(frames.back()))
	var l = Views.layer("公式","A.水量 - R.水量","湖蓝","气象")
	l.via = "覆盖"
	var values = Views.series(p,l,frames)
	assert(values.rows[0]=={"山林":85.0,"河谷":85.0})
	l.period = "较上期"
	values = Views.series(p,l,frames)
	assert(not values.rows[0] and is_equal_approx(values.rows[1]["山林"],-18.4))
	l.period = "近 12 期均值"
	var total = 0.0
	for i in range(4,16): total+=frames[i].state["雨云"]["水量"]-35
	assert(is_equal_approx(Views.series(p,l,frames).rows.back()["河谷"],total/12))
	l.value="1 / 0"
	assert(Views.series(p,l,frames).has("error"))
	var flow = Views.project(p,p.views[3],frames.slice(0,2))
	assert(flow.arrows.size()==4 and flow.arrows.all(func(a):return "水量" in a.label))
	p.groups.reverse()
	assert(not m.prepare(p) and m.step(m.start())==frames[1])
	p.groups[2].enabled=false
	assert(not m.prepare(p))
	var no_weather = m.step(m.start())
	assert(not Views.project(p,p.views[3],[no_weather]).arrows and p.rules[0].enabled)
	assert(no_weather.state["雨云"]["水量"]==120 and no_weather.events.size()==2)
	for group in p.groups: group.enabled=false
	assert(not m.prepare(p) and m.step(m.start()).state==m.start().state)
	p.groups.append(P.group("植被"))
	assert(m.prepare(p))
	p = P.valley()
	p.rules[0].group="遗失"
	assert(m.prepare(p))
	p = P.valley()
	p.views[0].layers[0].value="未定义"
	assert(Views.problem(p))
	p = P.valley()
	p.space={"山林":[479,2]}
	assert(Views.problem(p))
	p.space={"山林":[10,8],"河谷":[15,2]}
	assert(Views.problem(p))
	var legacy = P.valley()
	legacy.format="tile-laws-3"
	for key in ["groups","views","space","outputs"]: legacy.erase(key)
	for r in legacy.rules: r.erase("group")
	var upgraded = P.upgrade(legacy)
	assert(not m.prepare(upgraded) and not Views.problem(upgraded))
	assert(m.step(m.start()).state==frames[1].state and not legacy.has("views"))
	assert(upgraded.groups[0].name=="默认" and upgraded.views[0].layout=="关系网")
	legacy = P.valley()
	legacy.format="tile-laws-4"
	legacy.erase("outputs")
	upgraded = P.upgrade(legacy)
	assert(not m.prepare(upgraded) and upgraded.outputs=={})
	assert(upgraded.views==legacy.views and not legacy.has("outputs"))
