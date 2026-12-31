## The rules of the hunt: the clock, the money and the hourly reveal. Knows nothing about the city.
extends RefCounted

signal released  ## the hunters are let loose
signal warned  ## ten seconds until the reveal
signal revealed(hour: int)
signal paid(amount: int)
signal survived

const CONTRACTS := [
	{"name": "ONE EVENING", "hours": 6, "start": 18.0},
	{"name": "ONE NIGHT", "hours": 12, "start": 20.0},
	{"name": "THE FULL 24", "hours": 24, "start": 12.0},
]
const HOUR := 60.0  ## seconds of play in one hour of the hunt
const HEAD_START := 18.0
const WARNING := 10.0
const RATE := 10000  ## hour n pays n times this

var hours := 6
var start := 18.0
var elapsed := 0.0
var money := 0
var over := false


func setup(contract: int) -> void:
	hours = CONTRACTS[contract]["hours"]
	start = CONTRACTS[contract]["start"]


static func prize(hour: int) -> int:
	return hour * RATE


static func total(for_hours: int) -> int:
	return RATE * for_hours * (for_hours + 1) / 2


func hour() -> int:
	return int(elapsed / HOUR)


func until_reveal() -> float:
	return HOUR - fmod(elapsed, HOUR)


## Game seconds left, for a 24-hour style clock.
func left() -> float:
	return maxf(0.0, (hours * HOUR - elapsed) * 3600.0 / HOUR)


func time_of_day() -> float:
	return fposmod(start + elapsed / HOUR, 24.0)


## How many hunters should be on the street by now.
func hunters() -> int:
	if elapsed < HEAD_START:
		return 0
	return mini(6, 2 + hour() / (1 if hours <= 6 else (2 if hours <= 12 else 4)))


func tick(delta: float) -> void:
	if over:
		return
	var before := elapsed
	elapsed += delta
	if before < HEAD_START and elapsed >= HEAD_START:
		released.emit()
	var final := hour() >= hours - 1
	if not final and fmod(before, HOUR) < HOUR - WARNING and fmod(elapsed, HOUR) >= HOUR - WARNING:
		warned.emit()
	if int(elapsed / HOUR) > int(before / HOUR):
		money += prize(hour())
		paid.emit(prize(hour()))
		if hour() >= hours:
			over = true
			survived.emit()
		else:
			revealed.emit(hour())


func stop() -> void:
	over = true


static func cash(amount: int) -> String:
	var digits := str(amount)
	var out := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += ","
		out += digits[i]
	return "$" + out
