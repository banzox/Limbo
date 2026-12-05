shader_type canvas_item;

uniform float sway_speed : hint_range(0.1, 6.0) = 1.65;
uniform float sway_strength : hint_range(0.0, 24.0) = 5.5;
uniform float max_height : hint_range(8.0, 220.0) = 36.0;
uniform float phase_offset = 0.0;
uniform float hang_down : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	float root_dist = hang_down > 0.5 ? max(0.0, VERTEX.y) : max(0.0, -VERTEX.y);
	float weight = pow(clamp(root_dist / max_height, 0.0, 1.0), 1.55);
	float world_phase = (MODEL_MATRIX[3].x * 0.025) + phase_offset;
	float gust = sin(TIME * sway_speed + world_phase) * 0.72 + sin(TIME * sway_speed * 2.3 + world_phase * 1.7) * 0.28;
	VERTEX.x += gust * sway_strength * weight;
}
