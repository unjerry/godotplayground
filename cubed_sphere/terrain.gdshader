shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// 一个格内的全部接缝三角形共用 0..1 的 UV。UV2 为材料与面编号。
uniform vec4 grass : source_color = vec4(0.52, 0.77, 0.38, 1.0);
uniform vec4 soil : source_color = vec4(0.73, 0.41, 0.23, 1.0);
uniform vec4 slate : source_color = vec4(0.35, 0.46, 0.60, 1.0);
uniform vec4 copper : source_color = vec4(1.0, 0.58, 0.22, 1.0);
uniform vec4 core : source_color = vec4(0.07, 0.26, 0.33, 1.0);
uniform float grid_width : hint_range(0.0, 0.05, 0.001) = 0.012;
varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

float noise_at(vec3 p) {
	p = fract(p * vec3(0.103, 0.097, 0.109));
	p += dot(p, p.yzx + 31.7);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec2 rim = min(UV, 1.0 - UV);
	float edge = min(rim.x, rim.y);
	float aa = max(fwidth(edge) * 0.65, 0.0001);
	float grid = 1.0 - smoothstep(grid_width - aa, grid_width + aa, edge);
	float grain = noise_at(floor(local_pos * 6.0));
	float wave = sin(0.44 * local_pos.x + 0.36 * local_pos.y + 0.31 * local_pos.z);
	vec3 paint = slate.rgb * (0.90 + 0.11 * wave);
	if (UV2.x < 1.5) {
		paint = grass.rgb * vec3(0.9 + 0.36 * wave, 1.0 + 0.08 * wave, 1.0 - 0.28 * wave);
		if ((UV2.y < 3.5 && UV.y < 0.80 + 0.035 * sin(11.0 * UV.x)) || UV2.y > 4.5) {
			paint = soil.rgb;
		}
	} else if (UV2.x < 2.5) {
		paint = soil.rgb * (0.92 + 0.08 * wave);
	} else if (UV2.x > 4.5) {
		paint = core.rgb;
		vec3 glow = vec3(0.055, 0.83, 0.82);
		if (UV2.y < 3.5) {
			// 星核切面由三角扇组成，沿半径画同心弧。
			float r = length(local_pos);
			float ring = abs(fract(0.32 * r) - 0.5);
			EMISSION = glow * (0.035 + 0.32 * (1.0 - smoothstep(0.006, 0.03, ring)) + exp(-0.4 * r));
			grid = 0.0;
			edge = 0.5;
		} else {
			float trace = 1.0 - smoothstep(0.006, 0.009 + aa, abs(edge - 0.058));
			float crystal = 1.0 - smoothstep(0.08, 0.09 + aa, dot(abs(UV - 0.5), vec2(1.0)));
			EMISSION = glow * (0.36 * trace + crystal + 0.035);
		}
	} else if (UV2.x > 3.5 && grain > 0.64) {
		paint = copper.rgb;
		EMISSION = paint * 0.22;
	}
	float bevel = 1.0 - smoothstep(0.017, 0.055 + aa, edge);
	ALBEDO = paint * (0.92 + 0.15 * grain + bevel * (UV.x + UV.y - 1.0) * 0.31)
			* (1.0 - grid * 0.51 * step(0.0001, grid_width));
	ROUGHNESS = 0.91;
}
