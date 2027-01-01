#pragma once
// The Murmurs inside one pipe: a colour number and a distance each, and nothing
// else. Moving thousands of them is a few additions per step.

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/ref.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

#include <vector>

class PipeQueue : public godot::RefCounted {
	GDCLASS(PipeQueue, godot::RefCounted)

protected:
	static void _bind_methods();

public:
	struct Item {
		int look;
		float place, last;
	};
	// Front of the queue first.
	std::vector<Item> items;
	float stride = 0, spacing = 0, length = 0;
	// How many have ever left. Tells individuals apart when drawing.
	int taken = 0;
	// The pipe's curve, and a ball that contains all of it.
	std::vector<godot::Vector3> points;
	std::vector<float> distances;
	godot::Vector3 middle;
	float reach = 0;

	void setup(float p_stride, float p_spacing, const godot::PackedVector3Array &p_points, const godot::PackedFloat32Array &p_distances);
	void advance();
	// Lines up whatever couldn't leave.
	void settle();
	bool has_arrival() const { return !items.empty() && items.front().place >= length; }
	int front_look() const { return items.empty() ? -1 : items.front().look; }
	int take();
	bool insert(int p_look);
	// True if the front of the queue is stuck at the far end.
	bool is_backed_up() const { return !items.empty() && std::min(items.front().place, items.front().last) >= length - 0.001f; }
	int size() const { return int(items.size()); }
	int get_taken() const { return taken; }
	godot::PackedInt32Array get_looks() const;
	godot::PackedFloat32Array get_places() const;
};
