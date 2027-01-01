#include "pipe_queue.h"

#include <algorithm>

using namespace godot;

void PipeQueue::setup(float p_stride, float p_spacing, const PackedVector3Array &p_points, const PackedFloat32Array &p_distances) {
	ERR_FAIL_COND(p_points.size() < 2 || p_points.size() != p_distances.size());
	stride = p_stride;
	spacing = p_spacing;
	points.assign(p_points.ptr(), p_points.ptr() + p_points.size());
	distances.assign(p_distances.ptr(), p_distances.ptr() + p_distances.size());
	length = distances.back();
	Vector3 low = points[0], high = points[0];
	for (const Vector3 &p : points) {
		low = low.min(p);
		high = high.max(p);
	}
	middle = (low + high) * 0.5;
	reach = (high - low).length() * 0.5;
}

void PipeQueue::advance() {
	for (Item &item : items) {
		item.last = item.place;
		item.place += stride;
	}
}

void PipeQueue::settle() {
	float limit = length;
	for (Item &item : items) {
		item.place = std::min(item.place, limit);
		limit = item.place - spacing;
	}
}

int PipeQueue::take() {
	ERR_FAIL_COND_V(items.empty(), -1);
	int look = items.front().look;
	items.erase(items.begin());
	taken++;
	return look;
}

bool PipeQueue::insert(int p_look) {
	float place = stride;
	if (!items.empty())
		place = std::min(place, items.back().place - spacing);
	place = std::min(place, length);
	if (place < 0)
		return false;
	items.push_back({ p_look, place, place - stride });
	return true;
}

PackedInt32Array PipeQueue::get_looks() const {
	PackedInt32Array out;
	out.resize(items.size());
	for (size_t i = 0; i < items.size(); i++)
		out.set(i, items[i].look);
	return out;
}

PackedFloat32Array PipeQueue::get_places() const {
	PackedFloat32Array out;
	out.resize(items.size());
	for (size_t i = 0; i < items.size(); i++)
		out.set(i, items[i].place);
	return out;
}

void PipeQueue::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "stride", "spacing", "points", "distances"), &PipeQueue::setup);
	ClassDB::bind_method(D_METHOD("advance"), &PipeQueue::advance);
	ClassDB::bind_method(D_METHOD("settle"), &PipeQueue::settle);
	ClassDB::bind_method(D_METHOD("has_arrival"), &PipeQueue::has_arrival);
	ClassDB::bind_method(D_METHOD("front_look"), &PipeQueue::front_look);
	ClassDB::bind_method(D_METHOD("take"), &PipeQueue::take);
	ClassDB::bind_method(D_METHOD("insert", "look"), &PipeQueue::insert);
	ClassDB::bind_method(D_METHOD("is_backed_up"), &PipeQueue::is_backed_up);
	ClassDB::bind_method(D_METHOD("size"), &PipeQueue::size);
	ClassDB::bind_method(D_METHOD("get_taken"), &PipeQueue::get_taken);
	ClassDB::bind_method(D_METHOD("get_looks"), &PipeQueue::get_looks);
	ClassDB::bind_method(D_METHOD("get_places"), &PipeQueue::get_places);
}
