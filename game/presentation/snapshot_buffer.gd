extends RefCounted

# Host IDs advance one per physics tick. Keep a small reserve for uneven delivery.
const DELAY := 3
const MAX_GAP := 10
const STRIDE := 8
var frames: Array[Dictionary] = []
var cursor := -1.0
var last_event := -1

func clear() -> void:
    frames.clear()
    cursor = -1.0
    last_event = -1

func push(frame: Dictionary) -> void:
    if not frames.is_empty() and frame.id <= frames.back().id: return
    frames.append(frame)
    while frames.size()>MAX_GAP+2: frames.pop_front()

func sample() -> Dictionary:
    if frames.is_empty(): return {}
    var newest: int = frames.back().id
    if cursor<0:
        if newest-frames[0].id<DELAY: return {}
        cursor = newest-DELAY
    elif newest-cursor>MAX_GAP:
        cursor = newest-DELAY
    else:
        # Gently recover the reserve after a stall without skipping a whole tick.
        var lead := newest-cursor
        var rate := 0.94 if lead<DELAY else (1.06 if lead>DELAY+2 else 1.0)
        cursor = minf(cursor+rate,newest)
    while frames.size()>1 and frames[1].id<=cursor: frames.pop_front()
    var a := frames[0]
    var result := a.duplicate()
    if a.id==last_event:
        result.hits = PackedVector3Array()
        result.split = 0
    last_event = a.id
    if frames.size()==1 or cursor<=a.id: return result
    var b := frames[1]
    if b.id-a.id>MAX_GAP: return result
    var weight: float = (cursor-a.id)/(b.id-a.id)
    var pos: Vector3 = a.host[0]
    if pos.distance_squared_to(b.host[0])<36:
        result.host = [pos.lerp(b.host[0],weight),lerp_angle(a.host[1],b.host[1],weight),a.host[2],a.host[3]]
    # Robot indices are stable only within a wave. Never blend across a respawn.
    if a.group!=b.group or a.robots.size()!=b.robots.size(): return result
    var data: PackedFloat32Array = a.robots.duplicate()
    var target: PackedFloat32Array = b.robots
    for i in range(0,data.size(),STRIDE):
        if data[i+2]<=0 or target[i+2]<=0: continue
        data[i] = lerpf(data[i],target[i],weight)
        data[i+1] = lerpf(data[i+1],target[i+1],weight)
    result.robots = data
    return result
