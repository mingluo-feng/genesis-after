extends RefCounted
## 自选国徽独立于国家模板。编号随作品保存，旧编号不改名、不复用。
const SIZE = 256
const LEGACY_COUNT = 12
const NAMES = {
	"polaris":"北辰", "moon":"弦月", "sun":"朝阳", "peak":"叠峰", "wave":"涌潮", "fire":"薪火",
	"sprout":"新芽", "pine":"长松", "lotus":"青莲", "wing":"飞羽", "butterfly":"灵蝶", "crystal":"冰晶",
	"originium":"源石",
}

# 96 × 96 圆章，主纹留在中心直径 68 的范围内，缩小到首都标记时仍能看清。
const PATHS = {
	"polaris":"M48 11L55 40L81 48L55 56L48 85L41 56L15 48L41 40Z M48 38L42 48L48 58L54 48Z M24 24L39 33L35 39Z M72 24L61 39L57 33Z M24 72L35 57L39 63Z M72 72L57 63L61 57Z",
	"moon":"M53 17A31 31 0 1 0 79 56A26 26 0 0 1 53 17Z M64 22Q65 35 77 37Q65 39 64 52Q62 39 50 37Q62 35 64 22Z",
	"sun":"M27 53A21 21 0 0 1 69 53Z M14 57H82L78 62H18Z M23 67H73L67 72H29Z M45 13H51L50 26H46Z M22 25L27 21L35 31L31 34Z M74 25L69 21L61 31L65 34Z M13 47L15 41L24 45L23 49Z M83 47L81 41L72 45L73 49Z",
	"peak":"M12 65L33 31L39 41L23 65Z M29 65L54 20L81 65H70L59 45L55 51L49 43L38 65Z M31 70H65L59 75H37Z",
	"wave":"M14 56Q28 58 35 43C46 17 70 19 78 40Q58 30 52 48Q65 49 68 42Q68 60 50 61Q35 61 36 49Q28 64 14 56Z M17 62C34 71 35 56 50 65Q65 71 79 55Q72 78 50 72C35 64 30 80 17 62Z",
	"fire":"M41 12Q74 32 59 47Q68 45 71 36C85 66 60 79 51 80Q65 67 47 49C49 63 31 64 43 80C20 74 17 50 31 34Q30 48 37 49Q51 36 41 12Z",
	"sprout":"M46 72Q46 58 38 49C22 51 15 38 16 28Q40 27 43 46L49 54L53 43Q48 24 79 19Q80 43 58 46Q51 56 52 72Z M24 73Q48 62 72 73L67 77Q48 71 29 77Z",
	"pine":"M48 12L68 40L58 37L74 55L61 52L78 69L52 64V80H44V64L18 69L35 52L22 55L38 37L28 40Z",
	"lotus":"M48 14Q28 39 48 62Q68 39 48 14Z M19 26Q34 30 35 40Q35 53 44 65Q18 57 19 26Z M77 26Q62 30 61 40Q61 53 52 65Q78 57 77 26Z M13 49Q21 50 28 59L46 70Q24 76 13 49Z M83 49Q75 50 68 59L50 70Q72 76 83 49Z",
	"wing":"M16 74L29 57C20 31 45 21 77 17L73 34L53 40L70 40L63 52L45 56L59 57Q49 70 33 62L21 78Z M31 55Q49 32 67 24Q49 28 31 47Z",
	"butterfly":"M44 44C34 24 12 16 15 32Q16 48 32 52Q14 60 28 73Q38 79 45 56Z M52 44C62 24 84 16 81 32Q80 48 64 52Q82 60 68 73Q58 79 51 56Z M48 36L39 22L42 21L48 30L54 21L57 22Z M27 36L36 46L26 42Z M69 36L60 46L70 42Z",
	"crystal":"M48 12L63 35L48 74L33 35Z M48 22L41 35L48 56L55 35Z M13 35L29 41L43 77L22 62Z M83 35L67 41L53 77L74 62Z",
}


static func for_pack(pack):
	# 没存过国徽的旧作品，用作品编号稳定分配，不回写存档。
	if pack.has("crest_id"):
		return pack.crest_id
	return NAMES.keys()[pack.id.hash() % LEGACY_COUNT]


static func suggest(roster):
	var used = {}
	for pack in roster.values():
		if pack.id.begins_with("user_") and not pack.get("artwork",{}).has("crest"):
			used[for_pack(pack)] = true
	for key in NAMES:
		if not used.has(key):
			return key
	return NAMES.keys()[roster.size() % NAMES.size()]


static func texture(key,tint):
	if key == "originium":
		var diamond = '<circle cx="48" cy="48" r="43.6" fill="#100e10"/><path d="M48 14L82 48L48 82L14 48Z" fill="none" stroke="#f8f7f5" stroke-width="6.5" stroke-linejoin="miter"/>'
		return _finish(_disc(tint,diamond))
	var motif = '<path fill="#fff4d9" fill-rule="evenodd" d="%s"/>' % PATHS[key]
	return _finish(_disc(tint,motif))


static func uploaded(source: Texture2D,tint):
	var motif = source.get_image()
	motif.convert(Image.FORMAT_RGBA8)
	# 方形图片的四角也要留在圆框内。
	motif.resize(160,160,Image.INTERPOLATE_LANCZOS)
	return compose(motif,tint)


static func compose(motif: Image,tint):
	var image = _disc(tint)
	image.blend_rect(motif,Rect2i(Vector2i.ZERO,motif.get_size()),(image.get_size()-motif.get_size())/2)
	return _finish(image)


static func _disc(tint,motif=""):
	var accent = Color(tint)
	var top = accent.darkened(.55).to_html(false)
	var edge = accent.lightened(.15).to_html(false)
	var svg = """<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 96 96">
		<defs><radialGradient id="tone" cx="0.4" cy="0.26" r="0.78">
			<stop offset="0" stop-color="#%s"/><stop offset="1" stop-color="#071723"/>
		</radialGradient></defs>
		<circle cx="48" cy="48" r="45" fill="url(#tone)" stroke="#%s" stroke-width="3"/>
		%s
	</svg>""" % [SIZE,SIZE,top,edge,motif]
	var image = Image.new()
	if image.load_svg_from_string(svg) != OK:
		return null
	return image


static func _finish(image):
	image.fix_alpha_edges()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
