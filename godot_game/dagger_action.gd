extends RefCounted
## One physical, committed approach and two independent short contacts.
## Historical version 1 dagger specials still use their original clock.
const VERSION:=5
const PREPARE:=0.12
const APPROACH:=0.16
const FIRST:=0.28
const DURATION:=0.42
const SPEED:=150.0
const MAX_TRAVEL:=SPEED*APPROACH
const RECOVERY:=0.24
const EPS:=0.000001

static func approach_time(previous: float,current: float) -> float:
	return maxf(0.0,minf(previous,DURATION-PREPARE)-maxf(current,DURATION-FIRST))

static func contacts(previous: float,current: float) -> Array[int]:
	var result: Array[int]=[]
	for index in [1,2]:
		var boundary:=DURATION-FIRST if index==1 else 0.0
		if previous>boundary+EPS and current<=boundary+EPS: result.append(index)
	return result

# Split the existing unmitigated focused damage between two contacts.
# The actual rear-position bonus remains on the second contact only.
static func damage_part(total: int,index: int) -> int:
	var first:=maxi(1,floori(total*0.5))
	return first if index==1 else maxi(1,total-first)
