shader_type canvas_item;
render_mode unshaded;
uniform sampler2D backdrop : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D region_ids : filter_nearest, repeat_disable;
uniform sampler2D real_map : filter_nearest, repeat_disable;
uniform sampler2D real_table : filter_nearest, repeat_disable;
uniform sampler2D tile_paint : filter_nearest, repeat_disable;
uniform sampler2D biome_ids : filter_nearest, repeat_disable;
uniform sampler2D biome_atlas : filter_linear, repeat_disable;
uniform int real_count;
uniform int overlay_slot;
uniform bool use_paint;
#include "grain.gdshaderinc"
#include "tile_sample.gdshaderinc"
#include "potential.gdshaderinc"

void fragment() {
	float id = round(texture(TEXTURE,UV).r*255.);
	if (id < .5) { discard; }
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	vec3 color = texture(backdrop,SCREEN_UV).rgb;
	vec3 sea = color;
	draw_field(UV,p,id,grain(floor(p*3.5))-.5,1.,overlay_slot,color,sea);
	COLOR = vec4(color,1.);
}
