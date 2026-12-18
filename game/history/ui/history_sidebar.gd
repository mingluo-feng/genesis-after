extends VBoxContainer
## 侧栏和详情使用同一份篇目和史料。切换宽度时按正文滚动比例定位。
const UI = preload("res://game/ui/observer_style.gd")
var host
var selector
var previous
var next
var banner
var heading
var period
var narrative
var sources
var preview
var notes
var selection = []
var returning = false
var saved_fraction = 0.0
var saved_chapter = -1


func build(screen):
	host = screen
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",12)
	var line = host._box(self)
	selector = OptionButton.new()
	selector.size_flags_horizontal = SIZE_EXPAND_FILL
	selector.fit_to_longest_item = false
	selector.clip_text = true
	selector.add_theme_font_size_override("font_size",18)
	UI.button(selector)
	var popup = selector.get_popup()
	popup.add_theme_stylebox_override("panel",UI.surface(UI.GLASS,12,10))
	popup.add_theme_constant_override("v_separation",12)
	line.add_child(selector)
	selector.item_selected.connect(_choose)
	previous = UI.action(line,"",_move.bind(-1),34,17,"back_chevron")
	next = UI.action(line,"",_move.bind(1),34,17,"chevron")
	banner = UI.banner(self,161)
	heading = host._label(self,"",26)
	heading.add_theme_font_override("font",host.menu.serif)
	heading.add_theme_color_override("font_color",UI.WHITE)
	heading.clip_text = true
	period = host._label(self,"",16)
	period.add_theme_color_override("font_color",UI.DIM)
	UI.rule(self)
	narrative = RichTextLabel.new()
	narrative.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(narrative)
	UI.reading(narrative,19)
	narrative.add_theme_constant_override("line_separation",10)
	UI.rule(self)
	var actions = host._box(self)
	sources = UI.action(actions,"本篇史料",_toggle_notes,0,18,"down")
	sources.size_flags_horizontal = SIZE_EXPAND_FILL
	preview = UI.action(actions,"国史试读",_preview,108,18)
	UI.button(preview,true)
	sources.alignment = HORIZONTAL_ALIGNMENT_LEFT
	notes = RichTextLabel.new()
	notes.custom_minimum_size.y = 150
	add_child(notes)
	UI.reading(notes,16)
	notes.meta_clicked.connect(_locate)


func _preview():
	host.game_view.dock._details()
	host.book._set_page(host.book.Page.PREVIEW)


func _toggle_notes():
	notes.visible = not notes.visible
	sources.icon = UI.Icons.icon("down" if notes.visible else "chevron",20)


func refresh():
	var book = host.book
	var context = [host.sim,host.focus,host.frame.round]
	if selection == context and book.matches_map() and selector.selected == book.chapters.get_selected_items()[0]:
		return
	var keep = selection.size() == 3 and selection[0] == host.sim and selection[1] == host.focus
	var index = selector.selected
	selection = context
	book.prepare(index if keep else -1)
	preview.visible = not book.entity_only
	selector.clear()
	for i in book.chapters.item_count:
		selector.add_item(book.chapters.get_item_text(i))
	banner.texture = book.banner.texture
	_sync()


func _choose(i):
	var book = host.book
	if book.chapters.get_selected_items()[0] != i:
		book.chapters.select(i)
		book._chapter(i)
	_sync()


func _move(delta):
	_choose(selector.selected+delta)


func _sync():
	var book = host.book
	var i = book.chapters.get_selected_items()[0]
	selector.select(i)
	selector.text = "篇章目录　　%d / %d" % [i+1,selector.item_count]
	previous.disabled = book.previous_chapter.disabled
	next.disabled = book.next_chapter.disabled
	heading.text = book.title.text
	heading.tooltip_text = heading.text
	period.text = book.chapter_dates.text.replace("\n","　")
	period.clip_text = true
	period.tooltip_text = period.text
	narrative.text = book.narrative.get_parsed_text()
	narrative.scroll_to_line(0)
	book.fill_summary(notes)


func _locate(ref):
	host.game_view.dock._details()
	host.book._locate(ref)


func details():
	var book = host.book
	returning = true
	saved_chapter = selector.selected
	saved_fraction = UI.scroll_fraction(narrative)
	book.shrink.text = "收回侧栏"
	book._show_sources(false)
	book._set_page(book.Page.HISTORY)
	book.show()
	book.chapters.ensure_current_is_visible.call_deferred()
	UI.restore_scroll.call_deferred(book.narrative,saved_fraction)
	get_viewport().gui_release_focus()


func resume_reading():
	if not returning:
		return
	returning = false
	if not host.book.matches_map():
		selection.clear()
		refresh()
		return
	var bar = host.book.narrative.get_v_scroll_bar()
	var fraction = UI.scroll_fraction(host.book.narrative)
	# 详情可能只需滚动几像素，取整后的进度换算回长侧栏会偏移多行。
	var extent = maxf(0,bar.max_value-bar.page)
	if absf(bar.value-saved_fraction*extent) <= .5 and saved_chapter == host.book.chapters.get_selected_items()[0]:
		fraction = saved_fraction
	_sync()
	UI.restore_scroll.call_deferred(narrative,fraction)

