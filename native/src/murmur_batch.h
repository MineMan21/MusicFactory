#pragma once
// Collects every Murmur to draw this frame, skips the ones that can't be seen,
// and sorts the rest by distance into lists ready for the graphics card.

#include "pipe_queue.h"

#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/plane.hpp>
#include <godot_cpp/variant/typed_array.hpp>

class MurmurBatch : public godot::RefCounted {
	GDCLASS(MurmurBatch, godot::RefCounted)

	struct Seen {
		godot::Vector3 at, forward; // forward is flat and has length 1.
		float size, bounce, far2; // far2 is the distance squared.
		int look;
	};
	std::vector<Seen> seen[4];
	int capacity[4] = { 64, 64, 64, 64 };
	godot::PackedColorArray colors;
	int greys = 0;
	float near_distance = 5, mid_distance = 12, draw_distance = 120, shadow_distance = 20;
	int near_most = 48, mid_most = 300;
	godot::Vector3 eye;
	godot::Plane planes[6];
	int plane_count = 0;
	double beat = 0;

	static void keep_nearest(std::vector<Seen> &p_from, std::vector<Seen> &p_rest, int p_most);

protected:
	static void _bind_methods();

public:
	enum List {
		LIST_NEAR,
		LIST_MID,
		LIST_FAR,
		LIST_SHADOW,
	};
	void setup(const godot::PackedColorArray &p_colors, int p_greys);
	// At most near_most and mid_most get the detailed models: the closest ones.
	void set_detail(float p_near, float p_mid, float p_draw, float p_shadow, int p_near_most, int p_mid_most);
	// planes is Camera3D.get_frustum(). Empty means everything is in view.
	void begin(const godot::Vector3 &p_eye, const godot::TypedArray<godot::Plane> &p_planes, double p_beat);
	bool can_see(const godot::Vector3 &p_middle, float p_reach) const;
	void add(const godot::Vector3 &p_at, const godot::Vector3 &p_facing, float p_size, int p_look);
	// fraction: how far between the last two simulated steps.
	void add_pipe(const godot::Ref<PipeQueue> &p_pipe, float p_fraction);
	void finish();
	int get_count(int p_list) const;
	int get_capacity(int p_list) const;
	// 16 numbers each, in the order MultiMesh wants: transform, then colour.
	godot::PackedFloat32Array get_buffer(int p_list) const;
};

VARIANT_ENUM_CAST(MurmurBatch::List);
