extends RefCounted
## 文明包内只保存缩放过的 PNG，不保存玩家电脑上的文件路径。
const SIZES = {"crest":Vector2i(256,256),"illustration":Vector2i(1280,800),"tile":Vector2i(128,128)}
const LIMITS = {"crest":SIZES.crest.x,"illustration":SIZES.illustration.x,"tile":SIZES.tile.x}
const MAX_FILE_BYTES = 32 * 1024 * 1024
const FILTER = "*.png,*.jpg,*.jpeg,*.webp ; 图片"
const REQUIREMENTS = "PNG、JPG、JPEG、WebP　每张不超过 32 MiB"


static func spec(kind):
	var size = SIZES[kind]
	var ratio = "16∶10 横图" if kind=="illustration" else "1∶1 方图"
	return "%s　%d × %d 像素" % [ratio,size.x,size.y]


static func drawing_prompt(pack: Dictionary, kind: String, style_note: String, policy_summary: String) -> String:
	var name_hint = "「"+pack.name+"」" if not pack.name.is_empty() else "这个国家"
	var brief: String
	var directions: Array[String] = []
	if kind == "crest":
		brief = "请为%s画一枚地图国徽。从设定里选一种最能代表该国的生物、器物或自然形状，把它提炼成一个完整的剪影。" % name_hint
		directions.append("方形画布，主体居中，四边各留约一成透明空间。用两到三种颜色，轮廓清楚，缩到 32 像素仍能认出。背景完全透明，保留真实 Alpha 通道。")
		directions.append("交付单张透明 PNG，目标尺寸 %d × %d 像素。省去文字、边框、水印、棋盘格和展示样机。" % [LIMITS.crest,LIMITS.crest])
	else:
		brief = "请为%s画一幅列国图志横幅。从设定中选一个具体的生活场景，用当地的地貌、材料和活动表现他们怎样生活。若有代表性的国徽意象，把它自然地融入场景。" % name_hint
		directions.append("横向 16∶10 全景。把视觉重心放在右上区域，四周留出裁切余量。左侧留给游戏菜单，右下方细节简洁，方便叠放图志标题。")
		directions.append("交付单张 PNG、JPG 或 WebP，目标尺寸 %d × %d 像素。画面铺满，省去标题、文字、水印、边框和游戏界面。" % [SIZES.illustration.x,SIZES.illustration.y])
	directions.append("单张文件最多 %d MiB。" % (MAX_FILE_BYTES / 1048576))
	var setting: Array[String] = []
	setting.append("发展方针　"+policy_summary)
	if kind == "crest":
		setting.append("游戏会用疆域颜色 "+pack.color+" 绘制圆形底板。请只画前景图案，保证在深色底上清晰可辨。")
	else:
		setting.append("疆域颜色　"+pack.color+"，在主体上保留一处容易辨认的色块。")
	setting.append("笔触与材质　"+style_note)
	if not pack.story.is_empty():
		setting.append("国家故事\n"+pack.story)
	return "\n\n".join([brief,"国家设定\n"+"\n".join(setting),"构图与交付要求\n"+"\n".join(directions)])


static func read_file(path: String) -> Dictionary:
	if path.get_extension().to_lower() not in ["png","jpg","jpeg","webp"]:
		return {"error":"请选择 PNG、JPG、JPEG 或 WebP 图片。"}
	var file = FileAccess.open(path,FileAccess.READ)
	if not file:
		return {"error":"无法读取这张图片。"}
	if file.get_length() > MAX_FILE_BYTES:
		return {"error":"单张图片不能超过 32 MiB。"}
	file.close()
	var img = Image.new()
	if img.load(path) != OK or img.is_empty():
		return {"error":"图片损坏或格式不受支持。"}
	img.convert(Image.FORMAT_RGBA8)
	return {"image":img}


## 先在原图上取景，再缩放到交付尺寸。框外的透明留白只占输出画布，不扩建原图。
static func crop(source: Image, area: Rect2, kind: String) -> Image:
	var size: Vector2i = SIZES[kind]
	var visible = area.intersection(Rect2(Vector2.ZERO,source.get_size()))
	var start = Vector2i(visible.position.floor())
	var region = source.get_region(Rect2i(start,Vector2i(visible.end.ceil())-start))
	var scale = Vector2(size)/area.size
	var offset = Vector2i(((visible.position-area.position)*scale).round()).clamp(Vector2i.ZERO,size-Vector2i.ONE)
	var end = Vector2i(((visible.end-area.position)*scale).round()).clamp(offset+Vector2i.ONE,size)
	var extent = end-offset
	if region.get_size()!=extent:
		region.resize(extent.x,extent.y,Image.INTERPOLATE_LANCZOS)
	if extent==size: return region
	var canvas = Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)
	canvas.blit_rect(region,Rect2i(Vector2i.ZERO,extent),offset)
	return canvas


static func image(data, kind: String) -> Image:
	var limit: int = LIMITS[kind]
	# 在解码前检查 PNG 签名、尺寸及编码长度，读档时也遵守导入尺寸限制。
	if not data is String or data.length() < 44 or data.length() > (limit*limit*4+65536)*4/3+4:
		return null
	var bytes = Marshalls.base64_to_raw(data)
	if bytes.size() < 33 or bytes.slice(0,8).hex_encode() != "89504e470d0a1a0a" or bytes.slice(12,16).get_string_from_ascii() != "IHDR":
		return null
	var width = bytes.slice(16,20).hex_encode().hex_to_int()
	var height = bytes.slice(20,24).hex_encode().hex_to_int()
	if mini(width,height) < 1 or maxi(width,height) > limit or (kind == "crest" and width != height):
		return null
	var img = Image.new()
	return img if img.load_png_from_buffer(bytes) == OK else null


static func texture(pack, kind: String) -> Texture2D:
	if not pack.get("artwork",{}).has(kind):
		return null
	var img = image(pack.artwork[kind],kind)
	return ImageTexture.create_from_image(img) if img else null
