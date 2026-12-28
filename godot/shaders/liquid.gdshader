shader_type canvas_item;
render_mode unshaded;

// Additive kernels produce one continuous surface when parcels join. Shape
// the specular rim from the local density gradient and shade the thicker belly.
void fragment() {
	vec2 d = TEXTURE_PIXEL_SIZE * 1.4;
	vec2 center = texture(TEXTURE, UV).rg;
	float density = center.r;
	float left = texture(TEXTURE, UV - vec2(d.x, 0.0)).r;
	float right = texture(TEXTURE, UV + vec2(d.x, 0.0)).r;
	float top = texture(TEXTURE, UV - vec2(0.0, d.y)).r;
	float base = texture(TEXTURE, UV + vec2(0.0, d.y)).r;
	vec3 normal = normalize(vec3(left - right, top - base, 0.18));
	float reflection = max(0.0, dot(normal, normalize(vec3(-0.42, -0.56, 0.71))));
	float warmth = clamp(center.g / max(0.001, density), 0.0, 1.0);
	float body = smoothstep(0.16, 0.55, density);
	vec3 honey = mix(vec3(0.69, 0.225, 0.006), vec3(1.0, 0.62, 0.018), body);
	honey += vec3(0.10, 0.18, 0.07) * warmth;
	honey += vec3(0.24, 0.23, 0.13) * reflection;
	honey = mix(honey, vec3(1.0, 1.0, 0.83), smoothstep(0.83, 0.99, reflection));
	float edge = smoothstep(0.105, 0.195, density);
	float shadow = smoothstep(0.04, 0.21, top);
	COLOR = vec4(mix(vec3(0.40, 0.13, 0.015), honey, edge), max(edge, shadow * 0.64));
}
