extends RefCounted
## 利维坦的国家口吻试验。地图与归属提供处境，对白是试写，不是当年的实录。
const Waters = preload("res://map/coastal_waters.gd")
const C = preload("res://game/history/chronicle.gd")


static func coastline(map):
	var sea = {}
	# 地区的 coast 标记也可能来自湖岸。沿用海区生成器从外海连通的岸线。
	for p in Waters._coast(map):
		for d in map.CARDINAL:
			var id = map.ids[p+d]
			if id: sea[map.regions[id].name] = true
	for place in map.land:
		if map.land[place]=="水域": sea[place] = true
	return sea


static func read(world,cid,first,last,annual):
	if cid not in world.races or not world.geography: return {}
	var pen = C.Editions.for_country(world.journal.pages,cid)
	if not pen or pen.skill!="victory_voice": return {}
	var map = world.geography
	if not map.frozen.has("waters") or last>=world.history.size(): return {}
	var sea = coastline(map)
	if not sea: return {}
	var frames = []
	for n in range(last+1):
		var land = world.history[n].nations[cid].land
		if not land: return {}
		frames.append({"year":n,"land":land.duplicate(),"coast":land.filter(func(t): return sea.has(t))})
	var scene = compose(frames,first,annual)
	if not scene: return {}
	scene.refs = []
	scene.evidence = []
	# 过去的年末辖地只供国家层判断持续时间，查证链接仍限本篇。
	for n in [0,scene.year-1,scene.year]:
		if n<0 or frames[n] in scene.evidence: continue
		scene.evidence.append(frames[n])
		if n<first: continue
		for e in world.journal.pages[n][cid]:
			if e.kind in ["founded","settlement","retreat"] or (e.kind=="expand" and e.data.success):
				scene.refs.append(e.id)
	return scene


static func compose(frames,first,annual):
	var last = frames.size()-1
	var home = frames[0].land.front()
	var reached = not frames[0].coast.is_empty()
	var inland_since = -1 if reached else 0
	var transition = {}
	for n in range(1,last+1):
		var here = frames[n]
		if here.coast and inland_since>=0:
			if n>=first:
				transition = _arrival(here,frames[n-1],reached,annual)
			reached = true
			inland_since = -1
		elif not here.coast and inland_since<0:
			inland_since = n
			transition = {}
	if inland_since>=0:
		return _inland(frames.back(),home,inland_since,annual,first,frames[maxi(0,last-1)].land)
	return transition


static func _arrival(here,prior,again,annual):
	var place = here.coast.front()
	var title = "重回海岸" if again else "初抵海岸"
	var fact = "立约%s，%s临海，联邦%s。" % [C.year(here.year),place,"重新拥有海岸" if again else "首次拥有海岸"]
	var text
	if again and not annual:
		text = "立约%s，联邦在%s重回海岸。海图院把旧图重新铺开，那一页一直没舍得扔。"%[C.year(here.year),place]
	elif again:
		text = "海图院　%s外面是海。\n总统府　旧海图还能用吗？\n海图院　一直没舍得扔。"%place
	elif annual:
		var wait = C.year(here.year) if here.year>1 else "整整一年"
		text = "海图院　%s外面是海。%s外面是海。\n总统府　同一句话，你们写了两遍。\n海图院　等了%s。两遍都请照登。"%[place,place,wait]
	else:
		text = "立约%s，联邦的海图上终于有了海岸。上年所辖%d地，无一临海。海图院送来的第一句话是“%s外面是海”。第二句，还是“%s外面是海”。"%[C.year(here.year),prior.land.size(),place,place]
	return {"year":here.year,"title":title,"fact":fact,"text":text}


static func _inland(here,home,since,annual,first,previous):
	var n = here.year
	var count = here.land.size()
	var title = "再度内陆" if since else "无海的联邦"
	var fact = "立约%s末，联邦所辖 %d 地，均不临海。"%[C.year(n),count] if n else "联邦定都%s，唯一的辖地不临海。"%home
	var text
	var ports = here.land.filter(func(t): return t.ends_with("港"))
	if not annual:
		if since:
			var start = "立约%s，联邦失去了最后一段海岸。"%C.year(since) if since>=first else "这段时期，联邦始终未能重回海岸。"
			text = start+"海图院把旧图收好，封面上仍写着“海上联邦”。"
		elif n==0:
			text = "联邦在%s立约。海图院有了驻地，海岸却还在国界之外。"%home
		else:
			text = "自%s立约至今，联邦已有%d处辖地，未有一处临海。每逢修订国图，最难落笔的总是图名里的那个“海”字。"%[home,count]
	elif since==n and n>0:
		text = "总统府　新版海图上，海岸线怎么没了？\n海图院　国界退回去了。海还在原处。"
	elif n==0:
		text = "总统府　联邦今日在%s成立。请向各港通报。\n海图院　阁下，公报写好了，寄到哪里？"%home
	elif not since and n%10==0:
		text = "总统府　立约%s了。海图院有什么愿望？\n海图院　让我们这一代人见一次海吧。一次就好。"%C.year(n)
	elif ports and (ports.back() not in previous or n%2==1):
		text = "总统府　我们不是已经有%s了吗？\n海图院　有了。“港”字在地名里，海还在国界外。"%ports.back()
	elif here.land==previous:
		text = "总统府　今年的海图怎么交得这样早？\n海图院　把去年的年份改了。最盼着能改的地方，还是没动。"
	elif n%5==0:
		text = "总统府　这次总该给海图院添点什么了。\n海图院　添一张纸吧。%d处辖地都画满了，海还没地方画。"%count
	elif n%3==0:
		text = "海图院　请准我们把院名里的“海”字留下。\n总统府　谁说要改了？\n海图院　我们自己，年年都得劝自己一回。"
	elif n%2==0:
		text = "总统府　海图院今年最想要什么？\n海图院　一小截海岸。够把船头朝外放就行。"
	else:
		text = "总统府　海上联邦的疆界画好了吗？\n海图院　画好了。最费事的是把海字写在陆地正中。"
	return {"year":n,"title":title,"fact":fact,"text":text}
