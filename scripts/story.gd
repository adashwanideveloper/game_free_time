## The mystery: five nights, told as short stages, and after them nights without end.
## Knows nothing about the city; main.gd puts the people and things where a stage wants them.
extends RefCounted

signal began  ## a new stage
signal struck  ## the clock stops at three
signal resumed  ## and goes on
signal night_over
signal finished

const HOUR := 240.0  ## seconds of play for an hour on the clock: slow enough to look around

## Each stage: do = read, go, survive, beat or choose; at = [place, which one, which spot in it].
## hunters, hollow, mourner and keeper say who is out; people is the share of the crowd.
const NIGHTS := [
	{"title": "THE LOST HOUR", "morning": "The clocks went on as if nothing had happened. Twenty-six people were missing, and nobody was looking for them.\n\nNobody but you.", "stages": [
		{"do": "read", "goal": "Look around Mira's room", "at": ["home", 0, 1], "prop": "watch", "clock": [23.6, 23.8], "people": 0.9, "say": "Your sister has been gone for a week. Nobody else remembers that you had one.",
			"note": ["MIRA'S WATCH", "It lies on her desk, and it is ticking. Under it, in her handwriting:\n\n\"You always sleep through it. Everybody does. At three o'clock the city stops for an hour, and things walk about in it. The watch keeps me awake. If I am not back, wind it. And don't let anybody hear it tick.\"\n\nYou wind the watch."]},
		{"do": "read", "goal": "Ask about her at the diner", "at": ["diner", 0, 0], "prop": "notebook", "clock": [23.9, 1.0], "people": 1.0, "say": "She did her homework in the diner every evening. Take the street, there are people about.",
			"note": ["THE GUEST BOOK", "Mira's drawings fill the last pages. A tall man in a hat. Where his face should be she has drawn a clock.\n\nThe waitress frowns at the pictures. \"Funny. I don't know who made these. They were there when I got here.\"\n\nOn the last page: \"The watch came from the PAWN SHOP. The man there was scared of it.\""]},
		{"do": "read", "goal": "Find out where the watch came from", "at": ["PAWN SHOP", 0, 0], "prop": "photo", "clock": [1.2, 2.4], "people": 0.8, "hunters": 1, "sky": "RAIN", "say": "Someone in a dark coat is following you. He will not touch you while people are watching.",
			"note": ["A PHOTOGRAPH", "St. Agnes Children's Clinic, many years ago. Doctors on the steps. One of them holds the watch.\n\nOn the back: \"Dr. Ilse Marrow. She found the hour.\"\n\nThe pawnbroker's pistol lies on the counter. He will not need it. He is standing behind the door, very still, and it is one minute to three."]},
		{"do": "go", "goal": "Get home", "at": ["home", 0, 0], "clock": [3.0, 3.0], "dead": true, "hollow": 4, "say": "Everyone has stopped. You have not. Neither have they."},
		{"do": "survive", "goal": "Hold out until the clocks go on", "at": ["home", 0, 0], "seconds": 60.0, "clock": [3.0, 3.0], "dead": true, "hollow": 5, "say": "The watch is loud in the silence. They can hear it."},
	]},
	{"title": "PEOPLE WHO DO NOT SLEEP", "morning": "In the ledger there was a price for everything: an hour, a year, a child.\n\nThe name on the last page was yours.", "stages": [
		{"do": "read", "goal": "Answer the radio in the hardware shop", "at": ["HARDWARE", 0, 0], "prop": "radio", "clock": [23.2, 0.4], "people": 1.0, "hunters": 1, "say": "A radio is playing in the hardware shop. It says your name.",
			"note": ["A VOICE ON THE RADIO", "\"...if you can hear this at all, you are awake like me. My name is Emil Voss. I mend clocks. I have not slept for eleven years.\n\nThey call themselves the VESPER GROUP. They are not police. They are the ones who sell it. Come to my shop, the one with the CLOCKS, and for God's sake don't come alone through an empty street.\""]},
		{"do": "read", "goal": "Find Emil Voss, the clockmaker", "at": ["CLOCKS", 0, 0], "prop": "notebook", "clock": [0.5, 1.4], "people": 0.8, "hunters": 2, "sky": "OVERCAST", "say": "Two of them now. They wait at corners where nobody stands.",
			"note": ["EMIL'S NOTEBOOK", "The old man sits in his chair. He has not been dead for an hour.\n\n\"The missing are not dead. They have been used up. An hour has to come from somewhere. When a person has no hours left they go on walking, hollow, at three o'clock, looking for more.\n\nVALE carries the key to the Vesper office. He is the thin one with the gun. I was too old to take it from him.\""]},
		{"do": "beat", "who": 0, "goal": "Take the key from VALE", "clock": [1.4, 2.2], "people": 0.5, "hunters": 2, "sky": "RAIN", "say": "He will only fight you where nobody can see. Choose the place yourself."},
		{"do": "read", "goal": "Search the Vesper office", "at": ["VESPER GROUP", 0, 0], "prop": "recorder", "clock": [2.3, 2.9], "people": 0.4, "hunters": 2, "sky": "RAIN",
			"note": ["THE LEDGER", "Names on the left. Hours on the right. On the opposite page the buyers, who have been forty years old for a very long time.\n\n\"Source: St. Agnes. One hour each night, 03:00. The heart must keep beating.\"\n\nThe last entry is three weeks old. \"New heart installed. Female, 9 years. Runs better than any before her.\""]},
		{"do": "read", "goal": "Find the family from the ledger", "at": ["home", 2, 0], "prop": "photo", "clock": [3.0, 3.0], "dead": true, "hollow": 3, "mourner": 1, "say": "Someone is crying in the street. Do not look away from her.",
			"note": ["THE EMPTY FLAT", "Table laid for four. One chair. The man who lives here sleeps standing at the window, and there are tears on his face that he will not remember.\n\nOn the fridge: \"Buy milk. Buy bread. You had a family. YOU HAD A FAMILY.\""]},
		{"do": "go", "goal": "Get home before she finds you", "at": ["home", 0, 0], "clock": [3.0, 3.0], "dead": true, "hollow": 4, "mourner": 1},
	]},
	{"title": "THE PRICE OF AN HOUR", "morning": "He walked past your door all night. Tick. Tick. Tick.\n\nHe could have come in. He was waiting for something.", "stages": [
		{"do": "read", "goal": "Search the garage Vesper uses", "at": ["GARAGE", 0, 0], "prop": "notebook", "clock": [22.8, 0.2], "people": 0.9, "hunters": 2, "sky": "OVERCAST", "say": "Vesper keeps its deliveries in a garage. Whatever they are afraid of, they have bought weapons against it.",
			"note": ["DELIVERY NOTE", "\"One launcher, four rockets. Do NOT use it on the Keeper before the heart is stopped, it only makes him angry. It slows him. It does not stop him.\n\nIf he comes for one of ours, leave them.\""]},
		{"do": "read", "goal": "Listen to the tape at the notary's", "at": ["NOTARY", 0, 1], "prop": "recorder", "clock": [0.3, 1.4], "people": 0.7, "hunters": 3, "sky": "FOG",
			"note": ["TAPE 1: DR. MARROW", "\"My daughter was dying. I asked for one more hour with her. That was all. One hour in which nothing could end.\n\nIt worked. God forgive me, it worked. And at four o'clock I wanted another.\"\n\nThen nothing but a clock, and a woman crying."]},
		{"do": "survive", "goal": "They have found you. Stay alive", "seconds": 100.0, "clock": [1.4, 2.6], "people": 0.25, "hunters": 4, "sky": "STORM", "say": "Headlights at both ends of the street. The people are going indoors."},
		{"do": "go", "goal": "RUN. Get to the clock shop", "at": ["CLOCKS", 0, 0], "clock": [3.0, 3.0], "dead": true, "hollow": 3, "keeper": true, "say": "Tick. Tick. Tick. That is not your watch."},
		{"do": "read", "goal": "Find what Emil knew about the Keeper", "at": ["CLOCKS", 0, 0], "prop": "photo", "clock": [3.0, 3.0], "dead": true, "hollow": 3, "keeper": true,
			"note": ["BEHIND THE LAST CLOCK", "\"He was the first watchmaker, the one who built it for her. When the hour closed he was inside. Now he keeps it.\n\nHe is not evil. He is a lock. He walks to whoever is awake and makes them sleep.\n\nIf he is ever to stop, it must be in St. Agnes, beside the heart.\""]},
		{"do": "go", "goal": "Get home", "at": ["home", 0, 0], "clock": [3.0, 3.0], "dead": true, "hollow": 4, "keeper": true},
	]},
	{"title": "ST. AGNES", "morning": "\"Don't be angry,\" said the voice on the tape. \"It doesn't hurt. I count the seconds and everybody gets to rest.\"\n\nIt was Mira's voice.", "stages": [
		{"do": "read", "goal": "Find the nurse who left St. Agnes", "at": ["home", 3, 1], "prop": "notebook", "clock": [23.0, 0.6], "people": 0.8, "hunters": 3, "sky": "RAIN",
			"note": ["THE NURSE'S DIARY", "\"The clinic closed the year the hour began. We were told to forget it, and most of us did.\n\nThe woman in white in the street is Dr. Marrow. She looks for her daughter. She covers her face because the girl died in the second hour, and she had fallen asleep.\n\nShe cannot bear to be seen. If you look at her, she stands still.\""]},
		{"do": "go", "goal": "Get into St. Agnes", "at": ["ST. AGNES", 0, 0], "clock": [0.7, 2.0], "people": 0.4, "hunters": 4, "sky": "STORM", "say": "Every hunter they have is on the street tonight."},
		{"do": "read", "goal": "Play the tape in the treatment room", "at": ["ST. AGNES", 0, 1], "prop": "recorder", "clock": [2.0, 2.9], "people": 0.0, "hunters": 3, "sky": "STORM",
			"note": ["TAPE 9: DR. MARROW", "\"A clock needs a heart. A frightened one runs too fast. An old one stops. It has to be someone who stays of her own free will.\n\nToday a girl came and asked if it was true that nobody can die in the hour. Her brother is ill, she said. He has been ill since he was born.\"\n\nYou switch the tape off. Your hands are shaking. You have not been ill for three weeks."]},
		{"do": "read", "goal": "Read the last file", "at": ["ST. AGNES", 0, 0], "prop": "notebook", "clock": [3.0, 3.0], "dead": true, "hollow": 4, "mourner": 1,
			"note": ["FILE 27: MIRA", "\"Patient came of her own accord. Condition: that the brother lives.\n\nShe asked if he would remember her. I said nobody would. She thought about it for a while and said: he will. He never listens to anybody.\"\n\nShe is not lost in the hour. She IS the hour."]},
		{"do": "go", "goal": "Get out of here alive", "at": ["home", 0, 0], "clock": [3.0, 3.0], "dead": true, "hollow": 4, "mourner": 1, "keeper": true, "say": "He knows that you know."},
	]},
	{"title": "THREE O'CLOCK", "morning": "", "stages": [
		{"do": "read", "goal": "Take everything you can carry", "at": ["GUNS & TACKLE", 0, 0], "prop": "ammo", "clock": [23.5, 0.8], "people": 0.7, "hunters": 3, "sky": "OVERCAST", "say": "One more night. The guns first, then St. Agnes.",
			"note": ["A NOTE UNDER THE COUNTER", "\"To whoever still wakes up: I sold them their guns and I am sorry. Take what you need.\n\nI had a son. I am almost sure I had a son.\""]},
		{"do": "go", "goal": "Fight your way to St. Agnes", "at": ["ST. AGNES", 0, 0], "clock": [1.0, 2.9], "people": 0.3, "hunters": 5, "sky": "STORM"},
		{"do": "beat", "who": "keeper", "goal": "Stop the Keeper", "clock": [3.0, 3.0], "dead": true, "hollow": 4, "keeper": true, "mortal": true, "say": "Beside the heart he can be hurt. Finish it."},
		{"do": "choose", "goal": "Go to Mira", "at": ["ST. AGNES", 0, 2], "prop": "watch", "clock": [3.0, 3.0], "dead": true, "hollow": 0,
			"note": ["MIRA", "She is sitting on the last bed, holding the clock in both hands as if it were a bird.\n\n\"You found it,\" she says. \"I knew you would. You never listen.\"\n\nIf the clock stops, the hour is over for good. The missing will rest. So will she.\nIf someone else holds it, she can go home. Nobody will remember who that was."]},
	]},
]
const ENDINGS := {
	"stop": ["THE CLOCK STOPS", "She puts the watch in your hand, and it is quiet.\n\nAt four o'clock people wake up in their beds and weep, and do not know why. The empty chairs are empty. On the posters there are names again.\n\nYou are ill once more. You have a year, perhaps two. You remember every hour of hers.\n\nSometimes, at three in the morning, you wind the watch and listen."],
	"stay": ["SOMEONE HAS TO COUNT", "\"It's easy,\" says Mira. \"You just count.\"\n\nAt four o'clock a girl wakes up in a flat that is much too big for her. On the desk lies a watch, and it is ticking. Under it a note in a handwriting she does not know:\n\n\"You always sleep through it. Please go on sleeping.\"\n\nShe has a feeling that she once had a brother."],
}
const ERRANDS := [["A MISSING POSTER", "Another face, another name that nobody knows. You copy it into Mira's book, so that somebody does."], ["AN ANSWERING MACHINE", "\"Hello? It's me. I know nobody lives here. I just wanted to hear the message. She has such a nice voice.\""], ["A CHILD'S LIST", "\"Things that are gone: my tooth. The dog. The man who drove the bus. Things that are still here: me.\""], ["A LETTER WITHOUT AN ADDRESS", "\"I set the alarm for three every night. It never rings. Every morning my shoes are wet.\""], ["A POLICE REPORT", "\"Caller states that her husband has vanished. No record of a husband. Second cup on the table still warm. Closed.\""]]

var night := 0
var index := 0
var elapsed := 0.0  ## seconds in this stage
var running := false
var stages: Array = []
var _was_dead := false


func begin(at_night: int, at_stage := 0) -> void:
	night = at_night
	stages = NIGHTS[night]["stages"] if night < NIGHTS.size() else endless(night)
	index = clampi(at_stage, 0, stages.size() - 1)
	_was_dead = false
	running = true
	_enter()


func title() -> String:
	return NIGHTS[night]["title"] if night < NIGHTS.size() else "THE HOUR GOES ON"


func morning() -> String:
	return NIGHTS[night]["morning"] if night < NIGHTS.size() else "Night %d is over. The names in the book now fill %d pages." % [night + 1, (night - NIGHTS.size() + 1) * 2]


func stage() -> Dictionary:
	return stages[index]


func is_dead_hour() -> bool:
	return running and stage().get("dead", false)


func _enter() -> void:
	elapsed = 0.0
	var dead: bool = stage().get("dead", false)
	if dead and not _was_dead:
		struck.emit()
	elif _was_dead and not dead:
		resumed.emit()
	_was_dead = dead
	began.emit()


## The stage's task is done.
func advance() -> void:
	if not running:
		return
	if index + 1 < stages.size():
		index += 1
		_enter()
		return
	running = false
	if night == NIGHTS.size() - 1:
		finished.emit()
	else:
		night_over.emit()


func tick(delta: float) -> void:
	if not running:
		return
	elapsed += delta
	if stage()["do"] == "survive" and elapsed >= float(stage()["seconds"]):
		advance()


func seconds_left() -> float:
	return maxf(0.0, float(stage().get("seconds", 0.0)) - elapsed)


## The clock creeps through a stage and then waits; nobody is hurried by it.
func time_of_day() -> float:
	var clock: Array = stage()["clock"]
	var from: float = clock[0]
	var to: float = clock[1]
	if to < from:
		to += 24.0
	return fposmod(minf(from + elapsed / HOUR, to), 24.0)


func toughness() -> float:
	return 1.0 + 0.15 * maxi(0, night - NIGHTS.size() + 1)


## After the story: two errands, then the hour, longer and fuller every night.
static func endless(number: int) -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = number * 7919
	var level := number - NIGHTS.size()
	var skies := ["RAIN", "OVERCAST", "STORM", "FOG", "CLEAR"]
	var made: Array = []
	var places := ["home", "diner", "office", "shop", "garage"]
	for i in 2:
		var note: Array = ERRANDS[random.randi() % ERRANDS.size()]
		made.append({"do": "read", "goal": "Find what the missing left behind", "at": [places[random.randi() % places.size()], random.randi_range(1, 4), 0], "prop": ["notebook", "photo", "recorder"][random.randi() % 3], "clock": [23.0 + i, 23.9 + i], "people": 0.8 - 0.3 * i, "hunters": mini(6, 2 + i + level / 2), "sky": skies[random.randi() % skies.size()], "note": note})
	made[1]["clock"] = [0.3, 2.8]
	made.append({"do": "survive", "goal": "Outlast the hour", "seconds": 90.0 + 15.0 * mini(level, 10), "clock": [3.0, 3.0], "dead": true, "hollow": mini(8, 4 + level / 2), "mourner": mini(2, 1 + level / 4), "keeper": level % 2 == 1})
	made.append({"do": "go", "goal": "Get home", "at": ["home", 0, 0], "clock": [3.0, 3.0], "dead": true, "hollow": mini(8, 4 + level / 2), "keeper": true})
	return made


static func clock_text(hour: float) -> String:
	return "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)]
