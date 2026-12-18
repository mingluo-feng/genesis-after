extends SceneTree
## 独立运行玩家 JSON。加载数据，不加载玩家脚本。
const Model = preload("res://simulation/populations/model.gd")


func _initialize() -> void:
	var json = JSON.new()
	var file = FileAccess.get_file_as_string("res://labs/civilization/populations/input.json")
	if json.parse(file) != OK:
		_fail("JSON 第 %d 行：%s" % [json.get_error_line(), json.get_error_message()])
		return
	var input = json.data
	if not input is Dictionary or not input.get("packs") is Array or not input.get("layout") is Dictionary \
			or not input.get("options", {}) is Dictionary:
		_fail("需要 packs 数组、layout 字典和可选的 options 字典")
		return
	if "with-pack" in OS.get_cmdline_user_args():
		var extra = JSON.new()
		if extra.parse(FileAccess.get_file_as_string("res://labs/civilization/populations/pack.json")) != OK:
			_fail("内容包第 %d 行：%s" % [extra.get_error_line(), extra.get_error_message()])
			return
		input.packs.append(extra.data)
	var founded = Model.create_from_packs(input.layout, input.packs)
	if not founded.ok:
		_fail(founded.error)
		return
	var result = Model.run(founded.state, input.get("options", {}))
	if not result.ok:
		_fail(result.error)
		return
	var output = {"founding":founded.events, "result":result}
	var following = input.get("following_years", [])
	if not following is Array:
		_fail("following_years 应为逐年选项数组")
		return
	for options in following:
		if not options is Dictionary:
			_fail("每年的选项应为字典")
			return
		var next = result.state.duplicate(true)
		next.year = int(next.year) + 1
		result = Model.run(next, options)
		if not result.ok:
			_fail(result.error)
			return
		output.get_or_add("following_years", []).append(result)
	print(JSON.stringify(output, "  "))
	print("POPULATIONS TRIAL OK")
	quit(0)


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
