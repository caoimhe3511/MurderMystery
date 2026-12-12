class_name GameSettings
extends RefCounted
## Player settings shown in the pause menu's Settings panel.
## Saved to user://settings.cfg so they're remembered between sessions.
## Game calls load_and_apply() when the game starts.
##
## Audio is split into buses: Music, SFX (footsteps etc.) and Voice. Any AudioStreamPlayer
## with .bus = "Music" / "SFX" / "Voice" follows these settings.

const PATH := "user://settings.cfg"
const TEXT_SPEEDS := ["Slow", "Normal", "Fast", "Instant"]
const SECONDS_PER_CHAR := [0.045, 0.025, 0.012, 0.0]

static var values := {
	"music_on": true,
	"music_volume": 0.8,
	"sfx_on": true,
	"sfx_volume": 0.8,
	"voice_on": true,
	"voice_volume": 1.0,
	"text_speed": 1,      # index into TEXT_SPEEDS
	"show_hud": true,
}


static func load_and_apply() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for key in values:
			values[key] = cfg.get_value("settings", key, values[key])
	_ensure_buses()
	apply()


static func set_value(key: String, value) -> void:
	values[key] = value
	apply()
	save()


static func save() -> void:
	var cfg := ConfigFile.new()
	for key in values:
		cfg.set_value("settings", key, values[key])
	cfg.save(PATH)


static func apply() -> void:
	_set_bus("Music", values.music_on, values.music_volume)
	_set_bus("SFX", values.sfx_on, values.sfx_volume)
	_set_bus("Voice", values.voice_on, values.voice_volume)

	var game := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
	if game and game.hud:
		game.hud.visible = values.show_hud


## How long each letter takes to appear in the dialogue box (0 = whole line at once).
static func seconds_per_char() -> float:
	return SECONDS_PER_CHAR[clampi(int(values.text_speed), 0, SECONDS_PER_CHAR.size() - 1)]


static func _ensure_buses() -> void:
	for bus_name in ["Music", "SFX", "Voice"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus_name)
			AudioServer.set_bus_send(i, "Master")


static func _set_bus(bus_name: String, on: bool, volume: float) -> void:
	var i := AudioServer.get_bus_index(bus_name)
	if i == -1:
		return
	AudioServer.set_bus_mute(i, not on or volume <= 0.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(volume, 0.0001)))
