extends "res://tests/decision_scale.gd"
## 单独核对实际挂载的世界规律。分片共用同一套编号，分别读取自身年度状态。


func _initialize():
	for n in [100,300]:
		var rules = _rules(n*10)
		rules.objects["world"] = {"kind":"world","rules":rules.rules.keys()}
		var elapsed = 0
		var decisions = 0
		for i in (3 if n==300 else 1):
			var w = _world("北山"+str(i),100,"apply","short",rules)
			var before = Time.get_ticks_usec()
			var vacated = w._withdrawals()
			for cid in w.order:
				var t = Time.get_ticks_usec()
				w._govern(w.nations[cid],vacated)
				decisions += Time.get_ticks_usec()-t
			w.close_year()
			elapsed += Time.get_ticks_usec()-before
			var quantity = w.genesis.peek("world",rules.defs.keys().front())
			assert(quantity==n*10,str(quantity))
		print("ACTIVE ",n," ",elapsed," ",decisions," ",OS.get_static_memory_peak_usage())
	print("DECISION ACTIVE PASS")
	quit()
