extends RefCounted

const ICONS = {
	"participate":"M5 2h14q3 0 3 3v14q0 3-3 3H5q-3 0-3-3V5q0-3 3-3zM7 12l3 3 7-7",
	"exclude":"M5 2h14q3 0 3 3v14q0 3-3 3H5q-3 0-3-3V5q0-3 3-3z",
	"upload":"M12 17V3m-6 6 6-6 6 6M4 18v3h16v-3",
	"pencil":"M3 21l5-1L21 7l-4-4L4 16zM14 6l4 4M4 16l4 4",
	"swap":"M3 7h17l-4-4M21 17H4l4 4",
	"moon":"M20 15A9 9 0 0 1 9 3a9.5 9.5 0 1 0 11 12ZM17 3v6m-3-3h6",
	"mountain":"M1 20 10 4l5 9 3-5 5 12zM6 11l3 2 3-2 3 2",
	"chevron":"M8 4l9 8-9 8",
	"back_chevron":"M16 4l-9 8 9 8",
	"back":"M22 12H2l7-7M2 12l7 7",
	"forward":"M2 12h20l-7-7M22 12l-7 7",
	"dice":"M12 1L2 7v11l10 5 10-5V7zM2 7l10 5 10-5M12 12v11M12 6v1m-6 5v1m2 3v1m8-1v1m2-5v1",
	"menu":"M2 5h20M2 12h20M2 19h20",
	"layers":"M1 7l11-5 11 5-11 5zM1 12l11 5 11-5M1 17l11 5 11-5",
	"gear":"M10 2h4l.6 2.6 2 .9L19 4l2.5 3-1.3 2.4.6 1.3L23 11v3l-2.5.5-.7 1.8 1.3 2.1-2.7 2.7-2.3-1.4-1.7.7L14 23h-4l-.5-2.6-1.8-.7-2.1 1.4L3 18.4l1.4-2.2-.8-1.9L1 14v-3l2.6-.6.8-1.8L3 6.5l2.8-2.7L8 5.2l1.5-.7zM15.5 12.5a3.5 3.5 0 1 1-7 0a3.5 3.5 0 1 1 7 0",
	"book":"M12 6Q7 3 1 5v15q6-2 11 1 5-3 11-1V5q-6-2-11 1v15",
	"grain":"M4 21L19 6M15 10Q14 3 22 2Q22 9 15 10ZM11 14Q4 12 8 5Q13 8 11 14ZM11 14Q16 11 20 15Q15 20 11 14ZM7 18Q1 16 3 10Q8 12 7 18ZM7 18Q12 16 15 20Q10 23 7 18Z",
	"research":"M8 3h8M10 3v7l-7 10q0 1 2 1h14q2 0 2-1l-7-10V3M7 15q3-2 5 0t5 0",
	"industry":"M1 21h22M2 21V11l6-4v4l6-4v7h2l1-11h3l2 18M5 16h1m3 0h1",
	"report":"M3 2l3 1 13 14-2 2L3 5zM15 20l5-5m-2 3 4 4M14 9l6-6 2-1-1 3-5 6M9 14l-4 3 2 2 4-4M4 15l5 5m-3-2-4 4",
	"pause":"M7 4v16M17 4v16",
	"play":"M5 3l16 9-16 9z",
	"step":"M3 4l13 8-13 8zM20 4v16",
	"down":"M5 9l7 7 7-7",
	"collapse":"M4 5l7 7-7 7M12 5l7 7-7 7",
	"expand":"M9 3H3v6m12-6h6v6M3 15v6h6m12-6v6h-6",
	"restore":"M3 9h6V3m6 0v6h6M3 15h6v6m6 0v-6h6",
	"pin":"M12 22Q4 13 4 9a8 8 0 1 1 16 0q0 4-8 13ZM15 9a3 3 0 1 1-6 0 3 3 0 1 1 6 0",
	"atlas":"M2 5l7-3 6 3 7-3v17l-7 3-6-3-7 3ZM9 2v17m6-14v17",
	"plus":"M3 12h18M12 3v18",
	"minus":"M3 12h18",
	"close":"M5 5l14 14M19 5L5 19",
	"knob":"M23 12a11 11 0 1 1-22 0a11 11 0 1 1 22 0",
}

static func icon(key,px,color="white"):
	var solid = key in ["play","step","knob"]
	var image = Image.new()
	var svg = '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 24 24"><path stroke="%s" stroke-width="%s" stroke-linejoin="round" stroke-linecap="round" fill="%s" d="%s"/></svg>'
	image.load_svg_from_string(svg % [px,px,color,"2.6" if key == "pause" else "1.45",color if solid else "none",ICONS[key]],2)
	return ImageTexture.create_from_image(image)
