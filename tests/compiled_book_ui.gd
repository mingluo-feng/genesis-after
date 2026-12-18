extends SceneTree
const Scene = preload("res://world.tscn")
const Source = preload("res://labs/translator/records/benchmark/source.gd")
const Records = preload("res://game/history/records.gd")
var errors = 0
var screen
var book
var preview


func _initialize():
	call_deferred("_run")


func check(ok,message):
	if not ok:
		errors += 1
		push_error(message)


func settle():
	for n in 300:
		await process_frame
		if not preview.busy: break
	check(not preview.busy and preview.session.error=="","试读完成")
	for i in 3: await process_frame


func shot(title):
	await settle()
	check(book.size.x<=screen.size.x+1 and book.size.y<=screen.size.y+1,"试读界面尺寸 "+title)
	var args = OS.get_cmdline_user_args()
	if "--capture" in args:
		await RenderingServer.frame_post_draw
		var path = args[args.find("--capture")+1].path_join(title+".png")
		check(root.get_texture().get_image().save_png(path)==OK,"截图 "+title)


func _run():
	var w = Source.cloud()
	for n in 14: w.step()
	var stamp = [Records.fingerprint(w),hash(w.history),hash(w.journal.pages)]
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	screen._install(w,0,"leviathan")
	screen.book_button.pressed.emit()
	var dock = screen.game_view.dock
	book = screen.book
	preview = book.preview
	await shot("compiled-sidebar")
	var previous = dock.reader.narrative.text
	dock.reader.preview.pressed.emit()
	await shot("compiled-latest")
	check(book.visible and preview.visible and preview.session.limit==14,"正式侧栏入口与截止年")
	preview.catalogue.select(0)
	preview.catalogue.item_selected.emit(0)
	await shot("compiled-volume")
	check(preview.history.size()==2 and preview.history.back().year==3,"卷一含初本和追补")
	var amended = preview.text.get_parsed_text()
	check("追补" in amended and "提要" in amended,"正文含追补")
	preview.version.select(0)
	preview.version.item_selected.emit(0)
	check(preview.history.size()==1 and "追补" not in preview.text.get_parsed_text(),"选初本不带追补")
	preview.version.select(1)
	preview.version.item_selected.emit(1)
	preview.nav[preview.Mode.COMPARE].pressed.emit()
	await shot("compiled-compare")
	check("托码头" in preview.text.get_parsed_text() and "50人" in preview.text.get_parsed_text(),"同卷史评")
	preview.nav[preview.Mode.LATER].pressed.emit()
	await shot("compiled-later")
	check("撤出" in preview.text.get_parsed_text() and "再次取得" in preview.text.get_parsed_text(),"后世重评")
	preview.nav[preview.Mode.ERAS].pressed.emit()
	await shot("compiled-eras")
	check("迁居值得记功" in preview.text.get_parsed_text() and "得地不足贺" in preview.text.get_parsed_text(),"历代史观")
	preview.nav[preview.Mode.ANNUAL].pressed.emit()
	preview.year.select(12)
	preview.year.item_selected.emit(12)
	preview.sources.pressed.emit()
	await shot("compiled-annual")
	var item = preview.session.pages[2].written.filter(func(r):return "#" in r.id).front()
	var source = preview.session.source(item.id)
	check(source.report!="" and source.no in preview.text.get_parsed_text(),"分笔对应封页")
	preview.text.meta_clicked.emit(item.id)
	await shot("compiled-report")
	check(book.page==book.Page.REPORTS and book.active_ref==source.report and book.chosen==source.year,"回查原战报")
	book.back()
	check(preview.visible and preview.mode==preview.Mode.ANNUAL and preview.tracing,"返回原试读页")
	book.back()
	check(book.body.visible and not preview.visible,"返回原国史")
	book.back()
	await process_frame
	check(dock.reader.visible and previous==dock.reader.narrative.text,"原侧栏不变")
	screen._scrub(1)
	screen._open_book()
	book.preview_button.pressed.emit()
	await shot("compiled-early")
	check(preview.session.pages.size()==2 and preview.mode==preview.Mode.ANNUAL and not preview.history,"早年没有未来卷")
	book.hide()
	screen._scrub(3)
	screen._open_book()
	book.preview_button.pressed.emit()
	await settle()
	check(preview.session.pages.size()==4 and preview.history.back().year==3,"逐年追加")
	var idx = book.readers.find("tuomatou")
	book.country.select(idx)
	book.country.item_selected.emit(idx)
	await settle()
	check(preview.session.country=="tuomatou" and preview.session.pages.back().context.year==3,"换国仍按截止年")
	check(stamp==[Records.fingerprint(w),hash(w.history),hash(w.journal.pages)],"试读不改动世界")
	print("COMPILED BOOK UI errors ",errors)
	quit(errors)
