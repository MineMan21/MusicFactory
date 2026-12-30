#include "timing_probe.h"

#include <godot_cpp/core/class_db.hpp>

#include <algorithm>

using namespace godot;

static constexpr int64_t MATCH_FRAMES = 4096;

// Comparing the change between frames, not the level, favours each note's sharp
// attack over its steady tone, which looks alike one cycle earlier or later.
static std::vector<Vector2> sharpen(const Vector2 *p_from, int64_t p_count) {
	std::vector<Vector2> out(p_from, p_from + p_count);
	for (int pass = 0; pass < 2; pass++) {
		for (int64_t i = p_count - 1; i > 0; i--) {
			out[i] -= out[i - 1];
		}
	}
	return out;
}

void TimingProbe::set_recording(const PackedVector2Array &p_frames) {
	recording.assign(p_frames.ptr(), p_frames.ptr() + p_frames.size());
}

// Eight running totals let the compiler use SIMD, which is several times faster.
static double similarity(const Vector2 *p_a, const Vector2 *p_b, int64_t p_count) {
	float sums[8] = {};
	int64_t i = 0;
	for (; i + 4 <= p_count; i += 4) {
		for (int k = 0; k < 4; k++) {
			sums[k * 2] += p_a[i + k].x * p_b[i + k].x;
			sums[k * 2 + 1] += p_a[i + k].y * p_b[i + k].y;
		}
	}
	double total = 0.0;
	for (float sum : sums) {
		total += sum;
	}
	for (; i < p_count; i++) {
		total += p_a[i].dot(p_b[i]);
	}
	return total;
}

Vector2 TimingProbe::find(const PackedVector2Array &p_sound, int64_t p_from, int64_t p_to) const {
	const int64_t length = MIN(MATCH_FRAMES, (int64_t)p_sound.size());
	const int64_t first = MAX((int64_t)0, p_from);
	const int64_t last = MIN(p_to, (int64_t)recording.size() - length);
	if (length == 0 || last < first) {
		return Vector2(-1, 0);
	}
	const std::vector<Vector2> sound = sharpen(p_sound.ptr(), length);
	const std::vector<Vector2> heard = sharpen(recording.data() + first, last - first + length);
	double energy = 0.0;
	for (const Vector2 &v : sound) {
		energy += v.dot(v);
	}
	double best = -1.0;
	int64_t best_at = 0;
	for (int64_t at = 0; at <= last - first; at++) {
		const double sum = similarity(&heard[at], sound.data(), length);
		if (sum > best) {
			best = sum;
			best_at = at;
		}
	}
	if (energy <= 0.0) {
		return Vector2(-1, 0);
	}
	return Vector2(first + best_at - p_from, best / energy);
}

PackedVector2Array TimingProbe::get_recording() const {
	PackedVector2Array out;
	out.resize(recording.size());
	std::copy(recording.begin(), recording.end(), out.ptrw());
	return out;
}

void TimingProbe::add(const PackedVector2Array &p_sound, int64_t p_at, float p_gain) {
	for (int64_t i = 0; i < p_sound.size(); i++) {
		if (p_at + i >= 0 && p_at + i < (int64_t)recording.size()) {
			recording[p_at + i] += p_sound[i] * p_gain;
		}
	}
}

float TimingProbe::peak(int64_t p_from, int64_t p_to) const {
	float out = 0.0f;
	for (int64_t i = MAX((int64_t)0, p_from); i < MIN(p_to, (int64_t)recording.size()); i++) {
		out = MAX(out, MAX(ABS(recording[i].x), ABS(recording[i].y)));
	}
	return out;
}

void TimingProbe::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_recording", "frames"), &TimingProbe::set_recording);
	ClassDB::bind_method(D_METHOD("get_recording"), &TimingProbe::get_recording);
	ClassDB::bind_method(D_METHOD("find", "sound", "from", "to"), &TimingProbe::find);
	ClassDB::bind_method(D_METHOD("add", "sound", "at", "gain"), &TimingProbe::add);
	ClassDB::bind_method(D_METHOD("peak", "from", "to"), &TimingProbe::peak);
}
