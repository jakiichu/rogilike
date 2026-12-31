extends SceneTree

var failed := false

func _initialize() -> void:
    run.call_deferred()

func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failed = failed or not ok

func run() -> void:
    var scene = load("res://garage.tscn").instantiate()
    root.add_child(scene)
    for i in 4: await process_frame
    scene.set_physics_process(false)
    var holder: Node3D = scene.arms
    var rig: Skeleton3D = holder.get_parent().get_parent()
    var visual = scene.hero.visual.get_child(0)
    visual.set_physics_process(false)
    var support := BoneAttachment3D.new()
    support.bone_name = "hand.L"
    rig.add_child(support)
    for gun in ["stick","hammer","ratchet","riveter"]:
        holder.get_child(0).mesh = scene.held[gun]
        for clip in ["Idle","Run","Slide","Roll"]:
            visual.play(clip,1.0,true)
            var valid := true
            for i in 8:
                visual.player.seek(visual.clip_length(clip)*i/8.0,true)
                await process_frame
                var right: Transform3D = holder.get_parent().global_transform
                var palm := Vector3.UP*0.084
                var base := holder.global_position
                var shaft := holder.global_basis.y
                if gun=="stick":
                    valid = valid and absf(shaft.dot(right.basis.y))<0.001 and base.distance_to(right*palm)<0.001
                elif gun=="hammer":
                    valid = valid and base.distance_to(support.global_transform*palm)<0.001 and (base+shaft*0.45).distance_to(right*palm)<0.001
                else:
                    valid = valid and holder.transform.is_equal_approx(Transform3D.IDENTITY)
            check(valid,gun+" "+clip)
    quit(1 if failed else 0)
