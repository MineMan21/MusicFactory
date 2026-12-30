#include "sound_font.h"

#include <godot_cpp/classes/file_access.hpp>
#include <godot_cpp/core/class_db.hpp>

#include <vector>

#define TSF_IMPLEMENTATION
#define TSF_STATIC
#define TSF_NO_STDIO
#include "../thirdparty/tsf.h"

using namespace godot;

// tsf_reset() fades voices out, which would leak into the next render.
static void stop_all_voices(tsf *p_font) {
	for (int i = 0; i < p_font->voiceNum; i++) {
		tsf_voice_kill(&p_font->voices[i]);
	}
}

SoundFont::~SoundFont() {
	if (font) {
		tsf_close(font);
	}
}

Error SoundFont::load_file(const String &p_path) {
	const PackedByteArray bytes = FileAccess::get_file_as_bytes(p_path);
	if (bytes.is_empty()) {
		return ERR_FILE_CANT_OPEN;
	}
	tsf *loaded = tsf_load_memory(bytes.ptr(), (int)bytes.size());
	if (!loaded) {
		return ERR_FILE_CORRUPT;
	}
	if (font) {
		tsf_close(font);
	}
	font = loaded;
	return OK;
}

TypedArray<Dictionary> SoundFont::get_presets() const {
	TypedArray<Dictionary> out;
	for (int i = 0; font && i < font->presetNum; i++) {
		Dictionary d;
		d["bank"] = font->presets[i].bank;
		d["preset"] = font->presets[i].preset;
		d["name"] = String::utf8(font->presets[i].presetName);
		out.push_back(d);
	}
	return out;
}

PackedVector2Array SoundFont::render_note(int p_bank, int p_preset, int p_key, double p_hold_seconds, double p_max_seconds, int p_mix_rate, float p_velocity) {
	PackedVector2Array out;
	ERR_FAIL_NULL_V_MSG(font, out, "No soundfont loaded.");
	ERR_FAIL_COND_V(p_mix_rate <= 0 || p_max_seconds <= 0.0, out);
	const int index = tsf_get_presetindex(font, p_bank, p_preset);
	if (index < 0) {
		return out;
	}
	stop_all_voices(font);
	tsf_set_output(font, TSF_STEREO_INTERLEAVED, p_mix_rate, 0.0f);
	tsf_note_on(font, index, p_key, p_velocity);
	if (tsf_active_voice_count(font) == 0) {
		return out;
	}
	const int64_t hold = (int64_t)(p_hold_seconds * p_mix_rate);
	const int64_t limit = (int64_t)(p_max_seconds * p_mix_rate);
	std::vector<float> data;
	int64_t done = 0;
	bool released = false;
	while (done < limit && tsf_active_voice_count(font) > 0) {
		int64_t count = MIN((int64_t)512, limit - done);
		if (!released) {
			if (done >= hold) {
				tsf_note_off(font, index, p_key);
				released = true;
			} else {
				count = MIN(count, hold - done);
			}
		}
		data.resize((done + count) * 2);
		tsf_render_float(font, data.data() + done * 2, (int)count, 0);
		done += count;
	}
	// If the limit cut the note short, fade the end so it doesn't click.
	if (tsf_active_voice_count(font) > 0) {
		const int64_t fade = MIN(done, (int64_t)(p_mix_rate / 100));
		for (int64_t i = 0; i < fade; i++) {
			const float g = (float)i / (float)fade;
			data[(done - 1 - i) * 2] *= g;
			data[(done - 1 - i) * 2 + 1] *= g;
		}
	}
	stop_all_voices(font);
	out.resize(done);
	Vector2 *dst = out.ptrw();
	for (int64_t i = 0; i < done; i++) {
		dst[i] = Vector2(data[i * 2], data[i * 2 + 1]);
	}
	return out;
}

void SoundFont::_bind_methods() {
	ClassDB::bind_method(D_METHOD("load_file", "path"), &SoundFont::load_file);
	ClassDB::bind_method(D_METHOD("get_presets"), &SoundFont::get_presets);
	ClassDB::bind_method(D_METHOD("render_note", "bank", "preset", "key", "hold_seconds", "max_seconds", "mix_rate", "velocity"), &SoundFont::render_note, DEFVAL(1.0f));
}
