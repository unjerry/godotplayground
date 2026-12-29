shader_type canvas_item;
render_mode unshaded;

float star_seed(vec2 id) {
	vec3 v = fract(id.xyx * vec3(0.103, 0.097, 0.109));
	v += dot(v, v.yzx + 31.7);
	return fract((v.x + v.y) * v.z);
}

void fragment() {
	vec2 p = (UV - vec2(0.52, 0.47)) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float nebula = exp(-4.2 * length(p)) + 0.08 * exp(-6.0 * abs(p.y + p.x * 0.36));
	vec3 sky = vec3(0.022, 0.043, 0.094) + vec3(0.09, 0.28, 0.37) * nebula;
	vec2 cells = FRAGCOORD.xy / 37.0;
	vec2 id = floor(cells);
	vec2 offset = vec2(star_seed(id + 22.0), star_seed(id + 63.0)) * 0.9 + 0.05;
	float d = length(fract(cells) - offset) * 37.0;
	float star = smoothstep(0.4, 1.0, star_seed(id)) * (1.0 - smoothstep(0.0, 1.5, d));
	COLOR = vec4(sky + vec3(0.67, 0.83, 1.0) * star, 1.0);
}
