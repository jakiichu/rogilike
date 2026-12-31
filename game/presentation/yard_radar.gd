extends Control

var garage

func _draw() -> void:
    var yard = garage.yard
    var hero = garage.arena.hero
    var scale_map: float = 86.0/yard.limit
    draw_rect(Rect2(-92,-92,184,184),Color("0c1926e6"))
    draw_rect(Rect2(-86,-86,172,172),Color("6d8496"),false,1)
    yard.draw_map(self,scale_map)
    for pad in yard.pads:
        draw_circle(pad*scale_map,1.6,Color("798d9b"))
    garage.sites.draw_map(self,scale_map)
    if garage.frame.hatch!=Vector2.ZERO:
        draw_arc(garage.frame.hatch*scale_map,6,0,TAU,20,Color("ffce40"),2)
    var data: PackedFloat32Array = garage.frame.robots
    var traits: PackedFloat32Array = garage.frame.enemy_traits
    for i in range(0,data.size(),8):
        if data[i+2]>0:
            var slot := int(i/8)
            var t: int = slot*garage.arena.fight.TRAIT_STRIDE
            var pos := Vector2(data[i],data[i+1])*scale_map
            if traits[t+1]>=0:
                draw_colored_polygon(PackedVector2Array([pos+Vector2(-4,-3),pos+Vector2(4,-3),pos+Vector2(0,4)]),Color("ff9933" if traits[t+6]>0 else "69faff"))
            else:
                draw_circle(pos,4 if data[i+3]>100 else 3,Color("ff65d5") if garage.frame.elites & (1<<slot) else Color("ff6558"))
            if traits[t]>0:
                draw_arc(pos,5,0,TAU,12,garage.arena.fight.MOD_COLORS[int(traits[t])],1.5)
    var dest := Vector2(yard.destination.x,yard.destination.z)*scale_map
    if not garage.frame.generator: draw_rect(Rect2(dest-Vector2.ONE*5,Vector2.ONE*10),Color("67dfff"),false,2)
    if garage.frame.evacuation: draw_circle(dest,5,Color("50ffc0"))
    if garage.frame.boss_index>=0:
        var k: int = garage.frame.boss_index*8
        draw_circle(Vector2(data[k],data[k+1])*scale_map,7,Color("ff7429"))
    var point := Vector2(hero.position.x,hero.position.z)*scale_map
    var forward := Vector2.UP.rotated(-garage.arena.cam.yaw)
    draw_colored_polygon(PackedVector2Array([point+forward*13,point+forward.rotated(2.3)*7,point+forward.rotated(-2.3)*7]),Color.WHITE)
