extends RefCounted
## 静态场按地块类型而非地区数分配通道。种子与坐标不依赖回合。
var zones = {}
var pixels=PackedByteArray()
var land=PackedByteArray()
var mask=PackedFloat32Array()
var channels=[]
var settings=[]
var width=480
var count=144000

static func make_noise(seed_text,key,freq,levels):
	var n=FastNoiseLite.new()
	n.seed=(seed_text+"/"+key).hash()
	n.frequency=freq
	n.fractal_octaves=levels
	return n

# 同源地块只算一次。沿连续陆地做两轮可分离的窗口平均，零通透与海面切断窗口。
func soften(src:PackedFloat32Array,r:int):
	for stride in [1,width,1,width]:
		var dst=PackedFloat32Array()
		dst.resize(count)
		var length=width if stride==1 else count/width
		for line in count/length:
			var origin=line*width if stride==1 else line
			var l=0
			var u=0
			var acc=0.
			for x in length:
				var p=origin+x*stride
				if x>0 and land[p] and land[p-stride] and zones[land[p]]!=zones[land[p-stride]]:
					l=x
					u=x
					acc=0.
				if not land[p] or mask[p]<=0.:
					dst[p]=src[p]
					l=x+1
					u=l
					acc=0.
					continue
				while l<x-r:
					acc-=src[origin+l*stride]
					l+=1
				while u<=x+r and u<length:
					var a=origin+u*stride
					if not land[a] or mask[a]<=0. or zones[land[a]]!=zones[land[p]]: break
					acc+=src[a]
					u+=1
				dst[p]=acc/maxi(1,u-l)
		src=dst
	return src

func build(m,cfg,ids,canvas):
	zones=canvas
	width=m.W
	count=m.W*m.H
	land=ids.duplicate()
	var keys=cfg.keys()
	keys.sort()
	var look={}
	for t in m.index:
		if not m.frozen.biomes.sites.has(t): continue
		var tid=m.frozen.biomes.sites[t]
		if not cfg.has(tid): continue
		look[m.index[t]]=keys.find(tid)
	pixels.resize(count)
	mask.resize(count)
	var noise=[]
	for k in keys:
		var item=cfg[k]
		settings.append(item)
		var c=PackedFloat32Array()
		c.resize(count)
		channels.append(c)
		noise.append(make_noise(m.key,item.noise[0],1./item.noise[2],4))
	for p in count:
		if not look.has(land[p]): land[p]=0
		if land[p]:
			var j=look[land[p]]
			pixels[p]=j
			mask[p]=settings[j].permeability
			channels[j][p]=1.
	for j in channels.size():
		if settings[j].diffusion>0:
			channels[j]=soften(channels[j],roundi(1.+settings[j].diffusion*11.))
	# 至原岸线的距离只用来收低临岸山脚。海水、岸线、面积与原地理数组均不写入。
	var bank=PackedFloat32Array()
	bank.resize(count)
	for p in count:
		if land[p]: bank[p]=minf(bank[p-1] if p%width else 20.,bank[p-width] if p>=width else 20.)+1.
	for p in range(count-1,-1,-1):
		if land[p]: bank[p]=minf(bank[p],1.+minf(bank[p+1] if p%width<width-1 else 20.,bank[p+width] if p<count-width else 20.))
	# 同种子的一组连续噪声。统一山脊频率与横纵偏移。
	var bend=make_noise(m.key,"warp",.007,3)
	var crest=make_noise(m.key,"spine",.008,3)
	var detail=make_noise(m.key,"folds",.013,4)
	var ground=make_noise(m.key,"ground",.009,5)
	var edge=make_noise(m.key,"林隙",.135,4)
	var buf=Image.create_empty(m.W,m.H,false,Image.FORMAT_RGBAF)
	for p in count:
		var x=p%width
		var y=p/width
		if not land[p]:
			buf.set_pixel(x,y,Color(128./255.,0,0,0))
			continue
		var total=0.
		var crown=0.
		var rock=0.
		var grass=0.
		var color_mix=0.
		var power=0.
		var n=0.
		var strength=0.
		for j in channels.size():
			var w:float=channels[j][p]
			if w<=0.: continue
			var opt=settings[j]
			if j!=pixels[p]: w*=mask[p]*opt.diffusion
			else: w*=.72
			total+=w
			var type=opt.material.pattern
			if type=="林冠": crown+=w
			if type=="岩纹": rock+=w
			if type in ["草甸","浅滩"]:
				grass+=w
				if type=="浅滩": color_mix+=w
			if opt.field[0]=="主势能": power+=w*opt.field[1]
			if opt.noise[0]=="关闭": continue
			strength+=w*opt.noise[1]
			n+=w*noise[j].get_noise_2d(x,y)*opt.noise[1]
		var local=settings[pixels[p]]
		var soft=local.material.profile=="起伏"
		crown/=total
		strength/=total
		rock/=total
		power/=total
		n/=total
		var u=x+49.*bend.get_noise_2d(x,y)
		var v=y+37.*bend.get_noise_2d(y,-x)
		var spine=maxf(0.,1.-absf(crest.get_noise_2d(u,v))*3.4)
		var peak=spine*spine*(.74+detail.get_noise_2d(x,y)*.55)
		var foot=.105+.33*rock+.189*ground.get_noise_2d(x,y)+.067*detail.get_noise_2d(u,v)
		if soft: foot=.15+.155*rock+.275*ground.get_noise_2d(x,y)+.067*detail.get_noise_2d(u,v)
		var h=clampf((maxf(.035,foot)+(.913 if soft else .89)*peak*power)*smoothstep(-2.,12.,bank[p]),.008,1.)
		var undergrowth=(.1+.77*crown+.89*n+.32*strength*edge.get_noise_2d(x,y)) if crown>0 else 0.
		if soft: undergrowth=.118+.736*crown+1.04*n+.35*strength*edge.get_noise_2d(x,y)
		var grass_tone=.48+1.13*n+.46*strength*edge.get_noise_2d(x,y)
		if local.noise[0]=="格纹":
			grass_tone=.5+.65*n
			h=clampf(h-.07*grass,.075,1.)
		if local.field[0]=="无" or local.field[1]==0: h=0.
		buf.set_pixel(x,y,Color((128.+126.*h)/255.,undergrowth,grass_tone,color_mix/maxf(.15 if soft else .18,grass)))
	return buf

