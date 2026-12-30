extends SceneTree

var failed := false

func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failed = failed or not ok

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var scene = load("res://garage.tscn").instantiate()
    var g = scene.garage
    g.store.file = "user://test_yard_%d.cfg" % OS.get_process_id()
    root.add_child(scene)
    await physics_frame
    scene.set_physics_process(false)
    g.enter(false)
    var hero = scene.hero
    for side in [-1,1]:
        hero.restart()
        var direction := Vector3(0,0,side)
        for i in 255:
            await physics_frame
            hero.simulate(1.0/60,direction)
        check(hero.is_on_floor() and absf(hero.position.y-6)<0.1 and hero.position.z*side>36,"climb ramp %d" % side)
        for i in 200:
            await physics_frame
            hero.simulate(1.0/60,-direction)
        check(hero.is_on_floor() and hero.position.y<0.1,"descend ramp %d" % side)
        hero.restart()
        hero.position = Vector3(26,0,10*side)
        var peak := 0.0
        for i in 90:
            await physics_frame
            hero.simulate(1.0/60,direction)
            g.yard.launch(hero)
            peak = maxf(peak,hero.position.y)
        check(peak>9 and hero.position.z*side>32 and hero.is_on_floor(),"launch and land %d" % side)
    g.enter(true)
    check(not g.yard.collision_layer and not g.radar.visible and scene.rails.collision_layer==1,"restore garage")
    g.enter(false)
    check(g.yard.visible and g.radar.visible and scene.fight.yard==g.yard,"re-enter yard")
    quit(1 if failed else 0)
