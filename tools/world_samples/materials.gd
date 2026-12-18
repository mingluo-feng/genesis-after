extends SceneTree
## 生成无缝俯视材质。地理轮廓、农田、聚落与资源读数留给地图绘制。
const Art = preload("res://game/world/template_art.gd")
const BASE = ["a2603f","833953","833a27","483745","7464bc","145561","908abb","ebce8d",
	"557786","d35b36","479888","4686b6","948666","996143","508790","285ebc","421824"]


func _init():
	var atlas = Image.create_empty(512,640,false,Image.FORMAT_RGB8)
	for row in Art.TILES.values():
		var i = row[0]
		var noise = FastNoiseLite.new()
		noise.seed = 170+i
		noise.frequency = .052
		noise.fractal_octaves = 4
		var texture = noise.get_seamless_image(128,128)
		var base = Color(BASE[i])
		for y in 128:
			for x in 128:
				var n = texture.get_pixel(x,y).r-.5
				var light = 1.+.32*n
				var accent = 0.
				match i:
					0,2,10: # 草纤维
						light += .065*sin(TAU*(x*16+y*6)/128.+n*10.)
					1,5,9: # 叶片
						light += .22*round(n*4.)+.06*cos(n*43.)
						if i==5 and n>.33: accent = .53
					3,6,8: # 碎岩
						light += .24*absf(n*3.)-.11+.1*sin(n*32.)
					4:
						if n>.32: accent = .7
					7: # 纸纹
						light += .04*sin(y*TAU/4.)+.05*cos(n*24.)
					11,15:
						light += .11*sin(y*TAU/8.+n*5.)
					16: # 冷壳间的亮缝
						accent = 1.-smoothstep(.01,.12,absf(n))
					12: # 哑光导线
						var lane = (x+clampi(y%64-16,0,16))%32
						if lane in [0,4]: light -= .34
						if lane==2: light += .23
					13: # 斜向轧纹
						if (x+y)%16 in [0,1,2,3]: light -= .21
					14: # 散热栅
						if y%16 in [0,1,2]: light -= .32
						if y%16==3: light += .15
				var color = (base*light).lerp(Color("ff9d1c" if i==16 else "9effff"),accent)
				atlas.set_pixel(i%4*128+x,i/4*128+y,color)
	assert(atlas.save_png("res://data/world-tiles.png")==OK)
	quit()
