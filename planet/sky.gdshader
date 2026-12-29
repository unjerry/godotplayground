shader_type canvas_item;
render_mode unshaded;

// 固定屏幕坐标的星空，仅用于预览。
float noise2(vec2 p) {
	return fract(sin(dot(mod(p, 601.0), vec2(41.7, 289.3))) * 43758.5453);
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float halo = exp(-3.9 * length(p + vec2(0.12, 0.08)));
	vec3 sky = vec3(0.025, 0.051, 0.105) + vec3(0.09, 0.26, 0.32) * halo;
	vec2 tile = FRAGCOORD.xy / 35.0;
	vec2 id = floor(tile);
	float seed = noise2(id);
	vec2 offset = 0.1 + 0.8 * vec2(noise2(id + 26.0), noise2(id - 31.0));
	float d = length(fract(tile) - offset) * 35.0;
	float star = smoothstep(0.48, 1.0, seed) * (1.0 - smoothstep(0.0, 1.55, d));
	COLOR = vec4(sky + vec3(0.72, 0.85, 1.0) * star, 1.0);
}
