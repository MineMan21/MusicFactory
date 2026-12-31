#pragma once
// Sample-accurate note mixer.
//
// The main thread says "play this sample at output frame N"; the audio thread
// starts it on exactly that frame. Godot's own players can only start sounds at
// the top of a 512-frame mix chunk, which is up to 11.6 ms off at 44.1 kHz.
//
// Threading: one producer (main thread) and one consumer (audio thread). The
// audio thread never locks, allocates or frees.

#include <godot_cpp/classes/audio_frame.hpp>
#include <godot_cpp/classes/audio_stream.hpp>
#include <godot_cpp/classes/audio_stream_playback.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>

#include <atomic>
#include <cstdint>
#include <memory>
#include <vector>

struct MixSample {
	std::vector<godot::AudioFrame> frames;
	std::atomic<int> refs{ 0 }; // Notes scheduled or sounding.
};

struct MixNote {
	MixSample *sample = nullptr;
	int64_t start = 0;
	float left = 1.0f;
	float right = 1.0f;
	int64_t cursor = 0;
	int emitter = -1; // Where it comes from, or -1 for a fixed volume.
	float emitter_left = 0.0f, emitter_right = 0.0f; // Volume reached so far.
};

struct MixerCore {
	static constexpr uint32_t QUEUE = 8192; // Power of two.
	static constexpr int MAX_PENDING = 8192;
	static constexpr int MAX_VOICES = 1024;
	static constexpr int MAX_EMITTERS = 1024;

	// Volume of each emitter, kept up to date by the main thread so that ringing
	// notes still follow the listener.
	std::atomic<float> emitter_left[MAX_EMITTERS] = {};
	std::atomic<float> emitter_right[MAX_EMITTERS] = {};

	MixNote queue[QUEUE];
	std::atomic<uint32_t> head{ 0 }, tail{ 0 };

	// Audio thread only.
	MixNote pending[MAX_PENDING];
	int pending_count = 0;
	MixNote voices[MAX_VOICES];
	int voice_count = 0;

	std::atomic<int64_t> frames_mixed{ 0 };
	std::atomic<int64_t> late_notes{ 0 };
	std::atomic<int64_t> dropped_notes{ 0 };
	std::atomic<int> active_voices{ 0 };
	std::atomic<bool> clear_requested{ false };

	bool push(const MixNote &p_note);
	void mix(godot::AudioFrame *r_out, int p_frames);

private:
	void start_voice(MixNote p_note, int64_t p_now);
};

class NoteMixer : public godot::AudioStream {
	GDCLASS(NoteMixer, godot::AudioStream)

	std::shared_ptr<MixerCore> core = std::make_shared<MixerCore>();
	std::vector<std::shared_ptr<MixSample>> samples; // Index = sample id.
	std::vector<std::shared_ptr<MixSample>> retired;
	void collect_retired();

protected:
	static void _bind_methods();

public:
	godot::Ref<godot::AudioStreamPlayback> _instantiate_playback() const override;
	godot::String _get_stream_name() const override { return "NoteMixer"; }
	double _get_length() const override { return 0.0; }
	bool _is_monophonic() const override { return true; }

	// Frames must already be at the output mix rate. Returns a sample id.
	int64_t add_sample(const godot::PackedVector2Array &p_frames);
	// Notes already scheduled with the sample still finish.
	void remove_sample(int64_t p_id);
	// Returns false if the sample id is unknown or the queue is full.
	bool schedule(int64_t p_id, int64_t p_start_frame, float p_left, float p_right, int p_emitter);
	void set_emitter(int p_emitter, float p_left, float p_right);
	// The loudest 50 ms stretch and the highest peak, as (loudness, peak).
	static godot::Vector2 measure(const godot::PackedVector2Array &p_frames, int p_mix_rate);
	void clear_notes();

	int64_t get_frames_mixed() const { return core->frames_mixed.load(std::memory_order_acquire); }
	int64_t get_late_notes() const { return core->late_notes.load(); }
	int64_t get_dropped_notes() const { return core->dropped_notes.load(); }
	int get_active_voices() const { return core->active_voices.load(); }
};

class NoteMixerPlayback : public godot::AudioStreamPlayback {
	GDCLASS(NoteMixerPlayback, godot::AudioStreamPlayback)
	std::atomic<bool> playing{ false };

protected:
	static void _bind_methods() {}

public:
	std::shared_ptr<MixerCore> core;
	godot::Ref<NoteMixer> owner; // Keeps samples alive while the audio thread may read them.

	void _start(double) override { playing = true; }
	void _stop() override { playing = false; }
	bool _is_playing() const override { return playing; }
	int32_t _get_loop_count() const override { return 0; }
	double _get_playback_position() const override { return 0.0; }
	void _seek(double) override {}
	int32_t _mix(godot::AudioFrame *p_buffer, float p_rate_scale, int32_t p_frames) override;
};
