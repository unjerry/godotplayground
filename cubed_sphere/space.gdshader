shader_type canvas_item;
render_mode unshaded;

uniform bool on_surface = false;
uniform mat3 view_axes = mat3(1.0);
uniform float view_scale = 0.767;
uniform vec3 radial_up = vec3(0.0, 1.0, 0.0);

float star_seed(vec2 id) {
	vec3 v = fract(id.xyx * vec3(0.103, 0.097, 0.109));
	v += dot(v, v.yzx + 31.7);
	return fract((v.x + v.y) * v.z);
}

// 以视线方向采样星空。低头和转身时，星辰在世界空间保持静止。
vec3 surface_sky(vec3 ray) {
	float band = abs(dot(ray, normalize(vec3(0.4, 1.0, 0.2))));
	float haze = exp(-6.0 * abs(dot(ray, radial_up) + 0.18));
	vec3 sky = vec3(0.014, 0.029, 0.081)
		+ vec3(0.034, 0.074, 0.14) * exp(-4.2 * band)
		+ vec3(0.09, 0.33, 0.44) * haze;
	vec3 cells = ray * 74.0;
	vec3 cell = floor(cells);
	vec2 id = cell.xy + cell.z * vec2(17.0, 39.0);
	vec3 offset = vec3(star_seed(id + 22.0), star_seed(id + 63.0), star_seed(id + 41.0)) * 0.6 + 0.2;
	float d = length(fract(cells) - offset);
	float star = smoothstep(0.42, 1.0, star_seed(id)) * (1.0 - smoothstep(0.0, 0.20, d));
	return sky + vec3(0.74, 0.86, 1.0) * star;
}

vec3 orbit_sky(vec2 uv, vec2 pixel, float aspect) {
	vec2 p = (uv - vec2(0.52, 0.47)) * vec2(aspect, 1.0);
	float nebula = exp(-4.2 * length(p)) + 0.08 * exp(-6.0 * abs(p.y + p.x * 0.36));
	vec3 sky = vec3(0.022, 0.043, 0.094) + vec3(0.09, 0.28, 0.37) * nebula;
	vec2 cells = pixel / 37.0;
	vec2 id = floor(cells);
	vec2 offset = vec2(star_seed(id + 22.0), star_seed(id + 63.0)) * 0.9 + 0.05;
	float d = length(fract(cells) - offset) * 37.0;
	float star = smoothstep(0.4, 1.0, star_seed(id)) * (1.0 - smoothstep(0.0, 1.5, d));
	return sky + vec3(0.67, 0.83, 1.0) * star;
}

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	if (on_surface) {
		vec2 p = (UV - 0.5) * vec2(aspect, -1.0) * (2.0 * view_scale);
		COLOR = vec4(surface_sky(normalize(view_axes * vec3(p, -1.0))), 1.0);
	} else {
		COLOR = vec4(orbit_sky(UV, FRAGCOORD.xy, aspect), 1.0);
	}
}
