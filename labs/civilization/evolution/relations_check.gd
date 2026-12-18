extends SceneTree
const Relations = preload("res://simulation/evolution/relations.gd")
const COUNTRY = ["country","a"]
const SITE = ["site","a"]
const STORE = ["store","仓 → 一 · 北"]
const CONTACT = ["联络",COUNTRY,SITE]
const REVERSE = ["联络",SITE,COUNTRY]
const ACCESS = ["领用",COUNTRY,STORE]


func _draft():
	return {"format":Relations.FORMAT,"objects":[
		{"kind":"country","id":"a"},{"kind":"site","id":"a","start":false},
		{"kind":"store","id":STORE[1],"conserved":["水","粮"]}],
		"links":[{"name":"联络","from":COUNTRY,"to":SITE,"start":false},
			{"name":"联络","from":SITE,"to":COUNTRY,"start":false},
			{"name":"领用","from":COUNTRY,"to":STORE}]}


func _request(op,target,source="令"):
	return {"op":op,"target":target,"source":source}


func _initialize():
	var pack = _draft()
	var before = pack.duplicate(true)
	var plan = Relations.prepare(pack)
	assert(plan.ok,str(plan.get("error","")))
	var initial = plan.initial.duplicate(true)
	assert(plan.registry.site.a)
	assert(Relations.registry(initial)=={"country":{"a":true},"store":{STORE[1]:true}})
	assert(_order(plan))
	assert(_conflicts(plan))
	assert(_conservation(plan))
	assert(_invalid(plan))
	assert(initial==plan.initial and before==pack)
	print("RELATIONS PASS")
	quit()


func _order(plan):
	var requests = [_request("建立",CONTACT,"甲"),_request("产生",SITE),_request("建立",CONTACT,"乙"),
		_request("建立",CONTACT,"甲")]
	var first = Relations.step(plan,plan.initial,requests)
	assert(first.ok and first.frame.tick==1 and first.events.size()==2)
	assert(CONTACT in first.frame.links and REVERSE not in first.frame.links)
	assert(first.events[1].sources.size()==2 and first.events[1].actual==1)
	assert(Relations.registry(first.frame).site.a)
	var draft = _draft()
	draft.objects.reverse()
	draft.links.reverse()
	var alternate = Relations.prepare(JSON.parse_string(JSON.stringify(draft)))
	requests.reverse()
	assert(first==Relations.step(alternate,alternate.initial,requests))
	var replay = JSON.parse_string(JSON.stringify(first.frame))
	var next = [_request("断开",CONTACT),_request("建立",REVERSE)]
	var a = Relations.step(plan,first.frame,next)
	var b = Relations.step(alternate,replay,next)
	assert(a.ok and a==b and REVERSE in a.frame.links and CONTACT not in a.frame.links)
	assert(first.frame.tick==1 and CONTACT in first.frame.links and REVERSE not in first.frame.links)
	var noop = Relations.step(plan,first.frame,requests)
	assert(noop.ok and noop.events.size()==2)
	for e in noop.events: assert(e.actual==0 and e.reason=="原状已满足")
	first.events[1].target[1].clear()
	assert(CONTACT in first.frame.links and CONTACT[1]==["country","a"])
	return true


func _conflicts(plan):
	var absent = Relations.step(plan,plan.initial,[_request("建立",CONTACT)])
	assert(absent.ok and absent.events[0].actual==0 and absent.events[0].reason=="端点尚不存在")
	var first = Relations.step(plan,plan.initial,[_request("产生",SITE),_request("建立",CONTACT),_request("建立",REVERSE)])
	var both = [_request("建立",CONTACT),_request("断开",CONTACT)]
	var closed = Relations.step(plan,first.frame,both)
	assert(closed.ok and closed.events.size()==2 and CONTACT not in closed.frame.links and REVERSE in closed.frame.links)
	assert(closed.events[1].actual==0 and closed.events[1].reason=="同一期断开优先")
	var gone = Relations.step(plan,first.frame,[_request("产生",SITE),_request("消亡",SITE,"撤站")])
	assert(gone.ok and gone.frame.links==[ACCESS] and SITE not in gone.frame.objects)
	assert(gone.events[1].reason=="同一期消亡优先" and gone.events.size()==4)
	for e in gone.events.slice(2):
		assert(e.implicit and e.sources==["撤站"] and e.actual==1 and e.op=="断开")
	var lost = Relations.step(plan,first.frame,[_request("消亡",COUNTRY,"撤国"),_request("消亡",SITE,"撤站")])
	assert(lost.ok and not lost.frame.links and lost.events.size()==5)
	for e in lost.events.slice(2):
		assert(e.implicit and e.sources.size()==(1 if e.target==ACCESS else 2))
	return true


func _conservation(plan):
	var requests = [_request("消亡",STORE),_request("产生",SITE)]
	var balances = {"store":{STORE[1]:{"水":0.5,"粮":0}}}
	var blocked = Relations.step(plan,plan.initial,requests,balances)
	assert(blocked.ok and blocked.events[0].actual==0 and "水" in blocked.events[0].reason)
	assert(ACCESS in blocked.frame.links and STORE in blocked.frame.objects and SITE in blocked.frame.objects)
	assert(balances.store[STORE[1]]["水"]==0.5)
	balances.store[STORE[1]]["水"] = 0
	var done = Relations.step(plan,plan.initial,requests,balances)
	assert(done.ok and done.frame.links.is_empty() and STORE not in done.frame.objects)
	assert(done.events[2].target==ACCESS and done.events[2].implicit)
	for bad in [{}, {"水":0}, {"水":-1,"粮":0}, {"水":NAN,"粮":0}, {"水":0,"粮":false}]:
		var result = Relations.step(plan,plan.initial,requests,{"store":{STORE[1]:bad}})
		assert(not result.ok and result.frame==plan.initial and result.events.is_empty())
	return true


func _invalid(plan):
	assert(not Relations.step({},plan.initial,[]).ok)
	assert(not Relations.step(Relations.prepare({}),plan.initial,[]).ok)
	assert(not Relations.step({"ok":true},plan.initial,[]).ok)
	var bad = _draft()
	bad.links[0].start = true
	assert(not Relations.prepare(bad).ok)
	bad = _draft()
	bad.objects.append(bad.objects[0])
	assert(not Relations.prepare(bad).ok)
	bad = _draft()
	bad.links.append(bad.links[0])
	assert(not Relations.prepare(bad).ok)
	bad = _draft()
	bad.links[0].to = COUNTRY
	assert(not Relations.prepare(bad).ok)
	var broken = plan.initial.duplicate(true)
	broken.links.append(CONTACT)
	assert(not Relations.step(plan,broken,[]).ok)
	for r in [_request("产生",["site","b"]),_request("产生",["site",null]),_request("冒名",SITE),
			_request("建立",["未知",COUNTRY,SITE]),_request("断开",REVERSE,""),_request("产生",null)]:
		var result = Relations.step(plan,plan.initial,[_request("产生",SITE),r])
		assert(not result.ok and result.frame==plan.initial and result.events.is_empty())
		result.frame.links.clear()
		assert(plan.initial.links==[ACCESS])
	return true
