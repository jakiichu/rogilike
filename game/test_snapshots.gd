extends SceneTree

var failed := false
func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failed = failed or not ok

func sample_frame(id: int, group := 1) -> Dictionary:
    var x := id*0.1
    return {"id":id,"group":group,"host":[Vector3(x,0,0),0.0,Vector3.ZERO,false],
        "robots":PackedFloat32Array([x,0,100,100,0,0,0,0]),"hits":PackedVector3Array([Vector3.ZERO]),"split":1}

func _initialize() -> void:
    var buffer := preload("res://presentation/snapshot_buffer.gd").new()
    var stats := preload("res://infrastructure/snapshot_stats.gd").new()
    var last := -1.0
    var smooth := true
    var sampled := 0
    for tick in range(1,181):
        if tick%3==0:
            for i in range(tick-2,tick+1):
                # Lose one in six snapshots and deliver the rest in bursts.
                if i%6==2: continue
                buffer.push(sample_frame(i))
                stats.record(i)
        var frame := buffer.sample()
        if frame.is_empty(): continue
        var x: float = frame.host[0].x
        if last>=0 and (x-last<0.08 or x-last>0.12): smooth=false
        if not is_equal_approx(x,frame.robots[0]): smooth=false
        last = x
        sampled += 1
    check(smooth and sampled>=175,"smooth partner and robots during packet loss and jitter")
    stats.record(177)
    check(stats.missing==30 and stats.total==180,"missing snapshots in three seconds")
    for i in range(181,361): stats.record(i)
    check(stats.missing==0,"old gaps expire")
    for i in 12: buffer.sample()
    var held := buffer.sample()
    check(held.hits.is_empty() and held.id==180,"no repeated attacks during a stall")
    buffer.clear()
    check(buffer.sample().is_empty(),"clear on restart")
    buffer.push(sample_frame(1))
    buffer.push(sample_frame(5,2))
    check(buffer.sample().robots[0]<0.11,"no interpolation across waves")
    quit(1 if failed else 0)
