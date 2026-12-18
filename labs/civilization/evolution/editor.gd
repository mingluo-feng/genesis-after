extends SceneTree
## 独立入口，正式场景无需加载编辑台。
const Editor = preload("editor_panel.gd")


func _initialize():
	root.title = "共同演化 · 特性试验台"
	root.min_size = Vector2i(1120,720)
	root.add_child.call_deferred(Editor.new())
