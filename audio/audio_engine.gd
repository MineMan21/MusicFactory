class_name AudioEngine
extends Node
## Owns the mixer. Everything that makes a musical sound goes through here.

## How strongly the estimate is pulled toward each new audio reading.
const CORRECTION := 0.05
const SNAP_SECONDS := 0.1

var mixer := NoteMixer.new()
var mix_rate: int = int(AudioServer.get_mix_rate())

var _player := AudioStreamPlayer.new()
var _heard: float = 0.0
var _last_usec: int = 0


func _ready() -> void:
	_player.stream = mixer
	add_child(_player)
	_player.play()


## Stops the sound. Wait a few frames before quitting so Godot can let go of it.
func shut_down() -> void:
	_player.stop()


func set_mix_rate(rate: int) -> void:
	mix_rate = rate
	_heard = frames_mixed()


## The next frame the mixer will produce. Schedule notes after this.
func frames_mixed() -> int:
	return mixer.get_frames_mixed()


## The frame coming out of the speakers now, smoothed. Use it for visuals.
func heard_frame() -> float:
	return _heard


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var delay := AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	var reading := frames_mixed() + delay * mix_rate
	var guess := _heard + (now - _last_usec) * 1e-6 * mix_rate
	_last_usec = now
	if absf(reading - guess) > SNAP_SECONDS * mix_rate:
		_heard = reading
	else:
		_heard = maxf(_heard, lerpf(guess, reading, CORRECTION))
