extends RefCounted
## 只读投影。只接收规则包与可见历史，不持有模拟器。
const Formula = preload("formula.gd")
const Graph = preload("graph.gd")
const Calendar = preload("calendar.gd")
const LAYOUTS = ["分区图","关系网","趋势图"]
const MODES = ["属性","公式","类别","关系","实际转移"]
const PERIODS = ["当前","较上期","近 12 期均值"]
const PALETTES = {"湖蓝":["203b67","58e5f3"],"青绿":["284c38","abed8c"],"金橙":["643626","ffd589"],
	"紫罗兰":["453e72","f4aef3"],"冷暖":["467bc4","f39768"]}
const MAX_LAYERS = 8
const WIDTH = 480
const HEIGHT = 300


static func layer(mode,value,palette="湖蓝",kind="全部"):
	return {"mode":mode,"value":value,"kind":kind,"via":"","period":"当前","palette":palette,
		"opacity":100,"enabled":true,"auto":true,"low":0,"high":100}


static func view(title,layout,layers):
	return {"name":title,"layout":layout,"layers":layers}


static func network():
	return view("对象与关系","关系网",[layer("类别",""),layer("关系","全部","金橙")])


# 逐行记录已选地区的像素段，不依赖当前地图种子或同名地区。
static func capture(map,places):
	var ids = map.district_ids if map.district_ids.size()==WIDTH*HEIGHT else map.ids
	var regions = {}
	var space = {}
	for t in places:
		regions[map.index[t]] = t
		space[t] = []
	for y in HEIGHT:
		var pos = y*WIDTH
		var end = pos+WIDTH
		while pos<end:
			var start = pos
			var id = ids[pos]
			pos+=1
			while pos<end and ids[pos]==id: pos+=1
			if regions.has(id): space[regions[id]].append_array([start,pos-start])
	return space


static func _num(n):
	return typeof(n) in [TYPE_INT,TYPE_FLOAT] and is_finite(n) and absf(n)<=1.0e12


static func _space_ok(pack):
	if not pack.space is Dictionary or pack.space.size()>pack.objects.size(): return false
	var occupied = PackedByteArray()
	occupied.resize(WIDTH*HEIGHT)
	var keys = pack.objects.map(func(o): return o.name)
	for name in pack.space:
		var runs = pack.space[name]
		if name not in keys or not runs is Array or not runs or runs.size()%2: return false
		for i in range(0,runs.size(),2):
			var p = runs[i]
			var w = runs[i+1]
			if not _num(p) or not _num(w) or p!=floorf(p) or w!=floorf(w) or p<0 or p>=occupied.size() or w<1 or int(p)%WIDTH+w>WIDTH: return false
			for j in range(int(p),int(p+w)):
				if occupied[j]: return false
				occupied[j]=1
	return true


static func values_for(pack,mode):
	var values = []
	match mode:
		"属性":
			for f in pack.fields: values.append(f.name)
		"关系":
			values.append("全部")
			for edge in pack.links:
				if edge.name not in values: values.append(edge.name)
		"实际转移":
			values.append("全部")
			for group in pack.groups: values.append(group.name)
	return values


static func code(pack,expr):
	var refs = {}
	for f in pack.fields:
		refs["A."+f.name]=true
		refs["R."+f.name]=true
	for ref in Calendar.REFS: refs[ref]=true
	return Formula.compile(expr,refs)


static func problem(pack):
	if not _space_ok(pack): return "地图分区无效、重叠或超出范围"
	var seen = {}
	for v in pack.views:
		var issue = view_problem(pack,v)
		if issue: return "视图 %d · " % (seen.size()+1)+issue
		if seen.has(v.name): return "视图重名 · "+v.name
		seen[v.name] = true
	return ""


static func view_problem(pack,v):
	if not v is Dictionary or v.size()!=3 or not v.has_all(["name","layout","layers"]) or not v.name is String or v.name.strip_edges()!=v.name or v.name.is_empty() or v.name.length()>24 or "\n" in v.name:
		return "请检查视图名称"
	if v.layout not in LAYOUTS or not v.layers is Array or not v.layers or v.layers.size()>MAX_LAYERS: return "请选择布局，保留 1～8 个图层"
	var keys = layer("属性","").keys()
	for i in v.layers.size():
		var l = v.layers[i]
		var msg = v.name+" · 图层 %d " % (i+1)
		if not l is Dictionary or l.size()!=keys.size() or not l.has_all(keys) or l.mode not in MODES or not l.value is String or not l.kind is String or not l.via is String or not l.palette is String:
			return msg+"请检查图层格式"
		if l.period not in PERIODS or not PALETTES.has(l.palette) or not l.enabled is bool or not l.auto is bool or not _num(l.opacity) or l.opacity<0 or l.opacity>100 or not _num(l.low) or not _num(l.high) or (not l.auto and l.high<=l.low):
			return msg+"请检查时间、配色与数值范围"
		if l.kind!="全部" and not pack.objects.any(func(o):return o.kind==l.kind): return msg+"找不到对象类别"
		if l.via and not pack.links.any(func(e):return e.name==l.via): return msg+"找不到投影关系"
		if l.mode=="公式":
			if not code(pack,l.value): return msg+"公式无效，请用 A、R、T 的属性、四则运算及数值函数"
		elif l.mode=="类别":
			if l.value!="": return msg+"类别不需要数值"
		elif l.value not in values_for(pack,l.mode): return msg+"请重新选择观察项"
	return ""


static func _raw(pack,l,f,compiled):
	var values = {}
	for o in pack.objects:
		if not f.state.has(o.name) or l.kind not in ["全部",o.kind]: continue
		var data = f.state[o.name]
		if l.mode=="公式":
			var val = Formula.calc(compiled,{"A":data,"R":pack.species[0].values,"T":f.time})
			if not _num(val): return {"error":o.name+" 的视图公式除零或结果超限"}
			values[o.name] = val
		else:
			values[o.name] = data.get(l.value,0.0)
	if not l.via: return {"data":values}
	var sums = {}
	var count = {}
	for edge in pack.links:
		if edge.name!=l.via or not values.has(edge.from) or not f.links.has(Graph.key(edge)): continue
		sums[edge.to] = sums.get(edge.to,0.0)+values[edge.from]
		count[edge.to] = count.get(edge.to,0)+1
	for t in sums: sums[t] /= count[t]
	return {"data":sums}


# 对历史中不存在的对象留空。均值只使用当时存在且有映射的样本。
static func series(pack,l,frames):
	var compiled = code(pack,l.value) if l.mode=="公式" else []
	var raw = []
	var rows = []
	for i in frames.size():
		var result = _raw(pack,l,frames[i],compiled)
		if result.has("error"): return result
		raw.append(result.data)
		var row = {}
		for t in result.data:
			var value = result.data[t]
			if l.period=="较上期":
				if i==0 or not raw[i-1].has(t): continue
				value -= raw[i-1][t]
			elif l.period=="近 12 期均值":
				var n = 1
				for j in range(i-1,maxi(-1,i-12),-1):
					if raw[j].has(t):
						value+=raw[j][t]
						n+=1
				value /= float(n)
			row[t] = value
		rows.append(row)
	return {"rows":rows}


static func project(pack,v,frames):
	var error = view_problem(pack,v)
	if error: return {"error":error}
	var current = frames.back()
	var scene = {"nodes":{},"arrows":[],"keys":[],"lines":[],"frames":frames.size(),
		"start":Calendar.label(frames.front().time),"end":Calendar.label(current.time)}
	var colors = PALETTES.keys()
	var kinds = []
	var surface = ""
	for field in pack.fields:
		if field.get("input")=="水面": surface = field.name
	for o in pack.objects:
		if o.kind not in kinds: kinds.append(o.kind)
		if not current.state.has(o.name): continue
		if v.layout=="分区图" and pack.space and not pack.space.has(o.name): continue
		scene.nodes[o.name] = {"kind":o.kind,"color":Color("355156"),"notes":[],
			"water":o.kind=="水域" or current.state[o.name].get(surface,0)>=50}
	for l in v.layers:
		if not l.enabled or l.opacity==0: continue
		if v.layout=="趋势图" and l.mode not in ["属性","公式"]: continue
		var palette = PALETTES[l.palette]
		var alpha = l.opacity/100.0
		var tint = Color(palette[1],alpha)
		match l.mode:
			"关系","实际转移":
				var count = 0
				var candidates = pack.links if l.mode=="关系" else current.events
				for edge in candidates:
					var label
					if l.mode=="关系":
						if l.value not in ["全部",edge.name] or not current.links.has(Graph.key(edge)): continue
						label = edge.name
					else:
						if edge.op not in ["转移","转化"] or edge.from==edge.to or edge.actual<=0 or (l.value!="全部" and l.value not in edge.groups): continue
						label = edge.src+" "+String.num(edge.actual,2)
					if not scene.nodes.has(edge.from) or not scene.nodes.has(edge.to): continue
					if l.kind not in ["全部",scene.nodes[edge.from].kind]: continue
					scene.arrows.append({"from":edge.from,"to":edge.to,"label":label,"color":tint})
					count+=1
				scene["keys"].append([tint,l.mode+" · "+l.value+"  "+str(count)+" 条"])
			"类别":
				for k in kinds:
					if l.kind not in ["全部",k]: continue
					var idx = (colors.find(l.palette)+kinds.find(k))%colors.size()
					var color = Color(PALETTES[colors[idx]][1],alpha)
					scene["keys"].append([color,k])
					for node in scene.nodes.values():
						if node.kind==k: node.color=node.color.blend(color)
			_:
				var result = series(pack,l,frames)
				if result.has("error"): return result
				var values = result.rows.back()
				var label = l.value+(" · "+l.period if l.period!="当前" else "")
				if v.layout=="趋势图":
					var names = []
					for row in result.rows:
						for t in row:
							if t not in names: names.append(t)
					for t in names:
						var c = Color.from_hsv(fposmod(tint.h+names.find(t)*0.382,1.0),0.55,0.94,alpha)
						scene.lines.append({"name":t,"values":result.rows.map(func(row): return row.get(t)),"color":c,"title":t+" · "+label})
						scene["keys"].append([c,t+" · "+label])
					continue
				var samples = []
				for t in values:
					if scene.nodes.has(t): samples.append(values[t])
				if not samples:
					scene["keys"].append([tint,label+" · 暂无数据"])
					continue
				var low = samples.min() if l.auto else l.low
				var high = samples.max() if l.auto else l.high
				var scale = {"start":Color(palette[0],alpha),"low":low,"high":high,"label":label,"unit":""}
				if l.mode=="属性":
					for field in pack.fields:
						if field.name==l.value: scale.unit=field.unit
				scene["keys"].append([tint,label+"   "+String.num(low,2)+" — "+String.num(high,2),scale])
				for t in values:
					if not scene.nodes.has(t): continue
					var factor = clampf((values[t]-low)/float(high-low),0,1) if low!=high else 0.65
					var node = scene.nodes[t]
					node.color = node.color.blend(Color(palette[0],alpha).lerp(tint,factor))
					node.notes.append([label,String.num(values[t],2),scale.unit])
	return scene
