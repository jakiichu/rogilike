extends SceneTree

const DT := 1.0/60
var failed := false
var impacts := []

func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failed = failed or not ok

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var scene = load("res://arena.tscn").instantiate()
    root.add_child(scene)
    scene.set_physics_process(false)
    var hero = scene.hero
    hero.impact.connect(func(radius,damage): impacts.append([radius,damage]))
    await physics_frame
    check(not hero.wall_run_enabled, "standard boots at spawn")
    hero.position = Vector3(-4.9,1.8,-3)
    hero.velocity = Vector3(-5,1,-10)
    for i in 20:
        await physics_frame
        hero.simulate(DT,Vector3.FORWARD)
    check(not hero.running_wall and hero.position.y<1.5,"no wall run without boots")
    hero.restart()
    hero.wall_run_enabled = true
    hero.position = Vector3(-4.9,1.8,-3)
    hero.velocity = Vector3(-5,1,-10)
    for i in 20:
        await physics_frame
        hero.simulate(DT,Vector3.FORWARD)
    check(hero.running_wall and hero.position.y>1.5 and hero.velocity.z < -10,"wall run holds height")
    hero.jump()
    await physics_frame
    hero.simulate(DT,Vector3.FORWARD)
    check(not hero.running_wall and hero.velocity.x>10 and hero.velocity.y>10 and hero.velocity.z < -10,"kick preserves momentum")
    hero.wants_dash = true
    await physics_frame
    hero.simulate(DT,Vector3.RIGHT)
    hero.wants_slam = true
    await physics_frame
    hero.simulate(DT,Vector3.ZERO)
    check(hero.slamming and hero.dash_left==0 and hero.velocity.y < -40,"slam interrupts dash")
    for i in 15:
        await physics_frame
        hero.simulate(DT,Vector3.ZERO)
    check(hero.is_on_floor() and impacts.size()==1,"single landing impact")
    hero.wants_slam = true
    await physics_frame
    hero.simulate(DT,Vector3.ZERO)
    check(impacts.size()==1 and not hero.slamming,"no ground activation")
    scene.training = false
    scene.reset()
    await physics_frame
    check(not hero.wall_run_enabled,"reset restores standard equipment")
    hero.wall_run_enabled = true
    hero.position = Vector3(19.45,3,14)
    hero.velocity = Vector3(6,0,-12)
    for i in 85:
        await physics_frame
        hero.simulate(DT,Vector3.FORWARD)
    check(hero.wall_time<=0 and not hero.running_wall,"combat rail and time limit")
    hero.restart()
    hero.position = Vector3(0,9,0)
    await physics_frame
    hero.simulate(DT,Vector3.ZERO)
    hero.wants_slam = true
    scene.set_physics_process(true)
    for i in 15: await physics_frame
    check(impacts.size()==2 and impacts[1][0]>impacts[0][0] and impacts[1][1]>impacts[0][1],"impact scales with drop")
    check(scene.impact_radius==0 and scene.wave.visible,"impact consumed once and visible")
    hero.restart()
    check(not hero.running_wall and not hero.slamming and hero.wall_time==hero.WALL_TIME,"reset state")
    quit(1 if failed else 0)
