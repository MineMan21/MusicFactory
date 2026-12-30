shader_type spatial;
render_mode specular_disabled, diffuse_lambert_wrap;
// Pastel ground in slanted crayon strokes. The building grid fades in on demand.

uniform vec3 wax_color : source_color = vec3(0.62, 0.86, 0.66);
uniform vec3 paper : source_color = vec3(0.98, 0.97, 0.90);
uniform vec3 grid_color : source_color = vec3(0.42, 0.45, 0.70);
uniform float grid_size = 2.0;
uniform float grid_strength : hint_range(0.0, 1.0) = 0.0;
varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	float fade = clamp(1.0 - length(fwidth(p)) * 6.0, 0.0, 1.0);
	float strokes = grain(vec2(p.x * 1.2 + p.y * 0.5, p.y * 9.0 - p.x * 3.0));
	float wax = 0.55 + 0.5 * mix(0.5, strokes, fade) + 0.12 * (grain(p * 0.15) - 0.5);
	ALBEDO = mix(paper, wax_color, clamp(wax, 0.0, 1.0));
	// Lines run along cell edges, half a cell from where buildings sit.
	vec2 cell = abs(fract(p / grid_size) - 0.5) * grid_size;
	float line = 1.0 - smoothstep(0.03, 0.03 + fwidth(p.x) + fwidth(p.y), min(cell.x, cell.y));
	ALBEDO = mix(ALBEDO, grid_color, line * grid_strength * 0.6);
}
