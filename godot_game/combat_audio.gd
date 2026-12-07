extends Node
## Small original procedural placeholders. Synthesize once; no disk assets,
## downloads, global random state or per-hit allocation of audio streams.
const Hit=preload("res://hit_feedback.gd")
const RATE:=22050
const MIN_INTERVAL:=0.035
const ARCHER_CHARGE:=&"archer_charge"
const ARCHER_RELEASE:=&"archer_release"
const GUARDIAN_WINDUP:=&"guardian_windup"
const GUARDIAN_RUSH:=&"guardian_rush"
const GUARDIAN_SLAM:=&"guardian_slam"
var last_kind: StringName=&""
var events:=0
var _voices: Dictionary={}
var _remaining: Dictionary={}

static func make_sample(kind: StringName) -> AudioStreamWAV:
	var duration:=0.12 if kind==Hit.HEAVY else (0.085 if kind==Hit.ARMOR else 0.07)
	if kind==ARCHER_CHARGE: duration=0.30
	elif kind==ARCHER_RELEASE: duration=0.14
	elif kind==GUARDIAN_WINDUP: duration=0.36
	elif kind==GUARDIAN_RUSH: duration=0.28
	elif kind==GUARDIAN_SLAM: duration=0.22
	var count:=roundi(duration*RATE)
	var bytes:=PackedByteArray()
	bytes.resize(count*2)
	for i in count:
		var t:=float(i)/RATE
		var u:=float(i)/float(count)
		var envelope:=pow(1.0-u,3.0)*minf(1.0,float(i)/12.0)
		# Deterministic, local pseudo-noise; do not consume gameplay randomness.
		var noise:=float((i*7919+104729)%2047)/1023.0-1.0
		var wave:=0.0
		match kind:
			ARCHER_CHARGE:
				envelope=sin(PI*u)*minf(1.0,float(i)/12.0)
				wave=0.45*sin(TAU*(340.0*t+720.0*t*t))+0.10*sin(TAU*620.0*t)
			ARCHER_RELEASE:
				wave=0.45*sin(TAU*(570.0*t-1350.0*t*t))+0.30*noise
			GUARDIAN_WINDUP:
				envelope=sin(PI*u)*minf(1.0,float(i)/12.0)
				wave=0.52*sin(TAU*(83.0*t+100.0*t*t))+0.23*noise
			GUARDIAN_RUSH:
				wave=0.42*sin(TAU*(120.0*t-100.0*t*t))+0.28*noise
			GUARDIAN_SLAM:
				wave=0.73*sin(TAU*(95.0*t-160.0*t*t))+0.24*noise
			Hit.ARMOR:
				wave=0.50*sin(TAU*1180.0*t)+0.24*sin(TAU*1733.0*t)+0.12*noise
			Hit.HEAVY:
				wave=0.65*sin(TAU*(135.0*t-280.0*t*t))+0.22*noise
			_:
				wave=0.55*sin(TAU*(245.0*t-650.0*t*t))+0.25*noise
		bytes.encode_s16(i*2,roundi(clampf(wave*envelope*0.45,-0.95,0.95)*32767.0))
	var stream:=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=RATE
	stream.stereo=false
	stream.data=bytes
	return stream

func _ready() -> void:
	for kind in [Hit.NORMAL,Hit.HEAVY,Hit.ARMOR,ARCHER_CHARGE,ARCHER_RELEASE,GUARDIAN_WINDUP,GUARDIAN_RUSH,GUARDIAN_SLAM]:
		_remaining[kind]=0.0
		if DisplayServer.get_name()=="headless": continue
		var voice:=AudioStreamPlayer.new()
		voice.stream=make_sample(kind)
		voice.volume_db=-10.0
		voice.max_polyphony=2
		add_child(voice)
		_voices[kind]=voice

func advance(delta: float) -> void:
	for kind in _remaining:
		_remaining[kind]=maxf(0.0,float(_remaining[kind])-delta)

func trigger(kind: StringName) -> void:
	if not _remaining.has(kind) or _remaining[kind]>0.0: return
	_remaining[kind]=MIN_INTERVAL
	last_kind=kind
	events+=1
	if _voices.has(kind): _voices[kind].play()
