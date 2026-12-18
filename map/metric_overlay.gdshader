shader_type canvas_item;
uniform sampler2D backdrop : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D palette : filter_nearest, repeat_disable;
uniform int mode;

void fragment() {
	float id = round(texture(TEXTURE, UV).r * 255.);
	vec4 dye = texture(palette, vec2((id + 0.5) / 256., 0.5));
	vec3 base = texture(backdrop, SCREEN_UV).rgb;
	if (mode == 1) {
		dye.rgb *= base;
	} else if (mode == 2) {
		dye.rgb = vec3(1.) - (vec3(1.) - base) * (vec3(1.) - dye.rgb);
	}
	COLOR = dye;
}
