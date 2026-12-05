shader_type canvas_item;

uniform vec4 shallow_color : source_color = vec4(0.09, 0.16, 0.24, 0.62);
uniform vec4 deep_color : source_color = vec4(0.03, 0.06, 0.11, 0.84);
uniform vec4 rim_color : source_color = vec4(0.72, 0.86, 0.96, 0.65);
uniform vec4 caustic_color : source_color = vec4(0.55, 0.78, 0.92, 0.18);
uniform float time_scale : hint_range(0.1, 4.0) = 1.1;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i + vec2(0.0, 0.0)), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	float t = TIME * time_scale;
	float ripple = sin(UV.x * 28.0 + t * 2.2) * 0.008 + cos(UV.x * 13.0 - t * 1.4) * 0.006;
	float depth_t = clamp(UV.y + ripple, 0.0, 1.0);

	vec4 base_col = mix(shallow_color, deep_color, smoothstep(0.0, 0.85, depth_t));

	// Dual-layer animated underwater caustics strongest near surface
	float c1 = vnoise(vec2(UV.x * 16.0 + t * 0.45, UV.y * 5.0 - t * 0.25));
	float c2 = vnoise(vec2(UV.x * 22.0 - t * 0.35, UV.y * 7.0 + t * 0.3));
	float caustic = smoothstep(0.58, 0.92, c1 * c2 * 2.2) * (1.0 - smoothstep(0.08, 0.72, UV.y));

	vec3 final_rgb = base_col.rgb + caustic_color.rgb * caustic * caustic_color.a * 2.4;
	// Soft surface meniscus glow
	float meniscus = 1.0 - smoothstep(0.0, 0.045, max(0.0, UV.y));
	final_rgb = mix(final_rgb, rim_color.rgb, meniscus * 0.48);

	COLOR = vec4(final_rgb, base_col.a);
}
