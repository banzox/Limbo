shader_type canvas_item;

uniform vec4 fog_color : source_color = vec4(0.55, 0.62, 0.74, 0.26);
uniform float density : hint_range(0.0, 1.5) = 0.65;
uniform float speed_x : hint_range(-0.5, 0.5) = 0.035;
uniform float scale_x : hint_range(0.5, 16.0) = 4.2;
uniform float scale_y : hint_range(0.5, 12.0) = 2.6;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm3(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 3; i++) {
		v += amp * vnoise(p);
		p *= 2.03;
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv_a = vec2(UV.x * scale_x + TIME * speed_x, UV.y * scale_y);
	vec2 uv_b = vec2(UV.x * scale_x * 1.4 - TIME * speed_x * 0.6, UV.y * scale_y * 1.3 + 4.1);
	float n = fbm3(uv_a) * 0.65 + fbm3(uv_b) * 0.35;
	float vert_fade = smoothstep(0.0, 0.32, UV.y) * (1.0 - smoothstep(0.58, 1.0, UV.y));
	float alpha = smoothstep(0.28, 0.85, n) * vert_fade * fog_color.a * density;
	COLOR = vec4(fog_color.rgb, clamp(alpha, 0.0, 1.0));
}
