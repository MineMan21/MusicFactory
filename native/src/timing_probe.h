#pragma once
// Finds known sounds inside a recording. Used by the timing test only.

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>

#include <vector>

class TimingProbe : public godot::RefCounted {
	GDCLASS(TimingProbe, godot::RefCounted)
	std::vector<godot::Vector2> recording;

protected:
	static void _bind_methods();

public:
	void set_recording(const godot::PackedVector2Array &p_frames);
	godot::PackedVector2Array get_recording() const;
	// Best matching start frame in [from, to] and its volume, as (frame - from, gain).
	godot::Vector2 find(const godot::PackedVector2Array &p_sound, int64_t p_from, int64_t p_to) const;
	// Adds gain * sound at a frame. Use a negative gain to remove a found sound.
	void add(const godot::PackedVector2Array &p_sound, int64_t p_at, float p_gain);
	// Loudest value left in a range.
	float peak(int64_t p_from, int64_t p_to) const;
};
