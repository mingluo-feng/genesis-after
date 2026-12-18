extends SceneTree
const A = preload("res://simulation/genesis/attributes.gd")
const Formula = preload("res://simulation/genesis/formula.gd")
var checks = 0
var failures = 0

func check(ok,label):
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _init():
	print(OS.get_user_data_dir())
	attributes()
	settlement()
	kernel()
	traits()
	spatial()
	action_order()
	formula_checks()
	inherited_location()
	skipped_write()
	print("GENESIS ",checks," checks, failures ",failures)
	quit(int(failures>0))

func attributes():
	var defs = {}
	var d = {"name":"魔力","type":"int","base":100}
	var id = A.define(defs,d)
	var holder = {}
	for i in 59: A.define(defs,d)
	check(defs.size()==60 and A.valid_id(id),"60 种魔力")
	d.unit = "点"
	check(A.define(defs,d,id)==id,"显示信息")
	d.name = "灵气"
	var changed = A.define(defs,d,id)
	d.name = "魔力"
	check(A.define(defs,d,changed)!=id and defs[id].name=="魔力","改名改回")
	check(A.peek(defs,holder,id)==100 and holder.is_empty(),"只读")
	for n in [90,80]:
		var v = A.read(defs,holder,id)
		holder.values[id] = v-10
		check(A.read(defs,holder,id)==n,"按需初始化")
	A.erase_value(holder,id)
	check(A.read(defs,holder,id)==null and not holder.values.has(id),"移除")
	for row in [["int",0],["real",0.25],["bool",false],["text",""],[["水","冰"],"冰"]]:
		check(A.accepts(row[0],row[1]) and not A.accepts(row[0],{}),"五类")
	var f = Formula.new()
	var either = ["or",[">",null,10],[">",null,10]]
	for test in [[["-",null,10],-10],[["+",["*",20,0.5],["*",null,0.2]],10],
			[["*",["+",20,null],50],1000],[["*",20,["+",null,null]],null],
			[["avg",10,null,20],15],[["and",either,[">",50,30]],true],[either,null],
			[["not",null],null],[["min",null,null],null],[["concat","甲","乙"],"甲乙"]]:
		check(f.evaluate(test[0])==test[1] and not f.error,str(test))
	var x = null
	for n in [10,20]:
		x = f.evaluate(["+",x,10])
		check(x==n,"每年魔力")
	f.evaluate(["/",null,0])
	check(f.error!="","除零")

const Settlement = preload("res://simulation/genesis/settlement.gd")

func settle(initial,ops,reverse=false):
	var defs = {}
	for key in initial: defs[key] = {"type":"int","base":initial[key]}
	var objects = {"h":{}}
	var requests = []
	for i in ops.size():
		var row = ops[i]
		requests.append({"key":str(i),"target":"h","attr":row[0],"op":row[1],"amount":row[2],
			"group":row[4] if row.size()>4 else "forge","mode":row[3] if row.size()>3 else "independent"})
	if reverse: requests.reverse()
	var s = Settlement.new()
	check(s.commit(defs,objects,requests,"seed")=="","结算")
	return [objects.h.values,s.trace.map(func(r):return r.actual)]

func settlement():
	for row in [[[["m","set",500],["m","set",500]],500],
			[[["m","set",500],["m","set",300],["m","add",20],["m","mul",2]],240],
			[[["m","add",10],["m","add",-20],["m","mul",2]],180],
			[[["m","add",10],["m","add",-20],["m","add",100]],190]]:
		check(settle({"m":100},row[0])[0].m==row[1],"阶段算例")
	var claims = [["m","consume",60],["m","consume",40],["m","add",-50]]
	check(settle({"m":100},claims)[1]==[30,20,-50],"衰减再竞争")
	var large = settle({"m":9007199254740991},[["m","consume",9007199254740991],["m","consume",9007199254740990]])
	check(large[1]==[4503599627370496,4503599627370495] and large[0].m==0,"大整数按精确余数分配")
	var awkward = settle({"m":29,"n":200},[["m","consume",100,"ratio"],["n","consume",200,"ratio"]])
	check(awkward[1]==[29,58],"整数比例避免 29% 向下误差")
	var equal = [["m","consume",10],["m","consume",10],["m","consume",10]]
	var result = settle({"m":10},equal)
	check(result==settle({"m":10},equal,true),"换序")
	result[1].sort()
	check(result[1]==[3,3,4],"最大余数")
	check(settle({"m":null},equal)==[{"m":null},[0,0,0]],"无库存")
	for row in [["independent",[10,2,20]],["ratio",[4,2,8]],["full",[0,0,0]]]:
		var req = [["i","consume",10,row[0]],["w","consume",5,row[0]],["m","consume",20,row[0]]]
		check(settle({"i":10,"w":2,"m":20},req)[1]==row[1],"锻造")
		req.append(["i","consume",10])
		var totals = settle({"i":10,"w":2,"m":20},req)[1]
		check(totals[0]+totals[3]==10,"再分配")

const K = preload("res://simulation/genesis/kernel.gd")

func add_rule(p,h,rule):
	var rid = A.uuid()
	p.rules[rid] = rule
	h.get_or_add("rules",[]).append(rid)
	return rid

func kernel():
	var p = K.Pack.blank()
	var m = A.define(p.defs,{"name":"魔力","type":"int","base":null})
	var h = {"kind":"world"}
	p.objects["w"] = h
	var gain = {"op":"add","attr":m,"expr":10}
	var rid = add_rule(p,h,{"actions":[gain]})
	add_rule(p,h,{"when":[">",["read",m],100],"actions":[gain],"otherwise":[{"op":"add","attr":m,"expr":1}]})
	var ta = A.uuid()
	var tb = A.uuid()
	p.traits[ta] = {"rules":[rid],"attrs":[m]}
	p.traits[tb] = {"rules":[rid]}
	h.traits = [ta,tb]
	var k = K.new()
	check(k.start(p,"seed")=="" and k.peek("w",m)==null and not k.objects.w.values,"未初始化")
	check(k.advance(1)=="" and k.peek("w",m)==10,"无条件跳过否则，去重")
	check(k.change("w",ta,true)=="该对象已拥有此特性","重复装配")
	check(k.change("w",tb,false)=="" and k.change("w",ta,false)=="" and k.peek("w",m)==10,"保留库存")
	k.advance(1)
	check(k.peek("w",m)==21,"继续执行")
	h.rules.reverse()
	var fork = K.new()
	fork.start(p,"seed")
	fork.advance(2)
	check(fork.peek("w",m)==21,"换序读快照")
	p.rules[rid].enabled = false
	fork.start(p,"seed")
	fork.advance(2)
	check(fork.peek("w",m)==null,"停用")
	var alias = A.uuid()
	var test = {"select":{"order":m},"when":["==",["read",m],m],"actions":[{"op":"set","attr":m,"expr":m}]}
	K.Pack.replace_rule_attribute(test,m,alias)
	check(test.when[1][1]==alias and test.when[2]==m and test.actions[0].attr==alias and test.actions[0].expr==m and test.select.order==alias,"只替换指定的类型引用")
	var imported = K.Pack.merge_pack(K.Pack.blank(),p)
	check(not imported.error and imported.pack.defs.has(m),"补齐定义")
	p.defs[m].base = 1
	check(K.Pack.merge_pack(imported.pack,p).error!="" and imported.pack.defs[m].base==null,"拒绝冲突")
	p = K.Pack.blank()
	p.units = {"hour":1,"day":24,"month":720,"year":8640}
	h = {"kind":"world"}
	p.objects["w"] = h
	var ids = []
	for u in p.units:
		var id = A.define(p.defs,{"name":u,"type":"int","base":0})
		ids.append(id)
		add_rule(p,h,{"unit":u,"actions":[{"op":"add","attr":id,"expr":1}]})
	check(k.start(p,"seed")=="" and not k.advance(8640),"日历")
	check(ids.map(func(id):return k.peek("w",id))==[8640,360,12,1],"小时交错")
	fork.start(p,"seed")
	for i in 12: fork.advance(720)
	check(k.snapshot()==fork.snapshot(),"分段推进")
	p = K.Pack.blank()
	p.defs[m] = {"name":"魔力","type":"int","base":100}
	h = {"kind":"entity"}
	p.objects = {"ring":h,"world":{"kind":"world"},"edge":{"kind":"relation","from":"ring","to":"world","edge":"owner"}}
	p.templates["child"] = {"kind":"entity"}
	add_rule(p,h,{"actions":[gain,{"op":"die"},{"op":"create","template":"child"}]})
	add_rule(p,h,{"on":"death","select":{"id":"world"},"actions":[{"op":"set","attr":m,"expr":["read",m,"self"]}]})
	add_rule(p,p.templates.child,{"actions":[gain]})
	check(not k.start(p,"seed") and not k.advance(1),"生灭")
	check(k.objects.size()==2 and not k.objects.has("edge") and k.peek("world",m)==110,"端点消亡与遗产")
	check(k.trace.size()==4 and not k.advance(1) and k.trace.size()==1,"子代不补跑")
	p = K.Pack.blank()
	p.defs[m] = {"name":"魔力","type":"int","base":100}
	h = {"kind":"world"}
	p.objects = {"w":h}
	for n in 5: p.objects[str(n)] = {"kind":"species","initial":{m:n}}
	var selector = {"path":["location","near","residents"],"kind":"species","order":m,"limit":3}
	add_rule(p,h,{"select":selector,"actions":[{"op":"consume","id":"take","attr":m,"expr":50,"to":"self"}]})
	add_rule(p,h,{"stage":2,"select":selector,"actions":[{"op":"add","attr":m,"expr":["actual","take"]}]})
	check(not k.start(p,"seed"),"树初始化")
	k.links = {"w":{"location":["a"]},"a":{"near":["b"]},"b":{"residents":["4","0","1","2","3"]}}
	check(not k.advance(1),"世界树")
	check(k.peek("w",m)==0 and k.peek("3",m)==3 and k.peek("0",m)+k.peek("1",m)+k.peek("2",m)==103,"按实耗入账")


func traits():
	var p = K.Pack.blank()
	var m = A.define(p.defs,{"name":"魔力","type":"int","base":100})
	var t = A.uuid()
	var h = {"kind":"world","traits":[t]}
	p.objects["w"] = h
	var f = {"attrs":[m]}
	p.traits[t] = f
	add_rule(p,f,{"on":"attach","actions":[{"op":"add","attr":m,"expr":10}]})
	add_rule(p,f,{"actions":[{"op":"consume","attr":m,"expr":20}]})
	var k = K.new()
	check(not k.start(p,"seed") and k.peek("w",m)==110,"装配触发一次")
	k.advance(1)
	check(k.peek("w",m)==90,"首次实耗")
	k.change("w",t,false)
	k.advance(1)
	check(k.peek("w",m)==90,"最后来源卸载")
	k.change("w",t,true)
	check(k.peek("w",m)==100,"重新装配不重置")
	var changed = p.duplicate(true)
	changed.defs[m].type = "bool"
	check(K.Pack.problem(changed)!="","非法类型")
	for item in [["bool",false,true],["text","","新"],[["冰","水"],"冰","水"]]:
		var id = A.define(p.defs,{"name":"状态","type":item[0],"base":item[1]})
		add_rule(p,h,{"actions":[{"op":"set","attr":id,"expr":item[2]}]})
		check(not k.start(p,"seed") and not k.advance(1) and k.peek("w",id)==item[2],"非数值赋值")
		add_rule(p,h,{"actions":[{"op":"set","attr":id,"expr":item[1]}]})
		check(not k.start(p,"seed") and not k.advance(1) and k.peek("w",id)==item[1],"非数值冲突")
	var full = [["m","consume",10,"full","a"],["m","consume",10,"full","b"]]
	var first = settle({"m":10},full)
	check(first==settle({"m":10},full,true) and first[0].m==0 and first[1].has(10),"全额换序")


func spatial():
	var p = K.Pack.blank()
	var m = A.define(p.defs,{"name":"库存","type":"int","base":10})
	var h = {"kind":"entity"}
	p.objects = {"tree":h,"a":{"kind":"tile"},"b":{"kind":"tile"},"c":{"kind":"tile"},"elf":{"kind":"species"}}
	var r = add_rule(p,h,{"select":{"kind":"tile","order":"random","path":["*"],"limit":1},"actions":[{"op":"consume","attr":m,"expr":9,"id":"take"}]})
	add_rule(p,h,{"stage":2,"select":{"receipt":[r,"take"]},"actions":[{"op":"add","attr":m,"expr":["actual",r,"take"],"to":"self"}]})
	var k = K.new()
	check(not k.start(p,"同种子"),"实耗选取")
	k.links = {"tree":{"location":["a"]},"a":{"near":["b"]},"b":{"near":["c"],"residents":["elf"]}}
	check(k.select_targets("tree",{"path":["location","near","residents"],"distance":1,"order":"nearest"},"s")==["elf"],"按位置筛选邻区居民")
	check(k.select_targets("tree",{"path":["*"],"kind":"tile","order":"nearest","limit":2},"s")==["a","b"],"实体最近两区")
	check(not k.advance(1) and k.peek("tree",m)==19 and k.trace.size()==2 and k.trace[0].selected==k.trace[1].selected,"随机选取消耗后沿用目标")
	p.units = {"year":8640,"时":1}
	p.rules[r].unit = "时"
	var joined = K.Pack.merge_pack(JSON.parse_string(JSON.stringify(K.Pack.blank())),p)
	check(not joined.error and joined.pack.units.year==8640,"跨世界时间换算")
	check(not K.Pack.merge_pack(joined.pack,JSON.parse_string(JSON.stringify(p))).error,"跨 JSON 复用")

func action_order():
	var p = K.Pack.blank()
	var t = A.uuid()
	p.traits[t] = {}
	p.templates["tree"] = {"kind":"entity"}
	p.objects["w"] = {"kind":"world"}
	var steps = [{"op":"attach","trait":t},{"op":"detach","trait":t},{"op":"create","template":"tree"},{"op":"create","template":"tree"}]
	add_rule(p,p.objects.w,{"actions":steps})
	var first = K.new()
	var other = K.new()
	check(not first.start(p,"同刻") and not first.advance(1) and first.objects.size()==3 and first.objects.w.traits==[t],"装卸共读阶段初态")
	steps.reverse()
	check(not other.start(p,"同刻") and not other.advance(1) and first.snapshot()==other.snapshot() and first.trace==other.trace,"匿名动作换序保留子代和凭据")
	check(not first.advance(1) and not other.advance(1) and first.snapshot()==other.snapshot() and not first.objects.w.traits,"同阶段卸载不重复装配")


func formula_checks():
	var p = K.Pack.blank()
	var m = A.define(p.defs,{"name":"魔力","type":"int","base":20})
	var h = {"kind":"world"}
	p.objects["w"] = h
	var one = add_rule(p,h,{"actions":[{"op":"consume","id":"a","attr":m,"expr":4}]})
	var two = add_rule(p,h,{"stage":2,"actions":[{"op":"consume","id":"b","attr":m,"expr":3}]})
	var r = {"stage":2,"actions":[{"op":"add","attr":m,"expr":["sum",["actual",one,"a"],["*",2,["actual",two,"b"]]]}]}
	add_rule(p,h,r)
	check(K.Pack.problem(p).contains("晚于"),"检查嵌套中的第二笔实耗")
	r.stage = 3
	r.when = ["and",["read",m],true]
	check(K.Pack.problem(p).contains("布尔"),"嵌套条件类型")
	r.when = [">",["actual","b"],0]
	var k = K.new()
	check(not k.start(p,"例") and not k.advance(1) and k.peek("w",m)==23,"两阶段实耗嵌套")
	r.select = {"where":["==",["fact","owner"],0]}
	check(K.Pack.problem(p).contains("文本"),"筛选条件两侧类型")


func inherited_location():
	var p = K.Pack.blank()
	var m = A.define(p.defs,{"name":"遗产","type":"int","base":0})
	p.objects = {"land":{"kind":"tile"},"seed":{"kind":"entity","initial":{m:15}},
		"on":{"kind":"relation","from":"seed","to":"land","edge":"location"}}
	add_rule(p,p.objects.seed,{"actions":[{"op":"die"}]})
	add_rule(p,p.objects.seed,{"on":"death","select":{"path":["location"]},"actions":[{"op":"add","attr":m,"expr":["read",m,"self"]}]})
	add_rule(p,p.objects.on,{"on":"death","select":{"path":["to"]},"actions":[{"op":"add","attr":m,"expr":2}]})
	var k = K.new()
	check(not k.start(p,"遗产") and not k.advance(1) and k.objects.keys()==["land"] and k.peek("land",m)==17,"消亡时保留最后的所在地和关系端点")


func skipped_write():
	var p = K.Pack.blank()
	var m = A.define(p.defs,{"name":"未用库存","type":"int","base":100})
	var t = A.define(p.defs,{"name":"温度","type":"int","base":null})
	p.objects["world"] = {"kind":"world"}
	add_rule(p,p.objects.world,{"actions":[{"op":"consume","attr":m,"expr":["*",2,["read",t]]}]})
	var k = K.new()
	check(not k.start(p,"无") and not k.advance(1) and k.objects.world.values.keys()==[t] and k.peek("world",m)==100,"跳过的操作不初始化写入目标")
