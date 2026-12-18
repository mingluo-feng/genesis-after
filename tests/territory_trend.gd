extends "res://tests/workshop.gd"


func _run():
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	var w = screen.Simulation.new()
	w.start_history_demo()
	for i in 60: w.step()
	var stamp = Records.fingerprint(w)
	screen._install(w)
	screen.cards["tuomatou"][0].pressed.emit()
	var chart = screen.trend
	assert(chart.is_visible_in_tree() and chart.focus=="tuomatou")
	await _shot("territory")
	for id in w.order:
		var samples = chart._samples(id,320)
		assert(samples.size()==61 and samples[-1].y==w.nations[id].land.size())
	assert(Records.fingerprint(w)==stamp)
	# 人工构造短暂峰值和低谷，验证窄图降采样及回看边界。
	var sample = {"history":[],"order":["A","B"],"cfg":w.cfg}
	for i in 700:
		var a = 19 if i<400 else 5
		if i==101: a=39
		if i==102: a=1
		if i==650: a=80
		sample.history.append({"nations":{"A":{"land":range(a)},"B":{"land":range(11)}}})
	var palette = {"A":Color("76d9cf"),"B":Color("f5d379")}
	chart.show_until(sample,600,"A",palette)
	var compressed = chart._samples("A",100)
	assert(compressed[0]==Vector2(0,19) and compressed[-1]==Vector2(600,5))
	assert(compressed.has(Vector2(101,39)) and compressed.has(Vector2(102,1)))
	var bounds = Rect2(4,29,100,66)
	var plot = chart._plot(bounds)
	assert(plot.peak==39 and plot.current==5)
	for points in plot.lines.values():
		for p in points: assert(bounds.grow(0.001).has_point(p))
	chart.show_until(sample,600,"B",palette)
	plot = chart._plot(bounds)
	assert(plot.peak==39 and plot.current==11)
	chart.show_until(sample,100,"A",palette)
	assert(chart._plot(bounds).peak==19)
	chart.show_until(w,0,"tuomatou",screen.map.palette)
	assert(not chart.visible)
	print("TERRITORY TREND PASS")
	quit()
