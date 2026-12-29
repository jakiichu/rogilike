extends SceneTree

var scene
var failed := false

func _initialize() -> void:
    run.call_deferred()

func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failed = failed or not ok

func frames(count: int) -> void:
    for i in count:
        await physics_frame

func run() -> void:
    scene = load("res://arena.tscn").instantiate()
    root.add_child(scene)
    await frames(5)
    if DisplayServer.get_name() != "headless":
        await process_frame
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png("/tmp/goblin-course.png")
    scene.set_physics_process(false)
    var hero = scene.hero
    var cam = scene.cam
    check(hero.is_on_floor(),"spawn")
    hero.position.x = 4
    for i in 12:
        await physics_frame
        hero.simulate(1.0/60,Vector3.FORWARD)
    check(hero.velocity.z < -9.9,"accelerate")
    hero.jump()
    await physics_frame
    hero.simulate(1.0/60,Vector3.FORWARD)
    check(hero.velocity.y>10 and hero.velocity.z < -9.9,"running jump")
    hero.wants_dash = true
    await physics_frame
    hero.simulate(1.0/60,Vector3.FORWARD)
    check(not hero.air_dash and hero.velocity.z < -25,"air dash")
    for i in 35:
        await physics_frame
        hero.simulate(1.0/60,Vector3.ZERO)
    check(hero.dash_left <= 0 and absf(hero.velocity.z) <= 16 and hero.position.z < -6,"dash ends")
    hero.restart()
    hero.position = Vector3(-4,2,-5)
    hero.wants_dash = true
    for i in 5:
        await physics_frame
        hero.simulate(1.0/60,Vector3.LEFT)
    check(hero.is_on_wall() and hero.position.x > -5.5,"solid wall")
    hero.jump()
    await physics_frame
    hero.simulate(1.0/60,Vector3.LEFT)
    check(hero.velocity.x > 10 and hero.velocity.y > 10 and hero.dash_ready(),"wall kick recharges dash")
    cam.yaw = -PI/2
    cam.follow(hero,1.0/60)
    check(cam.arm < 1.5,"camera obstruction")
    cam.yaw = PI/2
    for i in 30: cam.follow(hero,1.0/60)
    check(cam.arm > 5,"camera extends")
    hero.restart()
    hero.position = Vector3(0,1.5,-4.1)
    for i in 12:
        await physics_frame
        hero.simulate(1.0/60,Vector3.BACK)
        if not hero.is_on_floor(): break
    check(not hero.is_on_floor() and hero.grace > 0,"ledge grace")
    hero.jump()
    await physics_frame
    hero.simulate(1.0/60,Vector3.BACK)
    check(hero.velocity.y > 10,"coyote jump")
    hero.restart()
    hero.position = Vector3(0,0.2,0)
    hero.velocity.y = -6
    hero.jump()
    for i in 5:
        await physics_frame
        hero.simulate(1.0/60,Vector3.ZERO)
    check(hero.velocity.y > 0,"buffered landing jump")
    # Long clear lane along the back of the training yard.
    hero.restart()
    hero.position = Vector3(-55,0,30)
    for i in 12:
        await physics_frame
        hero.simulate(1.0/60,Vector3.RIGHT)
    for i in 6:
        await physics_frame
        hero.simulate(1.0/60,Vector3.RIGHT,true)
    check(hero.sliding and hero.capsule.height < 1.1 and hero.velocity.x > 13,"slide boost and capsule")
    var launch: float = hero.velocity.x
    hero.jump()
    await physics_frame
    hero.simulate(1.0/60,Vector3.RIGHT)
    check(not hero.sliding and hero.capsule.height > 1.9 and hero.velocity.x >= launch,"slide jump carries speed")
    var speeds := []
    for i in 250:
        await physics_frame
        hero.simulate(1.0/60,Vector3.RIGHT,false,true)
        if hero.hops > speeds.size(): speeds.append(hero.velocity.x)
    print("Hop speeds: ",speeds)
    check(speeds.size() >= 5 and speeds[0] > launch and speeds[2] > speeds[1] and speeds[-1] == 24,"auto-hop gain and cap")
    for i in 80:
        await physics_frame
        hero.simulate(1.0/60,Vector3.ZERO)
    check(hero.hops == 0 and hero.is_on_floor() and hero.velocity.is_zero_approx(),"stop after landing")
    hero.restart()
    for i in 4:
        await physics_frame
        hero.simulate(1.0/60,Vector3.ZERO,true)
    check(not hero.sliding and hero.velocity.is_zero_approx(),"no slide from rest")
    hero.position = Vector3(0,0.5,30)
    hero.velocity = Vector3(10,-10,0)
    for i in 6:
        await physics_frame
        hero.simulate(1.0/60,Vector3.RIGHT)
        if hero.is_on_floor(): break
    for i in 3:
        await physics_frame
        hero.simulate(1.0/60,Vector3.RIGHT)
    hero.jump()
    await physics_frame
    hero.simulate(1.0/60,Vector3.RIGHT)
    check(hero.hops == 1 and hero.velocity.x > 12 and hero.velocity.y > 0,"timed hop after landing")
    scene.training = false
    scene.reset()
    scene.set_physics_process(true)
    await frames(4)
    check(scene.bots.instance_count==1000 and scene.ticks>0,"combat simulation")
    quit(1 if failed else 0)
