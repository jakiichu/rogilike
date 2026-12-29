extends SceneTree

var failed := false
const DT := 1.0/60

func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failed = failed or not ok

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var scene = load("res://arena.tscn").instantiate()
    root.add_child(scene)
    scene.set_physics_process(false)
    await physics_frame
    var hero = scene.hero
    var race = scene.trial
    race.records.file = "user://test_trial.cfg"
    race.best = 0.0
    for side in [-1,1]:
        hero.restart()
        hero.position = Vector3(0,8,35)
        hero.velocity = Vector3.FORWARD*10
        for i in 20:
            await physics_frame
            hero.simulate(DT,Vector3.RIGHT.rotated(Vector3.UP,-side*0.02*i)*side,false,false,float(side),-side*0.02)
        check(hero.strafing and hero.velocity.x*side > 3 and hero.velocity.slide(Vector3.UP).length()>11,"strafe gain %d" % side)
        hero.simulate(DT,Vector3.RIGHT*side,false,false,float(side),side*0.02)
        check(not hero.strafing,"opposite turn")
    hero.restart()
    hero.position = Vector3(16,0,-34)
    for i in 32:
        await physics_frame
        hero.simulate(DT,Vector3.RIGHT,i>12)
    check(hero.sliding and hero.position.x>20.5,"enter press")
    hero.jump()
    await physics_frame
    hero.simulate(DT,Vector3.RIGHT)
    check(hero.sliding and hero.velocity.y<=0,"forced low clearance")
    for i in 25:
        await physics_frame
        hero.simulate(DT,Vector3.RIGHT)
    check(not hero.sliding and hero.position.x>24,"clear press")
    hero.restart()
    hero.position = Vector3(-42,0,-4)
    for i in 85:
        await physics_frame
        hero.simulate(DT,Vector3.FORWARD)
    check(hero.position.y>2.9,"ramp ascent")
    hero.restart()
    hero.position = Vector3(0,4.5,-18)
    for i in 12:
        await physics_frame
        hero.simulate(DT,Vector3.FORWARD)
    hero.jump()
    for i in 58:
        await physics_frame
        if i == 19: hero.wants_dash = true
        hero.simulate(DT,Vector3.FORWARD)
    check(hero.is_on_floor() and hero.position.y>3.9 and hero.position.z < -30,"dash across gap")
    hero.restart()
    hero.position = Vector3(0,4,-34)
    for i in 105:
        await physics_frame
        hero.simulate(DT,Vector3.RIGHT)
    check(hero.position.x>15 and hero.is_on_floor() and hero.position.y<0.05,"ramp descent")
    race.advance(race.PATH[1],DT)
    check(race.next==0,"cannot skip start")
    race.advance(race.PATH[0],DT)
    race.advance(race.PATH[2],DT)
    check(race.next==1,"cannot skip gate")
    scene.retry_gate()
    check(hero.position.distance_to(race.PATH[0])<0.1 and race.elapsed>0,"retry keeps clock")
    for i in range(1,race.PATH.size()): race.advance(race.PATH[i],0.5)
    var cfg := ConfigFile.new()
    check(race.record and cfg.load(race.records.file)==OK and cfg.get_value("trial","best")==race.elapsed,"record saved")
    var best: float = race.best
    race.reset()
    for gate in race.PATH: race.advance(gate,1.0)
    check(not race.record and race.best==best,"slower time preserves record")
    DirAccess.remove_absolute(ProjectSettings.globalize_path(race.records.file))
    quit(1 if failed else 0)
