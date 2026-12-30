#pragma once
// Turns SF2 notes into plain samples ahead of time, so nothing is synthesised
// while the game plays. Rendering holds the note for as long as asked, so the
// soundfont's sustain loops and release are baked in.

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/typed_array.hpp>

struct tsf;

class SoundFont : public godot::RefCounted {
	GDCLASS(SoundFont, godot::RefCounted)
	tsf *font = nullptr;

protected:
	static void _bind_methods();

public:
	~SoundFont();
	// Returns OK, or an error if the file is missing or isn't a soundfont.
	godot::Error load_file(const godot::String &p_path);
	// [{ "bank": int, "preset": int, "name": String }, ...]
	godot::TypedArray<godot::Dictionary> get_presets() const;
	// Empty if the preset is missing or silent on that key.
	godot::PackedVector2Array render_note(int p_bank, int p_preset, int p_key, double p_hold_seconds, double p_max_seconds, int p_mix_rate, float p_velocity);
};
