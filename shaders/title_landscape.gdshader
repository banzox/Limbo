shader_type canvas_item;
render_mode unshaded;

float hash_cell(float x) {
	return fract(sin(x * 127.13 + 19.4) * 43758.5453);
}

float ridge(vec2 p, float row, float scale) {
	float ground = row + sin(p.x * 2.6 * scale) * 0.055 + sin(p.x * 6.7 * scale) * 0.018;
	vec2 q = vec2(p.x * 17.0 * scale, p.y);
	float cell = floor(q.x);
	float h = hash_cell(cell + row * 127.0);
	float dy = ground - q.y;
	float bend = (h - 0.56) * dy * 0.85;
	float tree_x = abs(fract(q.x) - 0.5 + bend);
	float trunk = step(tree_x, 0.022 + h * 0.058) * step(dy, 0.13 + h * 0.17) * step(0.0, dy);
	float crown = length(vec2((tree_x - 0.024 * sin(dy * 480.0)) * (0.29 + h * 0.12), (dy - 0.13 - h * 0.12) * 0.65));
	return max(smoothstep(ground - 0.002, ground + 0.002, q.y),
		max(trunk, (1.0 - smoothstep(0.039, 0.043, crown)) * step(0.0, dy)));
}

void fragment() {
	vec2 uv = UV;
	vec2 p = vec2(uv.x * 1.6, uv.y);
	vec2 center = vec2(1.18, 0.36);
	float d = distance(p, center);
	float mist = exp(-d * 3.2);
	vec3 col = mix(vec3(0.023, 0.043, 0.051), vec3(0.25, 0.32, 0.29), mist);
	col += vec3(0.24, 0.16, 0.08) * exp(-abs(d - 0.234) * 23.0);
	col = mix(col, vec3(0.81, 0.66, 0.41), (1.0 - smoothstep(0.001, 0.004, abs(d - 0.234))) * 0.86);
	col = mix(col, vec3(0.08, 0.12, 0.13), ridge(p, 0.67, 0.8) * 0.65);
	col = mix(col, vec3(0.052, 0.087, 0.09), ridge(p + vec2(0.14, 0.0), 0.76, 1.3) * 0.92);
	col = mix(col, vec3(0.025, 0.047, 0.053), ridge(p + vec2(0.53, 0.0), 0.89, 0.86));
	col *= mix(0.43, 1.0, smoothstep(0.08, 0.66, uv.x));
	col += (hash_cell(dot(FRAGCOORD.xy, vec2(0.71, 2.06))) - 0.5) * 0.02;
	COLOR = vec4(col, 1.0);
}
