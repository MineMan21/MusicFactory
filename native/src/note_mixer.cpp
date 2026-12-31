#include "note_mixer.h"

#include <godot_cpp/core/class_db.hpp>

using namespace godot;

bool MixerCore::push(const MixNote &p_note) {
	const uint32_t t = tail.load(std::memory_order_relaxed);
	if (t - head.load(std::memory_order_acquire) >= QUEUE) {
		return false;
	}
	p_note.sample->refs.fetch_add(1);
	queue[t & (QUEUE - 1)] = p_note;
	tail.store(t + 1, std::memory_order_release);
	return true;
}

void MixerCore::start_voice(MixNote p_note, int64_t p_now) {
	if (p_note.start < p_now) {
		// Too late to be on time: play it now, whole, and count it.
		late_notes.fetch_add(1);
		p_note.start = p_now;
	}
	if (voice_count == MAX_VOICES) {
		// Replace the voice nearest its end, which is normally the quietest.
		int victim = 0;
		int64_t least = INT64_MAX;
		for (int i = 0; i < voice_count; i++) {
			const int64_t left = (int64_t)voices[i].sample->frames.size() - voices[i].cursor;
			if (left < least) {
				least = left;
				victim = i;
			}
		}
		voices[victim].sample->refs.fetch_sub(1);
		voices[victim] = p_note;
		dropped_notes.fetch_add(1);
		return;
	}
	voices[voice_count++] = p_note;
}

void MixerCore::mix(AudioFrame *r_out, int p_frames) {
	const int64_t now = frames_mixed.load(std::memory_order_relaxed);
	const int64_t end = now + p_frames;
	for (int i = 0; i < p_frames; i++) {
		r_out[i].left = 0.0f;
		r_out[i].right = 0.0f;
	}

	const bool clearing = clear_requested.exchange(false);
	uint32_t h = head.load(std::memory_order_relaxed);
	const uint32_t t = tail.load(std::memory_order_acquire);
	while (h != t && (clearing || pending_count < MAX_PENDING)) {
		const MixNote &note = queue[h & (QUEUE - 1)];
		if (clearing) {
			note.sample->refs.fetch_sub(1);
		} else {
			pending[pending_count++] = note;
		}
		h++;
	}
	head.store(h, std::memory_order_release);

	if (clearing) {
		for (int i = 0; i < pending_count; i++) {
			pending[i].sample->refs.fetch_sub(1);
		}
		pending_count = 0;
	}

	for (int i = 0; i < pending_count;) {
		if (pending[i].start < end) {
			start_voice(pending[i], now);
			pending[i] = pending[--pending_count];
		} else {
			i++;
		}
	}

	for (int v = 0; v < voice_count;) {
		MixNote &voice = voices[v];
		const int64_t offset = voice.cursor == 0 ? voice.start - now : 0;
		const int64_t length = (int64_t)voice.sample->frames.size();
		const int64_t count = MIN((int64_t)p_frames - offset, length - voice.cursor);
		const AudioFrame *src = voice.sample->frames.data() + voice.cursor;
		AudioFrame *dst = r_out + offset;
		if (voice.emitter < 0) {
			for (int64_t i = 0; i < count; i++) {
				dst[i].left += src[i].left * voice.left;
				dst[i].right += src[i].right * voice.right;
			}
		} else {
			// Glide to the emitter's new volume over this chunk, so moving never clicks.
			const float target_left = emitter_left[voice.emitter].load(std::memory_order_relaxed);
			const float target_right = emitter_right[voice.emitter].load(std::memory_order_relaxed);
			if (voice.cursor == 0) {
				voice.emitter_left = target_left;
				voice.emitter_right = target_right;
			}
			float left = voice.emitter_left * voice.left;
			float right = voice.emitter_right * voice.right;
			const float step_left = (target_left * voice.left - left) / p_frames;
			const float step_right = (target_right * voice.right - right) / p_frames;
			for (int64_t i = 0; i < count; i++) {
				dst[i].left += src[i].left * left;
				dst[i].right += src[i].right * right;
				left += step_left;
				right += step_right;
			}
			voice.emitter_left = target_left;
			voice.emitter_right = target_right;
		}
		voice.cursor += count;
		if (voice.cursor >= length) {
			voice.sample->refs.fetch_sub(1);
			voice = voices[--voice_count];
		} else {
			v++;
		}
	}
	active_voices.store(voice_count);
	frames_mixed.store(end, std::memory_order_release);
}

int32_t NoteMixerPlayback::_mix(AudioFrame *p_buffer, float, int32_t p_frames) {
	if (!playing || !core) {
		for (int i = 0; i < p_frames; i++) {
			p_buffer[i].left = p_buffer[i].right = 0.0f;
		}
		return p_frames;
	}
	core->mix(p_buffer, p_frames);
	return p_frames;
}

Ref<AudioStreamPlayback> NoteMixer::_instantiate_playback() const {
	Ref<NoteMixerPlayback> playback;
	playback.instantiate();
	playback->core = core;
	playback->owner = Ref<NoteMixer>(const_cast<NoteMixer *>(this));
	return playback;
}

int64_t NoteMixer::add_sample(const PackedVector2Array &p_frames) {
	ERR_FAIL_COND_V_MSG(p_frames.is_empty(), -1, "Sample is empty.");
	collect_retired();
	std::shared_ptr<MixSample> sample = std::make_shared<MixSample>();
	sample->frames.resize(p_frames.size());
	const Vector2 *src = p_frames.ptr();
	for (int64_t i = 0; i < p_frames.size(); i++) {
		sample->frames[i].left = src[i].x;
		sample->frames[i].right = src[i].y;
	}
	samples.push_back(sample);
	return (int64_t)samples.size() - 1;
}

void NoteMixer::remove_sample(int64_t p_id) {
	ERR_FAIL_INDEX(p_id, (int64_t)samples.size());
	if (samples[p_id]) {
		retired.push_back(samples[p_id]);
		samples[p_id].reset();
	}
	collect_retired();
}

void NoteMixer::collect_retired() {
	for (size_t i = 0; i < retired.size();) {
		if (retired[i]->refs.load() == 0) {
			retired[i] = retired.back();
			retired.pop_back();
		} else {
			i++;
		}
	}
}

bool NoteMixer::schedule(int64_t p_id, int64_t p_start_frame, float p_left, float p_right, int p_emitter) {
	ERR_FAIL_COND_V(p_emitter >= MixerCore::MAX_EMITTERS, false);
	ERR_FAIL_INDEX_V(p_id, (int64_t)samples.size(), false);
	ERR_FAIL_COND_V_MSG(!samples[p_id], false, "Sample was removed.");
	MixNote note;
	note.sample = samples[p_id].get();
	note.start = p_start_frame;
	note.left = p_left;
	note.right = p_right;
	note.emitter = p_emitter;
	return core->push(note);
}

void NoteMixer::set_emitter(int p_emitter, float p_left, float p_right) {
	ERR_FAIL_INDEX(p_emitter, MixerCore::MAX_EMITTERS);
	core->emitter_left[p_emitter].store(p_left, std::memory_order_relaxed);
	core->emitter_right[p_emitter].store(p_right, std::memory_order_relaxed);
}

Vector2 NoteMixer::measure(const PackedVector2Array &p_frames, int p_mix_rate) {
	const int64_t window = MAX(1, p_mix_rate / 20);
	double loudest = 0.0;
	double sum = 0.0;
	float peak = 0.0f;
	const Vector2 *frames = p_frames.ptr();
	for (int64_t i = 0; i < p_frames.size(); i++) {
		peak = MAX(peak, MAX(ABS(frames[i].x), ABS(frames[i].y)));
		sum += frames[i].length_squared() * 0.5;
		if ((i + 1) % window == 0 || i + 1 == p_frames.size()) {
			loudest = MAX(loudest, sum / window);
			sum = 0.0;
		}
	}
	return Vector2(Math::sqrt(loudest), peak);
}

void NoteMixer::clear_notes() {
	core->clear_requested.store(true);
}

void NoteMixer::_bind_methods() {
	ClassDB::bind_method(D_METHOD("add_sample", "frames"), &NoteMixer::add_sample);
	ClassDB::bind_method(D_METHOD("remove_sample", "id"), &NoteMixer::remove_sample);
	ClassDB::bind_method(D_METHOD("schedule", "id", "start_frame", "left", "right", "emitter"), &NoteMixer::schedule, DEFVAL(1.0f), DEFVAL(1.0f), DEFVAL(-1));
	ClassDB::bind_method(D_METHOD("set_emitter", "emitter", "left", "right"), &NoteMixer::set_emitter);
	ClassDB::bind_static_method("NoteMixer", D_METHOD("measure", "frames", "mix_rate"), &NoteMixer::measure);
	ClassDB::bind_method(D_METHOD("clear_notes"), &NoteMixer::clear_notes);
	ClassDB::bind_method(D_METHOD("get_frames_mixed"), &NoteMixer::get_frames_mixed);
	ClassDB::bind_method(D_METHOD("get_late_notes"), &NoteMixer::get_late_notes);
	ClassDB::bind_method(D_METHOD("get_dropped_notes"), &NoteMixer::get_dropped_notes);
	ClassDB::bind_method(D_METHOD("get_active_voices"), &NoteMixer::get_active_voices);
}
