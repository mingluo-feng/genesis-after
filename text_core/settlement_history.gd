extends RefCounted
## 从本国封页重建「拓地与人手」底稿。各段只认事件，不依赖国家名、地图种子或样本库。
const C = preload("res://game/history/chronicle.gd")
var years = []
var claims = []
var posts = {}
var returns = []
var run = []
var pause = []
var facts = {}
var passages = []


func _collect(pages,cid,stop):
	var streak = []
	var previous_study = 0
	for n in range(stop+1):
		var y = {"n":n,"claims":[],"left":[],"born":0,"loss":0,"proof":[]}
		for e in pages[n][cid]:
			var d = e.data
			match e.kind:
				"founded","settlement":
					y.end = e
					y.pop = d.pop if n == 0 else d.after.pop
					y.land = d.land
				"expand":
					if not d.success: continue
					# 现有译笔按每地派一人写。其他规则下保留普通纪事。
					if d.before.pop-d.after.pop != 1: return false
					y.claims.append(e)
					claims.append(e)
					if posts.has(d.region): returns.append(e)
					else: posts[d.region] = {"arrivals":[],"withdrawals":[]}
					posts[d.region].arrivals.append(e)
				"retreat":
					if not posts.has(d.region): return false
					posts[d.region].withdrawals.append(e)
					y.left.append(e)
				"growth": y.born += d.born
				"explore":
					if d.before.pop == d.after.pop: continue
					y.loss += d.before.pop-d.after.pop
				"custom": return false
				_: continue
			y.proof.append(e.id)
		if not y.has("end"): return false
		years.append(y)
		if n == 0: continue
		if y.claims.size()==1 and not y.left and y.born==1 and y.pop==years[n-1].pop:
			streak.append(y)
			# 等长时避免开篇的首次外派在下一段再说一次。
			if streak.size()>run.size() or (streak.size()==run.size() and run.front().n==claims.front().round):
				run = streak
		else: streak = []
		if y.end.data.study > 0:
			if previous_study and n-previous_study-1 > pause.size():
				pause = years.slice(previous_study+1,n)
			previous_study = n
	return true


func _section(topic,title,body,anchors,first,last):
	var sources = []
	for n in range(first,last+1): sources.append_array(years[n].proof)
	var ids = anchors.map(func(e): return e.id)
	var item = {"topic":topic,"title":title,"text":body,"first":first,"year":last,
		"refs":ids,"sources":sources}
	passages.append({"text":body,"items":[item],"refs":ids,"sources":sources})


func _format(line):
	var fields = {}
	for key in facts:
		fields[key] = C.num(facts[key]) if facts[key] is float else facts[key]
	return line.format(fields)


func _opening():
	var first = claims.front()
	var n = first.round
	var home = years[0].end
	var loss = 0
	for y in years.slice(1,n+1): loss += y.loss
	facts.merge({"初地":home.data.region,"初人":home.data.pop,"初粮":home.data.food,"初矿":home.data.ore,
		"首地":first.data.region,"首年":n,"初损":loss,"首余":years[n].pop})
	var line = "{初地}最初只有{初人}人，存粮{初粮}，存矿{初矿}。最早归入辖下的是{首地}。第{首年}年取得这块地方时，派了1人过去。"
	if loss: line += "到那时，探路也已折损{初损}人。"
	line += "这年年底，{初地}在册的还有{首余}人。"
	_section("initial_post","首次外派",_format(line),[home,first,years[n].end],0,n)


func _balance():
	if run.size()<2: return
	var first = run.front().n
	var last = run.back().n
	var places = run.map(func(y): return y.claims.front().data.region)
	facts.merge({"连始":first,"连末":last,"连年":run.size(),"连地":"、".join(places),
		"连首":places.front(),"连尾":places.back(),"原辖":years[first-1].land,"今辖":years[last].land,"留人":years[last].pop})
	var line = "单看人口册，有一段时间几乎看不出辖地在变。第{连始}年到第{连末}年，{连地}相继归入辖下，原来的{原辖}处辖地增至{今辖}处。这{连年}年里，每年都派1人去新取得的地方，也恰好有1人出生。到了年底一核对，年年都是{留人}人。"
	_section("one_each","增地未增口",_format(line),run.map(func(y): return y.claims[0]),first-1,last)


func _research():
	if pause.size()<2: return
	var first = pause.front().n
	var last = pause.back().n
	var births = 0
	var sent = 0
	for y in pause:
		births += y.born
		sent += y.claims.size()
	facts.merge({"停始":first,"停末":last,"停年":pause.size(),"复研":last+1,
		"停前":years[first-1].pop,"停后":years[last].pop,"研时":years[last+1].pop,"期间新生":births,"期间外派":sent})
	var line = "除了向各地派人，{初地}还得分出人手做研究。这项工作时断时续，第{停始}年至第{停末}年，研究接连停了{停年}年。这期间，出生{期间新生}人，外派{期间外派}人。研究中断前，{初地}有{停前}人。第{复研}年研究恢复，年末在册{研时}人。"
	_section("resume","停研复续",_format(line),[years[first-1].end,years[first].end,years[last+1].end],first-1,last+1)


# 优先取一组方向相反的同年撤出与接管，否则只列一例。
func _swaps(place):
	var turns = []
	var pair = []
	var preferred = []
	var last = years[claims.back().round].claims.front().data.region
	for y in years:
		if y.left.size()!=1 or y.claims.size()!=1: continue
		var a = y.left.front().data.region
		var b = y.claims.front().data.region
		if a!=place and b!=place: continue
		var current = {"年":y.n,"离":a,"入":b}
		for x in turns:
			if x["离"]!=b or x["入"]!=a: continue
			# 中间已经换过一次的两地，不能当成一来一回。
			if posts[b].arrivals.any(func(e): return x["年"]<e.round and e.round<y.n): continue
			if posts[a].withdrawals.any(func(e): return x["年"]<e.round and e.round<y.n): continue
			pair = [x,current]
			if last==a or last==b: preferred = pair
		turns.append(current)
	if preferred: return preferred
	return pair if pair else turns.slice(-1)


func _frontier():
	if not returns:
		facts["换地"]=[]
		return
	var first = returns.front()
	var place = ""
	for name in posts:
		var other = posts[name]
		if other.arrivals.size()<2: continue
		if not place or other.withdrawals.size()>posts[place].withdrawals.size() or (
			other.withdrawals.size()==posts[place].withdrawals.size() and other.arrivals.size()>posts[place].arrivals.size()):
			place=name
	var gained = posts[place].arrivals
	var left = posts[place].withdrawals
	var swaps = _swaps(place)
	facts.merge({"初返年":first.round,"初返地":first.data.region,"边地":place,"换地":swaps,
		"初得":gained.front().round,"首撤":left.front().round,"首复":gained[1].round,
		"撤数":left.size(),"复数":gained.size()-1,"末得":gained.back().round,"末撤":left.back().round,
		"末在":gained.back().round>left.back().round})
	var line = "向外派人，有时是为了接管早先撤出的地方。第{初返年}年重新取得的{初返地}，是最早的一例。{年限}间，先后有{地数}个不同的地方归入辖下，实际却派出了{派出}人。多出的{复地}次，去的都是旧地。"
	_section("return_claim","重返旧地",_format(line),[posts[first.data.region].withdrawals.front(),first],0,facts["末年"])
	line = "其中，{边地}的归属几经变化。第{初得}年初次取得，第{首撤}年撤出，隔了%d年又重新接管。前后从这里撤出{撤数}次，收回{复数}次。"%(gained[1].round-left.front().round)
	for x in swaps: line += "第{年}年撤出{离}，同年取得{入}。".format(x)
	line += "最后一次收回是在第{末得}年，此后一直保有。" if facts["末在"] else "最后一次撤出是在第{末撤}年，到第{末年}年仍未收回。"
	var anchors = gained+left
	anchors.sort_custom(func(a,b): return a.round<b.round)
	_section("frontier","屡撤复归",_format(line),anchors,gained.front().round,facts["末年"])


func _single(v,pages,cid):
	var home = pages[0][cid][0]
	var size = v.stop-v.start+1
	var pop = v.closing.after.pop
	facts = {"起年":v.start,"止年":v.stop,"年数":size,"人数":pop,"初地":home.data.region,
		"辖地":v.closing.land,"原辖":v.opening.land,"今辖":v.closing.land}
	var topic = ""
	var line = ""
	var refs = []
	var sources = []
	if v.stop==0:
		topic = "创立"
		facts.merge({"地貌":home.data.terrain,"存粮":home.data.food,"存矿":home.data.ore})
		line = "{初地}地属{地貌}，立国时有{人数}人，存粮{存粮}，存矿{存矿}。"
		refs.append(home.id)
		sources.append(home.id)
	elif size>=2 and v.gains==size and v.born==size and not v.retreats and not v.famine and not v.scouting:
		var places = []
		for n in range(v.start,v.stop+1):
			var sent = 0
			var born = 0
			for e in pages[n][cid]:
				if e.kind=="custom": return false
				if e.kind=="expand" and e.data.success:
					places.append(e.data.region)
					refs.append(e.id)
					sent += e.data.before.pop-e.data.after.pop
				elif e.kind=="growth": born += e.data.born
				elif e.kind!="settlement": continue
				sources.append(e.id)
			if sent!=1 or born!=1 or places.size()!=n-v.start+1: return false
		topic = "增地未增口"
		facts["地名"] = places
		facts["沿途"] = "、".join(places.slice(0,-1))+"和"+places.back()
		line = "{年数}年间，先后取得{沿途}，辖地从{原辖}处增加到{今辖}处。每年都有1人出生，也有1人被派往新辖地，年末人数始终为{人数}人。"
	else: return false
	var item = {"topic":topic,"title":topic,"first":v.start,"year":v.stop,
		"refs":refs,"sources":sources,"text":_format(line)}
	v.merge({"title":topic,"form":"纪事","facts":facts,"text":item.text,"paragraphs":[item],
		"passages":[{"items":[item],"text":item.text,"refs":refs,"sources":sources}]})
	return true


func build(v,pages,cid):
	if v.start!=0 or v.stop==0: return _single(v,pages,cid)
	if v.famine or v.settlers<2 or v.closing.after.pop<=0: return false
	if not _collect(pages,cid,v.stop) or not claims: return false
	if run.size()<2 and pause.size()<2 and not returns: return false
	if years[claims.front().round].claims.size()!=1: return false
	var last = years[claims.back().round].claims.front()
	var withdrawn = years[last.round].left
	facts = {"末年":v.stop,"年限":C.year(v.stop),"终人":v.closing.after.pop,"终辖":v.closing.land,
		"净人":v.closing.after.pop-v.opening.after.pop,"新生":v.born,"折损":v.scouting,"派出":v.settlers,
		"撤次":v.retreats,"地数":posts.size(),"复地":returns.size(),"终地":"、".join(years[last.round].claims.map(func(e): return e.data.region)),
		"终派":last.round,"终返":last in returns,"终撤":"、".join(withdrawn.map(func(e): return e.data.region))}
	_opening()
	_balance()
	_research()
	_frontier()
	var line = "外派记录的最后一笔是第{终派}年派往{终地}"
	if withdrawn: line += "，同年撤出{终撤}"
	line += "。至第{末年}年，连同{初地}在内，共有{终辖}处辖地。{年限}间，{初地}共出生{新生}人，派出{派出}人，"
	if v.scouting: line += "探路折损{折损}人，"
	line += "在册人数由最初的{初人}人增至{终人}人。" if facts["净人"]>0 else ("在册人数由最初的{初人}人减至{终人}人。" if facts["净人"]<0 else "在册人数仍为{终人}人。")
	_section("total","户口合计",_format(line),[years[0].end,last,years.back().end],0,v.stop)
	v.title = "拓地与人手"
	v.form = "国史长篇"
	v.facts = facts
	v.passages = passages
	v.paragraphs = passages.map(func(p): return p.items[0])
	v.paragraphs.sort_custom(func(a,b): return a.year<b.year)
	v.text = "\n\n".join(passages.map(func(p): return p.text))
	return true