extends RefCounted
## 选卷与编纂年份沿用书架。并排保留首评与此后每次重心转变。
const Era = preload("res://game/history/compilation/era_reviews.gd")
const Outlook = Era.Outlook
var result = {}
var selected = -1


func _change(index,view):
	selected = result.eras[index].year
	view.show_tab(6)


func draw(box,view,review,entries):
	var lab = view.lab
	var reader = view.compilation
	var old = review.result
	var critic = review.critic
	var track = Outlook.build(critic.views.profile(old.country),reader.pages.slice(0,reader.index+1),
		entries,lab.demo_world.journal.branches)
	result = Era.compare(old,track,critic)
	lab.status.text = "历代史观　/　固定旧卷的原文和出处。只让本国经历改变史官的取舍。调上方年份看演变，点「看依据」查转变缘由。"
	if not result:
		lab.label(box,"本国缺少对应视角或连续封页，无法比较历代史观。",17,lab.MUTED,true)
		return
	lab.label(box,"《%s史》　%s"%[result.name,old.topic.text],16,lab.INK,true)
	if review.evidence:
		_proof(box,view,old,critic)
		return
	for i in result.eras.size():
		var era = result.eras[i]
		var card = lab.panel(box,lab.TINT,12,6)
		card.add_theme_constant_override("separation",2)
		var row = lab.row(card,12)
		lab.label(row,"第%d年%s"%[era.year,"初评" if i==0 else ""],17,lab.TEAL)
		lab.label(row,era.verdict,18,lab.INK,true)
		lab.label(row,era.label,16,lab.TEAL)
		lab.label(card,era.text,17,lab.INK,true)
		lab.label(card,era.reason,15,lab.MUTED,true)
	if result.eras.size()==1:
		var hint = "首要立场尚未改变。" if result.as_of>old.year else "本卷刚刚成书。"
		lab.label(box,hint+"可调晚编纂年份，或选较早的印本。",16,lab.MUTED,true)


func _proof(box,view,old,critic):
	var lab = view.lab
	var track = result.track
	var bar = lab.row(box,10)
	var i = result.eras.find_custom(func(e):return e.year==selected)
	if i<0: i = result.eras.size()-1
	var era = result.eras[i]
	lab.pick(bar,result.eras.map(func(e):return "第%d年 · %s"%[e.year,e.label]),i,_change.bind(view),216)
	lab.label(bar,era.question,17,lab.TEAL,true)
	var state = track.years[era.year-track.first]
	lab.label(box,"各项以本国原权重起算，累加近%d年经历。同类每年只计一次。连续%d年领先原立场至少%d分才换。从%s起算。"%[
		track.window,track.threshold,track.margin,"建国" if track.first==0 else "第%d年"%track.first],16,lab.MUTED,true)
	var start = era.year if state.axis==state.previous else era.year-track.threshold+1
	for n in range(start,era.year+1):
		var scores = track.years[n-track.first].scores
		var labels = []
		for key in [state.previous,state.axis] if state.previous!=state.axis else [state.axis]:
			labels.append("%s　%d + %d = %d"%[critic.axes[key],track.base[key],scores[key]-track.base[key],scores[key]])
		lab.label(box,"第%d年　"%n+"　　".join(labels),16,lab.TEAL,true)
	lab.label(box,"旧卷所据　·　各代共用",16,lab.INK)
	var links = HFlowContainer.new()
	box.add_child(links)
	for id in old.topic.refs: view.compilation._link(links,id,view)
	lab.label(box,"影响立场的本国经历　·　只参与计分",16,lab.INK)
	var first = maxi(track.first,start-track.window+1)
	for year in range(era.year,first-1,-1):
		for note in track.samples[year-track.first].events:
			if not note.axis in [state.axis,state.previous]: continue
			var row = lab.row(box,8)
			for id in note.refs: view.compilation._link(row,id,view)
			var suffix = "（本年已淡出）" if year<=era.year-track.window else ""
			lab.label(row,"第%d年　%s　%s +%d%s"%[year,note.label,critic.axes[note.axis],note.points,suffix],16,lab.INK,true)
