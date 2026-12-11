extends Node
## Original deterministic synthesis; no external audio or gameplay randomness.
var stone:=AudioStreamPlayer.new()
var grass:=AudioStreamPlayer.new()
var warning:=AudioStreamPlayer.new()
var step_events:=0
var tell_events:=0

func sample(frequency: float,roughness: float,duration: float) -> AudioStreamWAV:
	var bytes:=PackedByteArray()
	var rate:=22050
	var count:=int(rate*duration)
	bytes.resize(count*2)
	for i in count:
		var t:=float(i)/rate
		var envelope:=pow(1.0-float(i)/count,3.0)*minf(1.0,float(i)/32.0)
		var noise:=float((i*7919+137)%2047)/1023.0-1.0
		var value: float=(sin(TAU*frequency*t)+noise*roughness)*envelope*0.23
		bytes.encode_s16(i*2,roundi(clampf(value,-0.95,0.95)*32767.0))
	var audio:=AudioStreamWAV.new()
	audio.format=AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate=rate
	audio.data=bytes
	return audio

func _ready() -> void:
	stone.stream=sample(154,0.7,0.08)
	grass.stream=sample(83,1.1,0.10)
	warning.stream=sample(420,0.15,0.12)
	for voice in [stone,grass,warning]:
		voice.volume_db=-19
		add_child(voice)

func step(on_stone: bool) -> void:
	step_events+=1
	if DisplayServer.get_name()!="headless":
		if on_stone: stone.play()
		else: grass.play()

func tell() -> void:
	tell_events+=1
	if DisplayServer.get_name()!="headless": warning.play()
