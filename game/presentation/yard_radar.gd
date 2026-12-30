extends Control

var garage

func _draw() -> void:
    var yard = garage.yard
    var hero = garage.arena.hero
    var scale_map: float = 86.0/yard.limit
    draw_rect(Rect2(-92,-92,184,184),Color("0c1926e6"))
    draw_rect(Rect2(-86,-86,172,172),Color("6d8496"),false,1)
    for side in [-1,1]:
        var edge: float = yard.HIGH*scale_map
        draw_rect(Rect2(-86,-86 if side<0 else edge,172,86-edge),Color("ff88352e" if side<0 else "30dfdc2e"))
    for pad in yard.pads:
        draw_circle(pad*scale_map,1.6,Color("798d9b"))
    if garage.frame.hatch!=Vector2.ZERO:
        draw_arc(garage.frame.hatch*scale_map,6,0,TAU,20,Color("ffce40"),2)
    var data: PackedFloat32Array = garage.frame.robots
    for i in range(0,data.size(),8):
        if data[i+2]>0:
            draw_circle(Vector2(data[i],data[i+1])*scale_map,4 if data[i+3]>100 else 3,Color("ff6558"))
    if garage.frame.complete: draw_circle(Vector2(0,yard.EXIT.z)*scale_map,5,Color("50ffc0"))
    var point := Vector2(hero.position.x,hero.position.z)*scale_map
    var forward := Vector2.UP.rotated(-garage.arena.cam.yaw)
    draw_colored_polygon(PackedVector2Array([point+forward*13,point+forward.rotated(2.3)*7,point+forward.rotated(-2.3)*7]),Color.WHITE)
