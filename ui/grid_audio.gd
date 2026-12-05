extends Node

signal cue_played(id: String)
signal loop_started(channel: String)

const CUES := {
	"switch_on": preload("res://art/audio/switch_on.wav"),
	"switch_off": preload("res://art/audio/switch_off.wav"),
	"route": preload("res://art/audio/route.wav"),
	"capacity": preload("res://art/audio/capacity.wav"),
	"payment": preload("res://art/audio/payment.wav"),
	"transfer": preload("res://art/audio/transfer.wav")
}
const BEDS := {
	"cinar": preload("res://art/audio/cinar.wav"),
	"market": preload("res://art/audio/market.wav"),
	"pier": preload("res://art/audio/pier.wav"),
	"industry": preload("res://art/audio/industry.wav"),
	"heating": preload("res://art/audio/heating.wav"),
	"motor": preload("res://art/audio/motor.wav")
}

var effects_enabled := true
var ambience_enabled := true
var suspended := false
var overloaded := false
var mixes_audio := false
var effects: Dictionary[String, AudioStreamPlayer] = {}
var channels: Dictionary[String, AudioStreamPlayer] = {}
var loops: Dictionary[String, AudioStreamWAV] = {}


func _ready() -> void:
	mixes_audio = DisplayServer.get_name() != "headless"
	if not mixes_audio:
		return
	for id in CUES:
		var voice := AudioStreamPlayer.new()
		voice.stream = CUES[id]
		voice.volume_db = -3
		add_child(voice)
		effects[id] = voice
	for id in BEDS:
		var clip: AudioStreamWAV = BEDS[id].duplicate()
		clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
		clip.loop_end = roundi(clip.get_length() * clip.mix_rate)
		loops[id] = clip
	for id in ["district", "heat", "drive"]:
		var player := AudioStreamPlayer.new()
		player.volume_db = -3 if id == "district" else -7
		add_child(player)
		channels[id] = player


func configure(settings: Dictionary, inactive: bool) -> void:
	effects_enabled = settings.get("effects", true)
	ambience_enabled = settings.get("ambience", true)
	suspended = inactive
	if not effects_enabled or suspended:
		for voice in effects.values():
			voice.stop()


func cue(id: String) -> void:
	if effects_enabled and not suspended:
		if mixes_audio:
			effects[id].play()
		cue_played.emit(id)


func present(district: String, flow: Dictionary, live: bool, in_panel: bool) -> void:
	var capacity_limit := false
	if live:
		for line in flow.lines.values():
			capacity_limit = capacity_limit or line.reason == "capacity"
	if capacity_limit and not overloaded:
		cue("capacity")
	overloaded = capacity_limit
	var heat := "heating" if live and (_powered(flow, "heat_oven") or _powered(flow, "bakery")) else ""
	var drive := "motor" if live and (_powered(flow, "press") or _powered(flow, "crane") or _powered(flow, "tram")) else ""
	_loop("district", district, suspended)
	_loop("heat", heat, suspended or in_panel)
	_loop("drive", drive, suspended or in_panel)


func _powered(flow: Dictionary, id: String) -> bool:
	return flow.lines.get(id, {}).get("powered", false)


func _loop(channel: String, id: String, paused: bool) -> void:
	if not mixes_audio:
		return
	var player := channels[channel]
	var stream: AudioStreamWAV = loops.get(id) if ambience_enabled else null
	if player.stream != stream:
		player.stop()
		player.stream = stream
	if stream == null:
		return
	player.stream_paused = paused
	if not paused and not player.playing:
		player.play()
		loop_started.emit(channel)
