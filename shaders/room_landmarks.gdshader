shader_type canvas_item;
render_mode unshaded;

uniform vec2 camera_center = vec2(640.0, 320.0);
uniform vec2 camera_span = vec2(1280.0, 720.0);
uniform float detail = 1.0;

float hash_cell(float x) {
	return fract(sin(x * 81.73 + 16.4) * 11453.79);
}

float arch_distance(vec2 point, float radius) {
	return length(vec2(abs(point.x), min(point.y, 0.0))) - radius;
}

vec4 viaduct(vec2 p) {
	float fade = smoothstep(1980.0, 2240.0, p.x) * (1.0 - smoothstep(3090.0, 3300.0, p.x));
	vec2 q = vec2(mod(p.x + camera_center.x * 0.19, 260.0) - 130.0, p.y - 236.0);
	float opening = arch_distance(q, 104.0);
	float silhouette = smoothstep(-1.0, 1.0, opening) * smoothstep(130.0, 146.0, p.y);
	float ledge = exp(-abs(p.y - 152.0) * 0.19) * silhouette;
	float rim = exp(-abs(opening - 6.0) * 0.12);
	float seams = smoothstep(0.90, 0.99, cos(q.y * 0.123 + floor(p.x / 130.0))) * silhouette;
	vec3 stone = vec3(0.071, 0.103, 0.118);
	stone += vec3(0.075, 0.085, 0.088) * (rim * 0.58 + ledge * 0.55 + seams * 0.16);
	return vec4(stone, fade * silhouette * 0.92);
}

vec4 grotto(vec2 p) {
	float fade = smoothstep(3180.0, 3460.0, p.x) * (1.0 - smoothstep(4010.0, 4230.0, p.x));
	float x = p.x + camera_center.x * 0.065;
	float cell = floor(x / 91.0);
	float drip = max(0.0, 1.0 - abs(fract(x / 91.0) - 0.5) * (2.0 + hash_cell(cell) * 5.0));
	float roof = 156.0 + sin(x * 0.018) * 32.0 + sin(x * 0.039) * 13.0 + drip * (24.0 + hash_cell(cell) * 65.0);
	float rock = 1.0 - smoothstep(roof - 3.0, roof + 3.0, p.y);
	float pool = 0.54 + 0.46 * exp(-abs(p.y - 460.0) * 0.005);
	float strata = sin(p.y * 0.044 + sin(x * 0.011) * 1.6 + cos(x * 0.029));
	vec3 water_light = vec3(0.093, 0.187, 0.211);
	vec3 col = water_light * pool * (0.69 + 0.22 * strata);
	col += vec3(0.025, 0.055, 0.057) * exp(-abs(p.y - roof) * 0.026);
	col = mix(col, vec3(0.029, 0.055, 0.068), rock * 0.9);
	float bounce = max(0.0, sin(x * 0.046 + p.y * 0.028 + TIME * 0.70));
	col += vec3(0.032, 0.071, 0.090) * bounce * bounce * detail * exp(-abs(p.y - 397.0) * 0.013);
	return vec4(col, fade * 0.97);
}

vec4 sanctuary(vec2 p) {
	float fade = smoothstep(4080.0, 4415.0, p.x);
	float light = exp(-length(vec2((p.x - 4500.0) * 0.005, (p.y - 136.0) * 0.0037)));
	vec3 col = mix(vec3(0.081, 0.103, 0.116), vec3(0.36, 0.246, 0.166), light);
	float tower_x = abs(mod(p.x + camera_center.x * 0.11, 186.0) - 93.0);
	float tower_cap = 116.0 + tower_x * 0.65;
	float tower = (1.0 - smoothstep(21.0, 23.0, tower_x)) * smoothstep(tower_cap - 2.0, tower_cap + 2.0, p.y);
	float molding = exp(-abs(tower_x - 19.0) * 0.34) + exp(-abs(mod(p.y, 56.0) - 4.0) * 0.38);
	col = mix(col, vec3(0.089, 0.085, 0.080) + vec3(0.123, 0.090, 0.052) * molding, tower);
	return vec4(col, fade * 0.87);
}

void fragment() {
	vec2 point = camera_center + (UV - vec2(0.5)) * camera_span;
	if (point.x < 1980.0) {
		COLOR = vec4(0.0);
	} else if (point.x < 3180.0) {
		COLOR = viaduct(point);
	} else if (point.x < 4080.0) {
		vec4 near_rocks = grotto(point);
		vec4 old_bridge = viaduct(point);
		COLOR = mix(old_bridge, near_rocks, near_rocks.a);
	} else {
		vec4 chamber = grotto(point);
		vec4 temple = sanctuary(point);
		COLOR = mix(chamber, temple, temple.a);
	}
}
