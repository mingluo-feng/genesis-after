extends RefCounted
## 表面和底面之差只决定覆盖厚度，与水域连通性、面积和模拟无关。
const Field = preload("material_field.gd")
var zones = {}
var sources = {}
var gains = PackedFloat32Array()
var permeability = PackedFloat32Array()
var blocked = false
var shared_blur = false
var valid=PackedByteArray()
var bed=PackedFloat32Array()
var level=PackedFloat32Array()
var grid
var w:int
var h:int

static func thickness(top,bottom):
	if top==null or bottom==null: return null
	return maxf(0.,top-bottom)

func neighbor(a:PackedFloat32Array,i:int,j:int,d:int) -> float:
	if not valid[j]: return 0.
	if zones[valid[j]]!=zones[valid[i]]: return a[i]
	if blocked:
		var stride=signi(j-i)*(w if d>=w else 1)
		for p in range(i+stride,j+stride,stride):
			if not valid[p] or permeability[p]==0: return a[i]
	if valid[i]==valid[j]: return a[j]
	return lerpf(a[i],a[j],permeability[i]*gains[j])

func blur(a:PackedFloat32Array,jump:int):
	var b=PackedFloat32Array()
	b.resize(a.size())
	for d in [jump,jump*w]:
		for i in a.size():
			if valid[i]==0: continue
			var l=i-d
			var r=i+d
			if l<0 or (d<w and i%w<jump): l=i
			if r>=a.size() or (d<w and i%w+jump>=w): r=i
			if shared_blur:
				b[i]=.25*(a[l]+2.*a[i]+a[r])
				continue
			b[i]=.25*(neighbor(a,i,l,d)+2.*a[i]+neighbor(a,i,r,d))
		var swap=a
		a=b
		b=swap
	return a

func build(m,cfg,ids,canvas):
	w=m.W
	h=m.H
	zones=canvas
	valid.resize(w*h)
	bed.resize(w*h)
	level.resize(w*h)
	gains.resize(w*h)
	permeability.resize(w*h)
	var noises={}
	var first_zone=canvas.values().front()
	shared_blur=cfg.values().all(func(v):return v.diffusion==1 and v.permeability==1) and canvas.values().all(func(z):return z==first_zone)
	for t in m.index:
		var k=m.frozen.biomes.sites.get(t,"")
		if not cfg.has(k): continue
		var id=m.index[t]
		sources[id]=cfg[k]
		var n=cfg[k].noise
		if not noises.has(k):
			var key="shelf" if n[0]=="斑块" else n[0]
			noises[k]=[Field.make_noise(m.key,key,.024*42./n[2],4),Field.make_noise(m.key,"ledge",.086*42./n[2],3)]
		noises[id]=noises[k]
	for p in w*h:
		var id=ids[p]
		if not sources.has(id): continue
		var v=sources[id]
		valid[p]=id
		level[p]=v.field[1]
		bed[p]=v.field[2]-level[p]
		gains[p]=v.diffusion
		permeability[p]=v.permeability
		blocked=blocked or v.permeability==0
	for d in [16,12,9,7,5,4,3,2,2,1,1]: bed=blur(bed,d)
	grid=Image.create_empty(w,h,false,Image.FORMAT_RGBAF)
	for i in w*h:
		var id=valid[i]
		if not id: continue
		var x=i%w
		var y=i/w
		var noise=sources[id].noise
		var amp=0. if noise[0]=="关闭" else noise[1]
		var n=noises[id][0].get_noise_2d(x,y)
		var f=noises[id][1].get_noise_2d(x,y)
		bed[i]=level[i]+bed[i]*(1.+amp*n+.13*minf(1.,amp/.24)*f)
		var t=thickness(level[i],bed[i])
		grid.set_pixel(x,y,Color(t,n if amp else 0.,f if amp else 0.,float(t>0.)))
	return grid
