extends Node2D
## 河道中心线只在换图时生成一次。水系随底图缩放。
const Geo = preload("res://map/geography.gd")
var world
var paths = []
var rivers = MeshInstance2D.new()


func _init():
	rivers.show_behind_parent = true
	rivers.material = ShaderMaterial.new()
	rivers.material.shader = preload("res://map/channel.gdshader")
	add_child(rivers)


# 换图时将流向网烘成带状网格，汇流点与支流共用端点。
func install(data):
	world = data
	paths.clear()
	rivers.mesh = null
	var joins = {}
	var starts = []
	var positions = PackedVector2Array()
	var normals = PackedVector2Array()
	var samples = PackedColorArray()
	var indices = PackedInt32Array()
	for i in Geo.SIZE:
		if world.flow[i] >= Geo.RIVER_FLOW and world.ids[i]:
			starts.append(i)
	starts.sort_custom(func(a,b): return world.flow[a] < world.flow[b])
	for i in starts:
		if joins.has(i): continue
		var path = PackedVector2Array()
		var cells = PackedInt32Array()
		var p = i
		while p >= 0 and world.ids[p] and not joins.has(p):
			path.append(Geo.point(p))
			cells.append(p)
			p = world.downstream[p]
		var mouth = p>=0 and not world.ids[p]
		if p>=0: path.append(joins.get(p,Geo.point(p)))
		if path.size()<2: continue
		for j in range(1,path.size()-1):
			var v = path[j]
			var tangent = path[j+1]-path[j-1]
			path[j] += tangent.orthogonal().normalized() * (.57*sin(v.x*.42+v.y*.26)+.34*cos(v.y*.74-v.x*.23))
		var curve = soften(relax(path,4))
		paths.append(curve)
		# 汇流点取干流平滑后的实际位置，支流末端落在干流中心。
		for j in cells.size():
			joins[cells[j]] = curve[mini(4*j+1,curve.size()-1)]
		for j in curve.size():
			var k = mini(j/4,cells.size()-1)
			var cell = cells[k]
			var normal = (curve[mini(j+1,curve.size()-1)]-curve[maxi(j-1,0)]).orthogonal().normalized()
			var width = clampf(.15+.009*sqrt(world.flow[cell]),.3,.98)
			width *= .22+.78*smoothstep(0.,9.,j)
			if mouth: width *= 1.+.32*smoothstep(0.,10.,10+j-curve.size())
			var n = positions.size()
			for side in 2:
				positions.append(curve[j])
				normals.append(normal)
				samples.append(Color(world.ids[cell]/255.,side,width/1.25))
			if j>0: indices.append_array(PackedInt32Array([n-2,n-1,n,n,n-1,n+1]))
	if not indices: return
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_TEX_UV] = normals
	arrays[Mesh.ARRAY_COLOR] = samples
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	rivers.mesh = mesh


static func relax(line: PackedVector2Array,iterations: int) -> PackedVector2Array:
	for _n in iterations:
		var copy = line.duplicate()
		for i in range(1,line.size()-1):
			copy[i] = (line[i-1]+2.0*line[i]+line[i+1])*0.25
		line = copy
	return line


static func soften(line: PackedVector2Array) -> PackedVector2Array:
	for pass_id in 2:
		var out = PackedVector2Array([line[0]])
		for j in range(1,line.size()):
			out.append(line[j-1].lerp(line[j],0.25))
			out.append(line[j-1].lerp(line[j],0.75))
		out.append(line[-1])
		line = out
	return line
