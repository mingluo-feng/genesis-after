extends RefCounted
## 只做文本边界与版本校验。规则和宿主合法性由实际注册表判定。
const Rules = preload("rules.gd")
const MAX_BYTES = 512 * 1024


static func parse(text: String) -> Dictionary:
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return {"ok":false,"error":"规则包超过 512 KiB"}
	var json = JSON.new()
	if json.parse(text.trim_prefix("\uFEFF")) != OK:
		return {"ok":false,"error":"第 %d 行 · %s" % [json.get_error_line()+1,json.get_error_message()]}
	if not json.data is Dictionary or json.data.get("format") != Rules.FORMAT:
		return {"ok":false,"error":"无法识别特性包版本"}
	return {"ok":true,"pack":json.data}


static func load_pack(path: String) -> Dictionary:
	var file = FileAccess.open(path,FileAccess.READ)
	if not file: return {"ok":false,"error":"无法打开规则包 · "+path}
	if file.get_length() > MAX_BYTES: return {"ok":false,"error":"规则包超过 512 KiB"}
	return parse(file.get_as_text())
