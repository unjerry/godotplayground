shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// UV 是每个四边形的局部坐标。UV2 是 (Block, side)。
uniform vec4 grass : source_color = vec4(0.48, 0.77, 0.38, 1.0);
uniform vec4 earth : source_color = vec4(0.69, 0.39, 0.21, 1.0);
uniform vec4 stone : source_color = vec4(0.35, 0.42, 0.53, 1.0);
uniform vec4 copper : source_color = vec4(1.0, 0.60, 0.23, 1.0);
uniform vec4 core : source_color = vec4(0.10, 0.25, 0.32, 1.0);
uniform vec4 seam_light : source_color = vec4(0.35, 0.94, 0.93, 1.0);
uniform float grid_width : hint_range(0.0, 0.05, 0.002) = 0.013;
varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

float hash21(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

void fragment() {
	vec2 rim = min(UV, 1.0 - UV);
	float edge = min(rim.x, rim.y);
	float aa = max(fwidth(edge), 0.0001);
	float line = 1.0 - smoothstep(grid_width - aa, grid_width + aa, edge);
	float fleck = hash21(floor(UV * 13.0) + floor(local_pos.xy * 2.0));
	float band = sin(8.0 * UV.y + 0.4 * sin(UV.x * 8.0));
	float wave = sin(dot(local_pos, vec3(0.72, 0.44, 1.17)));
	vec3 paint = stone.rgb;
	if (UV2.x < 1.5) {
		paint = grass.rgb * vec3(0.84 + 0.42 * wave, 0.94 + 0.11 * wave, 1.0 - 0.32 * wave);
		if (UV2.y < 3.5 && UV.y < 0.78 + 0.06 * band) {
			paint = earth.rgb;
		} else if (UV2.y > 4.5) {
			paint = earth.rgb;
		}
	} else if (UV2.x < 2.5) {
		paint = earth.rgb;
	} else if (UV2.x > 4.5) {
		float circuit = 1.0 - smoothstep(0.003, 0.007 + aa, abs(edge - 0.038));
		float gem = 1.0 - smoothstep(0.055, 0.065, max(abs(UV.x - 0.5), abs(UV.y - 0.5)));
		paint = core.rgb;
		EMISSION = seam_light.rgb * (circuit * 0.75 + gem + 0.055);
	} else if (UV2.x > 3.5 && fleck > 0.74) {
		paint = copper.rgb;
		EMISSION = paint * 0.2;
	}
	float grain = 0.95 + 0.09 * fleck + 0.09 * step(0.965, fleck);
	float bevel = 1.0 - smoothstep(0.015, 0.047 + aa, edge);
	float shade = 1.0 + bevel * (UV.x + UV.y - 1.0) * 0.40;
	ALBEDO = paint * grain * shade * (1.0 - line * 0.45 * step(0.0001, grid_width));
	ROUGHNESS = 0.93;
}
