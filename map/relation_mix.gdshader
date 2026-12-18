shader_type canvas_item;
uniform sampler2D backdrop : hint_screen_texture, repeat_disable, filter_nearest;
uniform bool multiply;

void fragment() {
	vec3 base = texture(backdrop, SCREEN_UV).rgb;
	COLOR.rgb = multiply ? base * COLOR.rgb : vec3(1.0) - (vec3(1.0) - base) * (vec3(1.0) - COLOR.rgb);
}
