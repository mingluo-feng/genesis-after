extends RefCounted
## 只读编史。单个事件可以直接开篇，持续趋势在证据满足后追溯到起点。
## 不把国名、种子、特定年份或未来的结局当作判断条件。
const RUN = 5
const MIN_GAP = 4
const DECISIVE = 80
const TERRITORY = {"平原":"平原拓殖","山地":"进山开拓","森林":"林地扩张","水域":"向水域扩张"}


static func _mark(marks,event,weight,kind,title,reason,confirmed=-1):
	var year = event.round
	if marks.has(year) and marks[year].weight >= weight:
		return
	marks[year] = {"start":year,"weight":weight,"kind":kind,"title":title,"reason":reason,
		"anchor":event,"confirmed":year if confirmed < 0 else confirmed}


static func founding_entry(pages,cid,cutoff):
	for n in range(cutoff+1):
		for event in pages[n][cid]:
			if event.kind=="founded": return event
	return null


static func divide(pages,cid,cutoff):
	assert(cutoff >= 0 and cutoff < pages.size())
	var founding = founding_entry(pages,cid,cutoff)
	if not founding: return []
	var marks = {}
	_mark(marks,founding,120,"found","定都"+founding.data.terrain,"最初的都城建在%s%s。" % [founding.data.region,founding.data.terrain])
	var terrain = ""
	var streak = []
	var first_land = {}
	var growth = []
	var sustained = false
	var mining = false
	var farming_stalled = false
	var previous_hunger = false
	var research = []
	var idle = []
	var studying = false
	var paused = false
	var alive = true
	for n in range(founding.round+1,cutoff+1):
		var expansion = null
		var hunger = false
		for e in pages[n][cid]:
			var d = e.data
			match e.kind:
				"expand":
					if not d.success: continue
					if not expansion: expansion = e
					if terrain != d.terrain:
						streak.clear()
						terrain = d.terrain
					if streak.size() >= RUN: continue
					streak.append(e)
					if streak.size() == RUN and not first_land.has(terrain):
						first_land[terrain] = true
						_mark(marks,streak[0],60,"terrain",TERRITORY.get(terrain,"疆域扩张"),
							"从%s开始，接连纳入的 %d 个地区都是%s。" % [streak[0].data.region,RUN,terrain],n)
				"discovery":
					_mark(marks,e,90,"discovery","农业改良","农业改良达到 %d 级，次年起生效。" % d.after)
				"fall":
					_mark(marks,e,125,"fall","灭国","人口归零，故都%s及全部辖地失去归属。" % d.region)
					return _select(marks,n)
				"famine":
					hunger = true
					if not previous_hunger:
						_mark(marks,e,95,"famine","粮荒初起","这一年开始出现缺粮减员。")
					if d.after == 0:
						_mark(marks,e,115,"zero","粮尽人空","最后 %d 人因断粮而减员，年末人口归零。" % d.lost)
				"settlement":
					if d.after.pop == 0:
						if alive:
							_mark(marks,e,110,"zero","人口归零","年末已无在册人口。")
						alive = false
						continue
					if not alive:
						_mark(marks,e,105,"return","聚落重现","人口重新出现。")
						alive = true
					if d.mined > 0 and not mining:
						mining = true
						_mark(marks,e,45,"mine","开山采矿","本国首次从工业生产中获得矿产。")
					if not farming_stalled and d.get("field_share",d.shares[0]) == 100 and d.harvest == 0 and d.idle > 0:
						farming_stalled = true
						_mark(marks,e,85,"idle_farm","转耕无收","农业投入达到百分之百，当年却颗粒无收。")
					if d.study > 0:
						idle.clear()
						if research.size() >= RUN: continue
						research.append(e)
						if research.size() == RUN:
							if paused:
								_mark(marks,research[0],50,"resume","重启研究","自此连续 %d 年取得研究进展。" % RUN,n)
							studying = true
							paused = false
					else:
						research.clear()
						if idle.size() >= RUN: continue
						idle.append(e)
						if studying and idle.size() == RUN:
							_mark(marks,idle[0],50,"pause","研究中断","此前研究持续推进，此后连续 %d 年没有新增研究。" % RUN,n)
							studying = false
							paused = true
		previous_hunger = hunger
		if expansion == null:
			growth.clear()
		elif not sustained:
			growth.append(expansion)
			if growth.size() == RUN:
				sustained = true
				_mark(marks,growth[0],40,"frontier","连年拓土","从这一年起，首次连续 %d 年都有新领地入册。" % RUN,n)
	return _select(marks,cutoff)


static func _select(marks,cutoff):
	# 同年以最重要的事件命名。邻近的趋势合写，决定性转折不因相距过近被隐去。
	var candidates = marks.values()
	candidates.sort_custom(func(a,b): return a.weight > b.weight if a.weight != b.weight else a.start < b.start)
	var keep = {}
	for mark in candidates:
		var near = false
		if mark.weight < DECISIVE:
			for year in range(mark.start-MIN_GAP+1,mark.start+MIN_GAP):
				if keep.has(year) and (year != 0 or mark.start <= 1):
					near = true
					break
		if not near:
			keep[mark.start] = mark
	var starts = keep.keys()
	starts.sort()
	var chapters = []
	for i in starts.size():
		var mark = keep[starts[i]]
		mark.stop = starts[i+1]-1 if i+1 < starts.size() else cutoff
		chapters.append(mark)
	return chapters
