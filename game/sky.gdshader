shader_type sky;
// The plain or painted sky, then the sun, then clouds drifting in front.

uniform vec3 top_color : source_color;
uniform vec3 horizon_color : source_color;
uniform vec3 below_color : source_color;
uniform sampler2D sides : source_color, filter_linear, repeat_enable;
uniform sampler2D overhead : source_color, filter_linear, repeat_disable, hint_default_transparent;
uniform sampler2D sun : source_color, filter_linear, repeat_disable, hint_default_transparent;
uniform sampler2D clouds : source_color, filter_linear, repeat_enable, hint_default_transparent;
uniform bool painted = false;
uniform float turn = 0.0;
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform float sun_size = 0.28;
uniform float cloud_speed = 0.0;
// How far sky_top.png reaches down from straight up. The templates match this.
const float TOP_REACH = radians(40.0);

vec3 over(vec3 under, vec4 paint) {
	return mix(under, paint.rgb, paint.a);
}

void sky() {
	// around: 0 in the middle of the picture, more to the right. down: 0 is straight up.
	float around = atan(EYEDIR.x, -EYEDIR.z);
	float down = acos(clamp(EYEDIR.y, -1.0, 1.0));
	vec3 color;
	if (painted) {
		color = textureLod(sides, vec2((around - turn) / TAU + 0.5, down / PI), 0.0).rgb;
	} else if (EYEDIR.y >= 0.0) {
		color = mix(top_color, horizon_color, pow(down / (PI * 0.5), 6.67));
	} else {
		color = mix(below_color, horizon_color, pow(2.0 - down / (PI * 0.5), 50.0));
	}
	if (down < TOP_REACH) {
		vec2 spot = vec2(sin(around - turn), cos(around - turn)) * down / TOP_REACH;
		color = over(color, textureLod(overhead, spot * 0.5 + 0.5, 0.0));
	}
	// The sun is a flat picture facing you.
	float facing = dot(EYEDIR, sun_direction);
	if (facing > 0.0) {
		vec3 right = normalize(cross(sun_direction, abs(sun_direction.y) > 0.999 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0)));
		vec3 up = cross(right, sun_direction);
		vec2 spot = vec2(dot(EYEDIR, right), -dot(EYEDIR, up)) / facing / (2.0 * tan(sun_size * 0.5));
		if (max(abs(spot.x), abs(spot.y)) < 0.5) {
			color = over(color, textureLod(sun, spot + 0.5, 0.0));
		}
	}
	if (!AT_CUBEMAP_PASS) {
		color = over(color, textureLod(clouds, vec2((around - TIME * cloud_speed) / TAU + 0.5, down / PI), 0.0));
	}
	COLOR = color;
}
