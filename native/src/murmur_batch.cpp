#include "murmur_batch.h"

#include <algorithm>
#include <cmath>

using namespace godot;

// Bigger than any Murmur, so none vanish at the edge of the screen.
static const float REACH = 0.5f;
static const double TURN = 6.283185307179586;

void MurmurBatch::setup(const PackedColorArray &p_colors, int p_greys) {
	colors = p_colors;
	greys = p_greys;
}

void MurmurBatch::set_detail(float p_near, float p_mid, float p_draw, float p_shadow, int p_near_most, int p_mid_most) {
	near_distance = p_near;
	mid_distance = p_mid;
	draw_distance = p_draw;
	shadow_distance = p_shadow;
	near_most = std::max(p_near_most, 0);
	mid_most = std::max(p_mid_most, 0);
}

void MurmurBatch::begin(const Vector3 &p_eye, const TypedArray<Plane> &p_planes, double p_beat) {
	for (auto &list : seen)
		list.clear();
	eye = p_eye;
	beat = p_beat;
	plane_count = std::min<int>(p_planes.size(), 6);
	for (int i = 0; i < plane_count; i++)
		planes[i] = p_planes[i];
}

bool MurmurBatch::can_see(const Vector3 &p_middle, float p_reach) const {
	if (eye.distance_to(p_middle) > draw_distance + p_reach)
		return false;
	for (int i = 0; i < plane_count; i++)
		if (planes[i].distance_to(p_middle) > p_reach)
			return false;
	return true;
}

void MurmurBatch::add(const Vector3 &p_at, const Vector3 &p_facing, float p_size, int p_look) {
	float far2 = eye.distance_squared_to(p_at);
	if (far2 > draw_distance * draw_distance || p_look < 0 || p_look >= colors.size())
		return;
	float outside = -1e9f;
	for (int i = 0; i < plane_count; i++)
		outside = std::max(outside, float(planes[i].distance_to(p_at)));
	// Shadows can still show when their owner is just off screen.
	bool shadow = far2 < shadow_distance * shadow_distance && outside < 3.0f;
	if (outside > REACH && !shadow)
		return;
	Seen murmur;
	murmur.at = p_at;
	float flat = std::sqrt(p_facing.x * p_facing.x + p_facing.z * p_facing.z);
	murmur.forward = flat > 0.0001f ? Vector3(p_facing.x / flat, 0, p_facing.z / flat) : Vector3(0, 0, 1);
	// Squash and stretch on the beat.
	murmur.bounce = std::sin(std::fmod(beat, 1.0) * TURN + p_look) * 0.08;
	murmur.far2 = far2;
	murmur.look = p_look;
	// Shrinks away at the very edge, instead of popping.
	float edge = (draw_distance - std::sqrt(far2)) / (draw_distance * 0.1f);
	murmur.size = p_size * std::min(edge, 1.0f);
	if (shadow)
		seen[LIST_SHADOW].push_back(murmur);
	if (outside > REACH)
		return;
	seen[far2 < near_distance * near_distance ? LIST_NEAR : far2 < mid_distance * mid_distance ? LIST_MID : LIST_FAR].push_back(murmur);
}

void MurmurBatch::add_pipe(const Ref<PipeQueue> &p_pipe, float p_fraction) {
	ERR_FAIL_COND(p_pipe.is_null());
	const PipeQueue &pipe = **p_pipe;
	if (pipe.items.empty() || !can_see(pipe.middle, pipe.reach + REACH))
		return;
	// Everyone is in order from the far end, so the curve is walked just once.
	int segment = int(pipe.points.size()) - 2;
	for (size_t i = 0; i < pipe.items.size(); i++) {
		const PipeQueue::Item &item = pipe.items[i];
		float place = item.last + (item.place - item.last) * p_fraction;
		if (place < 0)
			continue;
		while (segment > 0 && pipe.distances[segment] > place)
			segment--;
		while (segment < int(pipe.points.size()) - 2 && pipe.distances[segment + 1] < place)
			segment++;
		Vector3 a = pipe.points[segment], b = pipe.points[segment + 1];
		float span = pipe.distances[segment + 1] - pipe.distances[segment];
		Vector3 forward = (b - a).normalized();
		// Each one keeps its own spot across the pipe for the whole trip.
		int serial = pipe.taken + int(i);
		double angle = std::fmod(serial * 2.4, TURN);
		Vector3 side = forward.cross(Vector3(0, 1, 0)).normalized();
		float hop = std::fabs(std::sin(std::fmod(beat + serial * 0.13, 2.0) * TURN / 2)) * (item.look < greys ? 0.05 : 0.1);
		Vector3 at = a + (b - a) * (span > 0 ? (place - pipe.distances[segment]) / span : 0.0f);
		at += side * (std::cos(angle) * 0.08) + Vector3(0, std::sin(angle) * 0.05 + hop - 0.03, 0);
		add(at, forward, 1.0f, item.look);
	}
}

void MurmurBatch::keep_nearest(std::vector<Seen> &p_from, std::vector<Seen> &p_rest, int p_most) {
	if (int(p_from.size()) <= p_most)
		return;
	std::nth_element(p_from.begin(), p_from.begin() + p_most, p_from.end(), [](const Seen &a, const Seen &b) { return a.far2 < b.far2; });
	p_rest.insert(p_rest.end(), p_from.begin() + p_most, p_from.end());
	p_from.resize(p_most);
}

void MurmurBatch::finish() {
	keep_nearest(seen[LIST_NEAR], seen[LIST_MID], near_most);
	keep_nearest(seen[LIST_MID], seen[LIST_FAR], mid_most);
	for (int list = 0; list < 4; list++)
		while (capacity[list] < int(seen[list].size()))
			capacity[list] *= 2;
}

int MurmurBatch::get_count(int p_list) const {
	ERR_FAIL_INDEX_V(p_list, 4, 0);
	return int(seen[p_list].size());
}

int MurmurBatch::get_capacity(int p_list) const {
	ERR_FAIL_INDEX_V(p_list, 4, 0);
	return capacity[p_list];
}

PackedFloat32Array MurmurBatch::get_buffer(int p_list) const {
	PackedFloat32Array out;
	ERR_FAIL_INDEX_V(p_list, 4, out);
	out.resize(capacity[p_list] * 16);
	float *to = out.ptrw();
	const Color *color = colors.ptr();
	for (const Seen &m : seen[p_list]) {
		// Models face +Z. x = up cross z.
		float wide = m.size * (1 - m.bounce), tall = m.size * (1 + m.bounce);
		const Color &c = color[m.look];
		const float numbers[16] = {
			float(m.forward.z) * wide, 0, float(m.forward.x) * wide, float(m.at.x),
			0, tall, 0, float(m.at.y),
			float(-m.forward.x) * wide, 0, float(m.forward.z) * wide, float(m.at.z),
			c.r, c.g, c.b, 1
		};
		to = std::copy(numbers, numbers + 16, to);
	}
	std::fill(to, out.ptrw() + out.size(), 0.0f);
	return out;
}

void MurmurBatch::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "colors", "greys"), &MurmurBatch::setup);
	ClassDB::bind_method(D_METHOD("set_detail", "near", "mid", "draw", "shadow", "near_most", "mid_most"), &MurmurBatch::set_detail);
	ClassDB::bind_method(D_METHOD("begin", "eye", "planes", "beat"), &MurmurBatch::begin);
	ClassDB::bind_method(D_METHOD("can_see", "middle", "reach"), &MurmurBatch::can_see);
	ClassDB::bind_method(D_METHOD("add", "at", "facing", "size", "look"), &MurmurBatch::add);
	ClassDB::bind_method(D_METHOD("add_pipe", "pipe", "fraction"), &MurmurBatch::add_pipe);
	ClassDB::bind_method(D_METHOD("finish"), &MurmurBatch::finish);
	ClassDB::bind_method(D_METHOD("get_count", "list"), &MurmurBatch::get_count);
	ClassDB::bind_method(D_METHOD("get_capacity", "list"), &MurmurBatch::get_capacity);
	ClassDB::bind_method(D_METHOD("get_buffer", "list"), &MurmurBatch::get_buffer);
	BIND_ENUM_CONSTANT(LIST_NEAR);
	BIND_ENUM_CONSTANT(LIST_MID);
	BIND_ENUM_CONSTANT(LIST_FAR);
	BIND_ENUM_CONSTANT(LIST_SHADOW);
}
