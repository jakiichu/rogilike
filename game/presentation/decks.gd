extends Node3D

# The player, robots and walls use the same local XZ plane on each landing.
var platform := StaticBody3D.new()
var paint := Node3D.new()
var signs := []

func build(arena) -> void:
    add_child(platform)
    arena.block(platform,Vector3(0,-0.4,0),Vector3(42,0.8,42))
    add_child(paint)
    var parts := []
    for side in [-1,1]:
        for i in range(-20,21,4):
            parts.append([Vector3(side*18,0.04,i),Vector3(0.13,0.03,2),"ffba36"])
        for j in range(3):
            var sign := Label3D.new()
            sign.position = Vector3(side*11,4+j*12,-22)
            sign.pixel_size = 0.045
            sign.font_size = 95
            sign.outline_size = 10
            sign.text = "0%d" % (j+1)
            arena.add_child(sign)
            signs.append(sign)
    arena.place(paint,arena.model(parts))
    for j in 3:
        var level := Node3D.new()
        arena.add_child(level)
        level.position.y = j*12
        var structure := [[Vector3(0,-0.43,0),Vector3(42,0.8,42),"364753" if j%2==0 else "543d39"]]
        for side in [-1,1]:
            for z in [-21,21]:
                structure.append([Vector3(side*21,5,z),Vector3(1,11,1),"253342"])
                structure.append([Vector3(side*21,4,z),Vector3(1.1,0.6,1.1),"ffad21"])
            structure.append([Vector3(0,-0.5,side*21),Vector3(43,0.55,0.2),"ffad21"])
        for i in range(-20,21,4):
            structure.append([Vector3(i,-0.02,0),Vector3(0.04,0.02,42),"75818a"])
            structure.append([Vector3(0,-0.02,i),Vector3(42,0.02,0.04),"75818a"])
        arena.place(level,arena.model(structure))
        signs.append(level)

func set_floor(index: int) -> void:
    position.y = maxi(0,index)*12
    platform.collision_layer = 1 if index>0 else 0
    paint.visible = index>=0
    for node in signs:
        node.visible = index>=0 and int(node.position.y/12)==index
    reset_physics_interpolation()
