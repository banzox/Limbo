shader_type canvas_item;
render_mode blend_add;

uniform vec4 ray_color : source_color = vec4(1.0, 0.86, 0.64, 0.22);
uniform float tilt : hint_range(-1.2, 1.2) = -0.35;
uniform float ray_density : hint_range(2.0, 24.0) = 9.0;
uniform float speed : hint_range(0.0, 2.0) = 0.35;
uniform float intensity : hint_range(0.0, 2.0) = 1.0;

void fragment() {
	float shifted_x = UV.x + UV.y * tilt;
	float r1 = sin(shifted_x * ray_density * 6.2831 + TIME * speed) * 0.5 + 0.5;
	float r2 = sin(shifted_x * ray_density * 11.4 - TIME * speed * 0.7 + 1.5) * 0.5 + 0.5;
	float beam = pow(r1 * 0.65 + r2 * 0.35, 2.1);

	float edge_fade = smoothstep(0.0, 0.22, UV.x) * (1.0 - smoothstep(0.78, 1.0, UV.x));
	float v_fade = smoothstep(0.0, 0.14, UV.y) * (1.0 - smoothstep(0.45, 1.0, UV.y));
	float alpha = beam * edge_fade * v_fade * ray_color.a * intensity;
	COLOR = vec4(ray_color.rgb * alpha, alpha);
}
