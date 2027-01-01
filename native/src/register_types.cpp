#include "murmur_batch.h"
#include "note_mixer.h"
#include "pipe_queue.h"
#include "sound_font.h"
#include "timing_probe.h"

#include <gdextension_interface.h>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

static void init_module(ModuleInitializationLevel p_level) {
	if (p_level == MODULE_INITIALIZATION_LEVEL_SCENE) {
		GDREGISTER_CLASS(NoteMixer);
		GDREGISTER_CLASS(NoteMixerPlayback);
		GDREGISTER_CLASS(PipeQueue);
		GDREGISTER_CLASS(MurmurBatch);
		GDREGISTER_CLASS(SoundFont);
		GDREGISTER_CLASS(TimingProbe);
	}
}

static void uninit_module(ModuleInitializationLevel) {}

extern "C" GDExtensionBool GDE_EXPORT note_mixer_init(GDExtensionInterfaceGetProcAddress p_get_proc, GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_init) {
	GDExtensionBinding::InitObject init(p_get_proc, p_library, r_init);
	init.register_initializer(init_module);
	init.register_terminator(uninit_module);
	init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init.init();
}
