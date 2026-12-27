extends SceneTree

const Curves = preload("res://sim/idle_curves.gd")
const Money = preload("res://sim/idle_money.gd")

func _initialize() -> void:
	for q in range(1, 514):
		var bound := Curves.threshold(q)
		if Curves.points(bound) != q or Curves.points(Money.sub(bound, "1")) != q - 1:
			push_error("Boundary " + str(q))
			quit(1)
			return
	for pair in [[513, "446173020798704141767856875663"], [529, "999999999999999999999900000000"],
			[1000, "419543118167137513446082144118619675761"],
			[4097, "101815060396727276353387928499667637423806190479064470387608831067000826"]]:
		if Curves.threshold(pair[0]) != pair[1]:
			push_error("Extended " + str(pair[0]))
			quit(1)
			return
	var samples := [[200, "3600", "44805089"], [201, "3645", "45701191"], [250, "6699", "120596841"],
			[300, "12468", "324597013"], [500, "149558", "17036440880"], [1000, "74529466", "339988910226985"]]
	for pair in samples:
		if Curves.revenue(0, pair[0]) != pair[1] or Curves.price(0, pair[0]) != pair[2]:
			push_error("Curve " + str(pair[0]))
			quit(1)
			return
	for index in 24:
		for level in [200, 201, 250, 300, 500, 1000, 1001]:
			if Money.cmp(Curves.revenue(index, level + 1), Curves.revenue(index, level)) <= 0 or Money.cmp(Curves.price(index, level + 1), Curves.price(index, level)) <= 0:
				push_error("Non-increasing " + str(index) + "/" + str(level))
				quit(1)
				return
	print("Curves pass. 24 buildings through 1002, exact point boundaries through 513 and sparse extension through 4097.")
	quit()
