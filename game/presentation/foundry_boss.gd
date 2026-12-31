extends Node3D

var station := Node3D.new()
var machine := Node3D.new()
var fists: Array[Node3D] = []
var core: MeshInstance3D
var boundary: MeshInstance3D
var countdown: MeshInstance3D
var blast: MeshInstance3D

func build(arena) -> void:
    add_child(station)
    add_child(machine)
    var fight = arena.fight
    fight.ring(Color("62dcff"),station).scale = Vector3(2,1,2)
    var generator := [[Vector3(0,0.12,0),Vector3(2.2,0.24,1.3),"26303b"],
        [Vector3(0,0.8,0),Vector3(0.7,1.2,0.7),"5ce9ff"]]
    for side in [-1,1]:
        generator.append([Vector3(side*0.68,0.85,0),Vector3(0.42,1.6,0.94),"344353"])
        for h in [0.4,1.32]:
            generator.append([Vector3(side*0.68,h,0),Vector3(0.5,0.15,1.0),"ffad33"])
    arena.place(station,arena.model(generator))
    var sign := Label3D.new()
    sign.text = "ГЕНЕРАТОР"
    sign.position.y = 2.45
    sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    sign.modulate = Color("65eaff")
    sign.font_size = 60
    sign.outline_size = 12
    sign.pixel_size = 0.012
    station.add_child(sign)
    var chassis := [[Vector3(0,1.58,0),Vector3(1.95,1.86,1.48),"293445"],
        [Vector3(0,2.38,0),Vector3(2.2,0.48,1.68),"d66520"],
        [Vector3(0,2.78,0),Vector3(1.28,0.52,1.12),"414e5a"],
        [Vector3(0,2.82,0.59),Vector3(1.04,0.18,0.1),"ffea66"]]
    for side in [-1,1]:
        chassis.append([Vector3(side*0.65,0.47,0),Vector3(0.94,0.94,1.72),"161e28"])
        chassis.append([Vector3(side*0.8,2.9,-0.56),Vector3(0.3,1.28,0.34),"18212b"])
        chassis.append([Vector3(side*0.8,3.54,-0.56),Vector3(0.38,0.14,0.42),"ff9d22"])
        chassis.append([Vector3(side*1.25,2.1,0),Vector3(0.82,0.85,1.02),"76818b"])
        var fist := Node3D.new()
        machine.add_child(fist)
        fist.position = Vector3(side*1.55,0,0.44)
        fists.append(fist)
        arena.place(fist,arena.model([
            [Vector3(0,1.75,0),Vector3(0.55,1.25,0.58),"98a4a8"],
            [Vector3(0,1.08,0),Vector3(1.02,0.94,1.18),"e77322"],
            [Vector3(0,0.55,0),Vector3(1.1,0.33,1.25),"202531"],
            [Vector3(0,1.15,0.6),Vector3(0.72,0.18,0.05),"ffe568"]]))
    arena.place(machine,arena.model(chassis))
    core = fight.ring(Color("ffc643"),machine)
    core.position = Vector3(0,1.55,0.79)
    core.rotation.x = PI/2
    core.scale = Vector3.ONE*0.54
    boundary = fight.ring(Color("ff493a"),self)
    countdown = fight.ring(Color("ffdc60"),self)
    blast = fight.ring(Color("ff9030"),self)
    hide()

func refresh(fight, hero, frame: Dictionary) -> void:
    show()
    station.visible = not frame.generator
    station.position = fight.yard.destination+Vector3.UP*0.09
    boundary.hide()
    countdown.hide()
    machine.visible = frame.boss_index>=0
    if not machine.visible:
        blast.hide()
        return
    var b: Dictionary = frame.boss
    var k: int = frame.boss_index*8
    var x: float = frame.robots[k]
    var z: float = frame.robots[k+1]
    var pos := Vector3(x,fight.yard.elevation(z,x),z)
    if machine.position.distance_squared_to(pos)>4:
        machine.position = pos
        machine.reset_physics_interpolation()
    machine.position = pos
    var dir: Vector3 = hero.position-pos
    machine.rotation.y = atan2(dir.x,dir.z)
    var hot: bool = b.hp*2<=b.max_hp
    core.mesh.material.albedo_color = Color.WHITE if frame.robots[k+6]>0 else Color("ff3825" if hot else "ffc643")
    var progress := 1.0-float(b.left)/maxi(1,b.duration) if b.left else 0.0
    for fist in fists: fist.position.y = progress*1.2 if b.slam else -0.15*progress
    if b.left:
        boundary.show()
        countdown.show()
        fight.surface(boundary,b.target,0.1)
        fight.surface(countdown,b.target,0.13)
        boundary.scale = Vector3(b.radius,1,b.radius)
        countdown.scale = Vector3.ONE*maxf(0.05,b.radius*progress)
        blast.show()
        fight.surface(blast,b.target,0.16)
        blast.rotation.x += PI/2
        blast.position.y += (1.0-progress)*8.0
        blast.scale = Vector3.ONE*0.65
        if b.slam: blast.hide()
    else:
        blast.hide()
    if b.impact: fight.splash(b.target,b.radius)
