extends RefCounted
## 用同一套剪影和有限色阶绘制四款横幅。发行包只携带内嵌的 PNG。
const PALETTE = {
	"river":["301b35","ff7130","ffe279","ba4631","762733","411d2c","1f1424"],
	"moon":["131438","706eb7","e2fff5","746fa5","474d8a","213763","0e203c"],
	"cloud":["247ca2","f7dbac","fffad8","e2b991","83a7a1","406d78","233d58"],
	"copper":["572c35","ff9247","ffdf81","cd6540","994034","572e39","241d30"]
}


static func _path(fill,d):
	return '<path fill="#%s" d="%s"/>' % [fill,d]


static func _disc(fill,x,y,r):
	return '<circle fill="#%s" cx="%d" cy="%d" r="%d"/>' % [fill,x,y,r]


static func _pine(c,x,y,s):
	return '<g transform="translate(%d %d) scale(%.2f)">' % [x,y,s]+_path(c,"M-2 0V-13L-22 -10L-9 -29L-18 -26L-6 -46L-13 -43L0 -73L13 -43L6 -46L18 -26L9 -29L22 -10L2 -13V0Z")+'</g>'


static func _island(p,x,y,s):
	var svg = '<g transform="translate(%d %d) scale(%.2f)">' % [x,y,s]
	svg += _path(p[5],"M-90 0L-62 22L-50 18L-23 65L-17 48L3 88L22 33L39 42L55 12L85 3L32 -9L-30 -6Z")
	svg += _path(p[4],"M-90 0L-62 22L-50 18L-23 65L-32 21L-17 30L3 88L-5 14L42 4L85 3L32 -9L-30 -6Z")
	svg += _path(p[2],"M-90 0L-24 -12L52 -9L85 3L18 6Z M43 4L47 106L49 3Z")
	svg += _path(p[6],"M-13 2V-62H-2L0 -96L2 -62H13V2Z")
	for i in 3:
		svg += '<g transform="translate(0 %d) scale(%.2f 1)">' % [-19-21*i,1.0-i*.12]
		svg += _path(p[6],"M-34 -5Q-22 0 0 -20Q22 0 34 -5L25 3H-25Z")
		svg += _path(p[2],"M-8 5H-5V12H-8Z M-1 5H2V12H-1Z M6 5H9V12H6Z")+'</g>'
	svg += _pine(p[5],-44,-4,0.6)+_pine(p[6],-55,0,0.4)+_pine(p[5],31,-3,0.45)
	return svg+'</g>'


static func cover(kind):
	var p = PALETTE[kind]
	var rng = RandomNumberGenerator.new()
	rng.seed = kind.hash()
	var svg = '<svg xmlns="http://www.w3.org/2000/svg" width="800" height="500" viewBox="0 0 800 500">'
	svg += '<defs><linearGradient id="sky" x2="0" y2="1"><stop stop-color="#%s"/><stop offset=".62" stop-color="#%s"/></linearGradient></defs><rect width="800" height="500" fill="url(#sky)"/>' % [p[0],p[1]]
	var moon = kind=="moon"
	var city = kind=="copper"
	svg += _disc(p[2],475 if moon else 535,151,101 if moon else 69)
	if moon:
		for i in 210: svg += _disc(p[2],rng.randi_range(0,800),rng.randi_range(0,250),rng.randf_range(.35,1.5))
	elif kind=="river":
		for i in 55: svg += _disc(p[2],rng.randi_range(140,480),rng.randi_range(50,220),rng.randf_range(1,3))
	elif city:
		for i in 3: svg += '<circle cx="535" cy="151" r="%d" stroke="#ffcb6a" stroke-width="2" fill="none"/>' % (80+14*i)
	else:
		for i in 12:
			svg += '<g transform="translate(%d %d)">' % [rng.randi_range(150,430),rng.randi_range(88,169)]+_path(p[5],"M0 0Q8 -6 12 1Q20 -8 26 -4Q19 -5 12 5Q6 -2 0 0Z")+'</g>'
	for layer in 3:
		var base = 245+layer*52
		var d = "M0 500"
		for x in range(0,821,20):
			var y = base+int(sin(x*.019+layer*4)*22+sin(x*.041)*12)-rng.randi_range(0,42)
			d += "L%d %d" % [x,y]
		svg += _path(p[3+layer],d+"V500Z")
		if city:
			for i in 30:
				var x = rng.randi_range(0,790)
				var h = rng.randi_range(12,100)
				svg += '<g transform="translate(%d %d)">' % [x,base-h]
				svg += _path(p[3+layer],"M0 0H7V-20H10V0H24V110H0Z")
				for j in 3: svg += _disc(p[2],5+j*6,8,1.6)
				svg += '</g>'
		elif kind=="moon":
			for x in range(0,805,8):
				svg += _pine(p[3+layer],x,base+4,rng.randf_range(.3,1.1))
	if kind=="cloud":
		svg += _path(p[2],"M0 290Q180 320 535 301Q340 321 0 312Z M800 370Q420 334 0 406V500H800Z")
		svg += _island(p,203,220,.75)+_island(p,466,240,1.62)+_island(p,668,310,.52)
	elif city:
		svg += _path(p[6],"M0 374H800V500H0Z M314 410L346 110H401L430 410Z M325 110V92H421V110Z M358 102V40H366V102Z M380 102V67H386V102Z")
		svg += _path(p[2],"M361 136H385L380 274L372 323Z M342 120H409V124H342Z M0 387H800V391H0Z")
		for x in range(0,800,29): svg += _path(p[6],"M%d 362h14v35h-14Z" % x)
		for x in [60,242,676]:
			svg += '<g transform="translate(%d 372)">' % x+_path(p[6],"M-20 0L-6 -196H6L20 0Z M-45 -168H45L25 -162H-25Z M-34 -138H34L18 -133H-18Z")+'</g>'
			svg += '<path d="M%d 206q90 120 182 0" fill="none" stroke="#241d30" stroke-width="3"/>' % x
	elif moon:
		svg += _path(p[4],"M0 340H800V500H0Z")
		for i in 62:
			var x = rng.randi_range(355,575)
			svg += _path(p[2] if abs(x-475)<45 else p[3],"M%d %dh%dv2h-30Z" % [x,rng.randi_range(346,480),rng.randi_range(8,40)])
		svg += _path(p[6],"M90 370Q280 333 461 365L277 383L90 389Z M200 373Q279 307 238 213L130 147L250 190L213 80L284 188L382 70L302 202L443 139L311 236Q276 320 369 370L286 349Z")
		for i in 160:
			var x = rng.randi_range(100,410)
			var y = rng.randi_range(36,114)+int(abs(x-252)*.24)
			svg += _disc(p[5] if i<115 else p[6],x,y,rng.randi_range(14,49))
		for i in 24:
			var x = rng.randi_range(130,415)
			var y = rng.randi_range(144,284)
			svg += _path(p[3],"M%d 132h1V%dh-1Z" % [x,y])+_disc("9ffde8",x,y,3)
	else:
		svg += _path(p[5],"M0 335L182 250L273 127L331 128L427 243L564 305L800 273V500H0Z")
		svg += _path("ff450c","M262 142L274 123L329 124L354 161L318 136L337 190L315 168L381 252L358 236L485 319L389 357L711 403L460 458L562 500H183L509 410L310 358L448 319L347 235L313 199L287 255L304 198L288 169L197 258L281 151Z")
		svg += _path(p[2],"M273 125L331 126L299 138L322 204L371 249L316 206L286 141Z M467 322L356 358L605 406L267 500H401L657 403L375 357Z")
		svg += _path(p[6],"M0 236L55 271L80 166L96 248L126 218L149 311L317 350L145 372L380 418L191 455L122 386L177 500H0Z M800 187L720 304L671 263L689 345L540 367L747 399L490 458L573 500H800Z")
		for i in 70:
			var x = rng.randi_range(26,775)
			svg += _disc(p[2],x,rng.randi_range(310,499),rng.randi_range(1,3))
	if moon or kind=="cloud":
		svg += _path(p[6],"M0 380L80 405L320 500H0Z M800 369L685 442L535 500H800Z")
		for x in range(0,240,13):
			for t in [x,800-x]:
				svg += _pine(p[6],t,425+x*.4,(250-x)*rng.randf_range(.005,.017))
	if moon:
		for i in 80: svg += _disc("8effcf",rng.randi_range(70,730),rng.randi_range(290,490),rng.randf_range(1,3))
	var image = Image.new()
	if image.load_svg_from_string(svg+"</svg>")!=OK: return ""
	return Marshalls.raw_to_base64(image.save_png_to_buffer())
