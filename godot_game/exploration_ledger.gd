extends RefCounted
## Grid observations are world-local and bounded by authored map cells.
## Weather uses the saved world clock, never wall time or OS weather.
const CELL := 160.0
const QUIET_ID := &"willow_mist_bench"
const QUIET_POINT := Vector2(2160,-270)
const QUIET := {"id":QUIET_ID,"name":"فسحة ضباب الصفصاف","position":QUIET_POINT,"description":"مكان هادئ لا يظهر معلمه إلا حين يخف الضوء ويغطي الضباب الطريق."}
var cells: Dictionary = {}
var horse_energy:=100.0

static func weather(hours: float) -> StringName:
	var hour:=fposmod(hours,24.0)
	return &"mist" if hour>=5.0 and hour<8.0 and floori(hours/24.0)%3!=2 else &"clear"

static func cell_at(point: Vector2) -> String:
	return "%d:%d" % [floori(point.x/CELL),floori(point.y/CELL)]

static func position_for(key: String) -> Vector2:
	var parts:=key.split(":")
	if parts.size()!=2 or not parts[0].is_valid_int() or not parts[1].is_valid_int(): return Vector2.INF
	if abs(int(parts[0]))>1000 or abs(int(parts[1]))>1000: return Vector2.INF
	return Vector2(int(parts[0]),int(parts[1]))*CELL

func observe(point: Vector2) -> bool:
	var key:=cell_at(point)
	if cells.has(key): return false
	cells[key]=true
	return true

func capture(hours: float) -> Dictionary:
	return {"v":1,"cells":cells.duplicate(),"weather":weather(hours),"horse_energy":horse_energy}

static func valid(data: Variant, hours: float, bounds: Array[Rect2]) -> bool:
	if not data is Dictionary or data.size()!=4 or data.get("v")!=1 or data.get("weather")!=weather(hours): return false
	if not data.get("cells") is Dictionary or data.cells.size()>2000: return false
	var energy: Variant=data.get("horse_energy")
	if not (energy is float or energy is int) or not is_finite(float(energy)) or energy<0 or energy>100: return false
	for key in data.cells:
		if not key is String or not data.cells[key] is bool or not data.cells[key]: return false
		var point:=position_for(key)
		if not point.is_finite() or cell_at(point)!=key: return false
		var intersects:=false
		for rect in bounds:
			if rect.intersects(Rect2(point,Vector2.ONE*CELL)): intersects=true; break
		if not intersects: return false
	return true

# A bounded sprint, consuming only horse energy. Keeping the button
# held at empty uses normal gait rather than oscillating through one-tick sprints.
func horse_predicted_speed(delta: float, boost: bool) -> float:
	if boost and horse_energy>=minf(delta*20.0,100.0)+1.0:
		horse_energy-=delta*20.0
		return 295.0
	if not boost: horse_energy=minf(100.0,horse_energy+12.0*delta)
	return 240.0
