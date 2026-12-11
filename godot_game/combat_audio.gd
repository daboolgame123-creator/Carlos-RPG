extends Node
## Small original procedural placeholders. Synthesize once; no disk assets,
## downloads, global random state or per-hit allocation of audio streams.
const Hit=preload("res://hit_feedback.gd")
const RATE:=22050
const MIN_INTERVAL:=0.035
const ARCHER_CHARGE:=&"archer_charge"
const ARCHER_RELEASE:=&"archer_release"
const BOW_THIRD_DRAW:=&"bow_third_draw"
const BOW_THIRD_RELEASE:=&"bow_third_release"
const GUARDIAN_WINDUP:=&"guardian_windup"
const GUARDIAN_RUSH:=&"guardian_rush"
const GUARDIAN_SLAM:=&"guardian_slam"
const SWORD_EDGE:=&"sword_edge"
const SWORD_FINISH:=&"sword_finish"
const STAGGER_BREAK:=&"stagger_break"
const HAMMER_SLAM:=&"hammer_slam"
const SPELL_TELL:=&"spell_tell"
var stagger_events:=0
var last_kind: StringName=&""
var last_sample: StringName=&""
var events:=0
var _voices: Dictionary={}
var _remaining: Dictionary={}

static func make_sample(kind: StringName) -> AudioStreamWAV:
	var duration:=0.12 if kind==Hit.HEAVY else (0.085 if kind==Hit.ARMOR else 0.07)
	if kind==ARCHER_CHARGE: duration=0.30
	elif kind==ARCHER_RELEASE: duration=0.14
	elif kind==BOW_THIRD_DRAW: duration=0.30
	elif kind==BOW_THIRD_RELEASE: duration=0.18
	elif kind==GUARDIAN_WINDUP: duration=0.36
	elif kind==GUARDIAN_RUSH: duration=0.28
	elif kind==GUARDIAN_SLAM: duration=0.22
	elif kind==SWORD_EDGE: duration=0.095
	elif kind==SWORD_FINISH: duration=0.135
	elif kind==STAGGER_BREAK: duration=0.21
	elif kind==HAMMER_SLAM: duration=0.24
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
			SPELL_TELL, &"spark", &"mend", &"ember", &"power", &"stride":
				var pitch: float={SPELL_TELL:370.0,&"spark":680.0,&"mend":520.0,&"ember":490.0,&"power":310.0,&"stride":810.0}[kind]
				wave=0.57*sin(TAU*(pitch*t+260.0*t*t))+0.23*sin(TAU*pitch*1.5*t)
			ARCHER_CHARGE:
				envelope=sin(PI*u)*minf(1.0,float(i)/12.0)
				wave=0.45*sin(TAU*(340.0*t+720.0*t*t))+0.10*sin(TAU*620.0*t)
			ARCHER_RELEASE:
				wave=0.45*sin(TAU*(570.0*t-1350.0*t*t))+0.30*noise
			BOW_THIRD_DRAW:
				envelope=sin(PI*u)*minf(1.0,float(i)/12.0)
				wave=0.48*sin(TAU*(245.0*t+630.0*t*t))+0.13*sin(TAU*420.0*t)+0.07*noise
			BOW_THIRD_RELEASE:
				wave=0.58*sin(TAU*(420.0*t-980.0*t*t))+0.33*noise+0.10*sin(TAU*175.0*t)
			GUARDIAN_WINDUP:
				envelope=sin(PI*u)*minf(1.0,float(i)/12.0)
				wave=0.52*sin(TAU*(83.0*t+100.0*t*t))+0.23*noise
			GUARDIAN_RUSH:
				wave=0.42*sin(TAU*(120.0*t-100.0*t*t))+0.28*noise
			GUARDIAN_SLAM:
				wave=0.73*sin(TAU*(95.0*t-160.0*t*t))+0.24*noise
			SWORD_EDGE:
				# Crisp edge transient followed by a short lower body.
				wave=0.48*sin(TAU*(210.0*t-420.0*t*t))+exp(-65.0*t)*(0.34*noise+0.18*sin(TAU*1050.0*t))
			SWORD_FINISH:
				wave=0.64*sin(TAU*(115.0*t-180.0*t*t))+exp(-48.0*t)*(0.25*noise+0.16*sin(TAU*760.0*t))
			HAMMER_SLAM:
				wave=0.78*sin(TAU*(78.0*t-115.0*t*t))+exp(-25.0*t)*0.32*noise
			STAGGER_BREAK:
				# Short low crack with a descending wooden/metal body;
				# additive, never replace the existing sword hit sample.
				envelope=pow(1.0-u,2.0)*minf(1.0,float(i)/12.0)
				wave=0.50*sin(TAU*(165.0*t-270.0*t*t))+exp(-55.0*t)*(0.38*noise+0.16*sin(TAU*740.0*t))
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
	for kind in [Hit.NORMAL,Hit.HEAVY,Hit.ARMOR,ARCHER_CHARGE,ARCHER_RELEASE,BOW_THIRD_DRAW,BOW_THIRD_RELEASE,GUARDIAN_WINDUP,GUARDIAN_RUSH,GUARDIAN_SLAM,SWORD_EDGE,SWORD_FINISH,STAGGER_BREAK,HAMMER_SLAM,SPELL_TELL,&"spark",&"mend",&"ember",&"power",&"stride"]:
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

func trigger(kind: StringName,sword_move:=0) -> void:
	if not _remaining.has(kind) or _remaining[kind]>0.0: return
	_remaining[kind]=MIN_INTERVAL
	last_kind=kind
	last_sample=kind
	if sword_move>0 and sword_move<4 and kind!=Hit.ARMOR:
		last_sample=SWORD_FINISH if sword_move==3 else SWORD_EDGE
	events+=1
	if _voices.has(last_sample): _voices[last_sample].play()


func trigger_stagger() -> void:
	stagger_events+=1
	if _voices.has(STAGGER_BREAK): _voices[STAGGER_BREAK].play()
