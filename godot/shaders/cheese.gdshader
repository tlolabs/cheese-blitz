shader_type canvas_item;
render_mode unshaded;

// The one-texel border is empty. Red = remaining layers, green = heat,
// blue = the fraction of the active layer that has already become liquid.
uniform sampler2D field : filter_nearest, repeat_disable;
uniform float side = 20.0;
uniform float layers = 1.0;
uniform float clock_time = 0.0;

float box_distance(vec2 p, vec2 extent, float r) {
	vec2 d = abs(p) - extent + vec2(r);
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - r;
}

void fragment() {
	vec2 tile = UV * side;
	vec2 step_uv = vec2(1.0 / (side + 2.0));
	vec2 sample_uv = (floor(tile) + vec2(1.5)) * step_uv;
	vec3 state = texture(field, sample_uv).rgb;
	vec2 local = fract(tile);
	float hot = state.g;
	float damage = 1.0 - state.r;
	float melt = state.b;
	float final_layer = 1.0 - step(1.5, state.r * layers);
	float sag = melt * final_layer;
	float aa = max(fwidth(tile.x) * 0.66, 0.008);
	float outer = box_distance(UV - vec2(0.5), vec2(0.5), 0.029) * side;
	float mask = 1.0 - smoothstep(-aa, aa, outer);
	vec2 p = local - vec2(0.5, 0.5 + sag * 0.26);
	p.x += hot * 0.03 * sin(14.0 * tile.y - clock_time * 8.0);
	float dist = box_distance(p, vec2(0.50 - 0.32 * sag, 0.5 - 0.27 * sag), 0.10 + 0.08 * sag);
	vec2 offset = vec2(0.0, melt * (0.025 + 0.03 * sin(tile.x * 6.3))) / side;
	vec3 cheese = texture(TEXTURE, UV - offset).rgb;
	cheese = mix(cheese, vec3(1.0, 0.96, 0.55), 0.12 * (1.0 - UV.y));
	cheese *= vec3(1.0, 1.0 - UV.y * 0.09, 1.0);
	cheese = mix(cheese, vec3(0.68, 0.19, 0.025), damage * 0.64);
	// Thin scores, light bevel and shadow on the newly exposed cut sides.
	float line = 1.0 - smoothstep(0.015, 0.035 + aa, abs(dist));
	cheese = mix(cheese, vec3(0.67, 0.30, 0.015), 0.25 * line);
	cheese += vec3(0.13, 0.13, 0.17) * (1.0 - smoothstep(0.008, 0.035 + aa, abs(dist + 0.064)));
	vec2 dir = step(vec2(0.5), local) * 2.0 - vec2(1.0);
	float left_right = texture(field, sample_uv + vec2(step_uv.x * dir.x, 0.0)).r;
	float top_bottom = texture(field, sample_uv + vec2(0.0, step_uv.y * dir.y)).r;
	vec2 bevel = smoothstep(vec2(0.39), vec2(0.49), abs(local - vec2(0.5)));
	bevel *= vec2(1.0) - step(vec2(0.01), vec2(left_right, top_bottom));
	float lighting = -dot(dir * vec2(0.67, 1.0), bevel);
	cheese = mix(cheese, vec3(1.0, 0.99, 0.67), clamp(lighting, 0.0, 1.0));
	cheese = mix(cheese, vec3(0.79, 0.32, 0.015), clamp(-lighting * 0.9, 0.0, 1.0));
	if (damage > 0.12) {
		float split = abs(p.x - 0.26 * p.y - 0.085 * abs(fract(p.y * 3.0) - 0.5) * 2.0);
		cheese = mix(cheese, vec3(0.48, 0.18, 0.02), (1.0 - smoothstep(0.01, 0.035 + aa, split)) * (1.0 - smoothstep(0.17, 0.34, p.y)) * 0.84);
	}
	float center = 1.0 - smoothstep(0.10, 0.63, length(p));
	cheese = mix(cheese, vec3(1.0, 0.35, 0.018), clamp(hot * (0.54 + center * 0.52), 0.0, 1.0));
	cheese += vec3(0.14, 0.41, 0.20) * center * smoothstep(0.54, 0.95, hot);
	if (sag > 0.0) {
		mask *= 1.0 - smoothstep(-aa, aa, dist);
		cheese += vec3(0.15, 0.23, 0.27) * (1.0 - smoothstep(0.0, 0.10, abs(dist + 0.065))) * hot;
	}
	if (state.r < 0.01) {
		float edge = step(0.01, top_bottom) * (1.0 - step(0.5, local.y));
		float lip = edge * (1.0 - smoothstep(0.08, 0.15, local.y));
		cheese = mix(vec3(0.21, 0.07, 0.01), vec3(0.91, 0.46, 0.015), lip);
		mask *= max(lip, edge * 0.50 * (1.0 - smoothstep(0.0, 0.34, local.y)));
	}
	COLOR = vec4(cheese, mask);
}
