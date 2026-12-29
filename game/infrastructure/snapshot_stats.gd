extends RefCounted

# Count missing host tick IDs, not radio packets. Late ordered frames also count.
const WINDOW := 180
var newest := 0
var first := 0
var missing := 0
var total := 0
var gaps: Array[int] = []
var last_arrival := 0

func record(id: int) -> void:
    if id<=newest: return
    if not first: first = id
    var oldest := maxi(first,id-WINDOW+1)
    while not gaps.is_empty() and gaps[0]<oldest: gaps.pop_front()
    for skipped in range(maxi(oldest,newest+1),id): gaps.append(skipped)
    newest = id
    total = id-oldest+1
    missing = gaps.size()
    last_arrival = Time.get_ticks_msec()

func summary() -> String:
    if not newest: return "Ждём данные"
    var text := "Пропуски %d/%d" % [missing,total]
    var age := Time.get_ticks_msec()-last_arrival
    if age>=150: text += "   •   Нет данных %d мс" % age
    return text
