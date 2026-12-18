extends RefCounted
## 在编辑器中直接读取工程，发行版从 EXE 所在目录读取，与启动时的工作目录无关。

static func path(relative: String) -> String:
	if OS.has_feature("editor"):
		return "res://" + relative
	return OS.get_executable_path().get_base_dir().path_join(relative)


static func atlas() -> String:
	return path("data/atlas.json")


static func artwork(relative: String) -> String:
	var override_path = path("mods/" + relative)
	return override_path if FileAccess.file_exists(override_path) else path(relative)
