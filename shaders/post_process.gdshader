shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform float vignette_strength : hint_range(0.0, 1.2) = 0.48;
uniform float grain_strength : hint_range(0.0, 0.12) = 0.028;
uniform float chromatic_strength : hint_range(0.0, 0.008) = 0.0014;
uniform float bloom_strength : hint_range(0.0, 1.2) = 0.28;
uniform float underwater : hint_range(0.0, 1.0) = 0.0;
uniform float bloom_threshold : hint_range(0.3, 0.95) = 0.62;
uniform vec4 accent_tint : source_color = vec4(1.0, 0.93, 0.85, 1.0);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	uv.x += sin(uv.y * 26.0 + TIME * 2.7) * 0.0017 * underwater;
	vec2 centered = uv - vec2(0.5);
	float dist = length(centered);

	// Edge-weighted subtle chromatic aberration
	vec3 col;
	if (chromatic_strength > 0.00005) {
		vec2 ca_off = centered * dist * chromatic_strength * 2.2;
		col.r = texture(screen_texture, uv + ca_off).r;
		col.g = texture(screen_texture, uv).g;
		col.b = texture(screen_texture, uv - ca_off).b;
	} else {
		col = texture(screen_texture, uv).rgb;
	}

	// Mobile-friendly 4-tap soft bloom
	if (bloom_strength > 0.001) {
		vec2 px = SCREEN_PIXEL_SIZE * 4.5;
		vec3 s1 = texture(screen_texture, uv + vec2(px.x, px.y)).rgb;
		vec3 s2 = texture(screen_texture, uv + vec2(-px.x, px.y)).rgb;
		vec3 s3 = texture(screen_texture, uv + vec2(px.x, -px.y)).rgb;
		vec3 s4 = texture(screen_texture, uv + vec2(-px.x, -px.y)).rgb;
		vec3 blur_col = (s1 + s2 + s3 + s4) * 0.25;
		float luma = dot(blur_col, vec3(0.299, 0.587, 0.114));
		float mask = smoothstep(bloom_threshold, 1.0, luma);
		col += blur_col * mask * bloom_strength;
	}

	col *= mix(accent_tint.rgb, vec3(0.64, 0.96, 1.11), underwater * 0.72);
	col += vec3(0.008, 0.033, 0.042) * underwater;

	// Film grain
	if (grain_strength > 0.0005) {
		float n = hash12(FRAGCOORD.xy + vec2(fract(TIME) * 193.7, fract(TIME * 0.73) * 317.1)) - 0.5;
		col += n * grain_strength;
	}

	// Atmospheric vignette
	float vig = 1.0 - smoothstep(0.32, 0.84, dist) * vignette_strength;
	col *= clamp(vig, 0.12, 1.0);

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
