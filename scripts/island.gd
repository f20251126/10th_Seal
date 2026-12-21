extends Node
## Island layout and terrain shared by every script and every player.
## Godot's forward is -Z, so "north" (inland, up the trails) is -Z. Helpers take (x, north).

const SEA := -0.55
const TRAIL_X := [-28.0, 0.0, 28.0]
const TRAIL_LEN := 40.0
const MIN_X := -80.0
const MAX_X := 80.0
const MIN_N := -44.0
const MAX_N := 292.0

# First checkpoint: Salt Landing
const CHAPTER := "Salt Landing"
const CLUE := "Follow the tree that drinks the tide."
const OPTIONS := ["Mangrove", "Broken pier", "Fig grove"]
const ANSWER := 0
const JOURNAL := "The tide took our boat. Mira tied the first seal to a mangrove root."

# Second checkpoint: the long jungle path to the mountain
const CHAPTER2 := "The Whispering Jungle"
const CLUE2 := "Climb to where the river is born. The seal sleeps behind the falling water."
const OPTIONS2 := ["Eagle Rock", "Cave of Bells", "Waterfall"]
const ANSWER2 := 2
const JUNGLE_GATE_N := 54.0       # wall north of the first shrines; opens when the first seal is claimed
const REST := 125.0               # Traveller's Rest: a safe camp halfway along the path
const AMBUSH_N := 155.0           # bandit ambush camp beside the path
const PLAZA_N := 192.0            # mountain foot: second seal stone and fire
const C2_GATE_N := 204.0          # wall with the three mountain gates
const C2_GATE_X := [-22.0, 0.0, 22.0]
const C2_SHRINE_N := 236.0
const C2_SHRINE_X := [-27.0, 0.0, 27.0]
const C2_LEDGE := 12.0            # how far the shrine ledges sit above the mountain foot
const GATE_LINES := [28.0, 54.0, 204.0]
## Journals on the remains of earlier travellers along the path. Read together they point to the answer.
const REMAINS := [
    [66.0, 4.0, "Day 9. The jungle gate closed behind us. Asha says the second seal waits on the mountain to the north."],
    [88.0, -4.5, "Bandits took our water at night. We follow the stream north now; water always leads uphill, to where it is born."],
    [110.0, 4.5, "Ravi climbed Eagle Rock to look for the seal. He never came down. Nothing up there but wind and bones."],
    [142.0, -4.5, "We rested at the old camp and the fire kept the beasts away. Past it, the bandits have a camp by the path. Go quietly."],
    [168.0, 4.0, "Bells ring in the cave on the mountain, but only the wind lives there. Do not trust the bells."],
    [186.0, -4.0, "I can see the mountain. A stream falls from the cliff like a curtain, and behind it something shines."],
]

## What each traveller is good at (shown on the title screen, in the backpack and with /role).
const ABILITIES := [
    "Scout: runs faster and hits harder with the pistol (+4 damage).",
    "Climber: scales cliffs and steep slopes without climbing picks.",
    "Medic: bandages heal more (+50) and also heal crewmates standing close by.",
    "Mechanic: crafts ladders, picks and flares for half the timber.",
    "Historian: translates the seal stones and reads extra meaning in old journals.",
    "Forager: two timber per axe chop and extra meat from every hunt.",
    "Quartermaster: starts with extra rounds and supplies, and finds more ammo in chests.",
]
## Class skills: each role has one active skill on R, with a cooldown in seconds.
const SKILLS := [
    {"name": "Dash", "cd": 120.0, "about": "a burst of speed for 3 seconds"},
    {"name": "Leap", "cd": 12.0, "about": "a huge jump up and forward, over rocks and gaps"},
    {"name": "Healing circle", "cd": 40.0, "about": "heals you and every crewmate within 9 m by 35"},
    {"name": "Turret", "cd": 60.0, "about": "sets down an auto-turret that shoots enemies within 18 m for 20 seconds"},
    {"name": "Seal of stillness", "cd": 45.0, "about": "freezes every enemy within 14 m for 5 seconds (Guardians for 2)"},
    {"name": "Camouflage", "cd": 40.0, "about": "animals and enemies lose track of you for 10 seconds"},
    {"name": "Supply drop", "cd": 75.0, "about": "gives you and crew within 10 m +12 rounds and a bandage"},
]


func ability_text(i: int) -> String:
    return ABILITIES[i] + "\nSkill (R): " + SKILLS[i].name + ": " + SKILLS[i].about + " (every %d s)." % int(SKILLS[i].cd)


## Crafting recipes (open the backpack with B). The Mechanic pays half the timber.
const RECIPES := {
    "ladder": {"name": "Rope ladder", "wood": 6, "ammo": 0, "about": "Place it at the Broken Ridge so the whole crew can climb up."},
    "picks": {"name": "Climbing picks", "wood": 4, "ammo": 4, "about": "Lets you scale cliffs and steep slopes yourself."},
    "flares": {"name": "Flare", "wood": 1, "ammo": 2, "about": "One more flare (X) to mark a spot for the crew."},
}
const RIDGE_N := 61.0              # the Broken Ridge: a cliff across the jungle just past the Jungle Gate
const RIDGE_H := 5.5

# Third checkpoint: the Ember Caves behind the waterfall (built far east, deep below the island)
const CHAPTER3 := "The Ember Caves"
const CAVE_X0 := 130.0          # cave runs east from here...
const CAVE_X1 := 440.0          # ...to the Fire Guardian's hall (about 310 m)
const CAVE_Y := -60.0
const EMBER_X := 275.0          # Ember Camp: halfway checkpoint
const RAIDER_X := 225.0         # cave raiders' camp
const LAVA_X := [300.0, 350.0]  # lava hall
const LEDGE_X := 383.0          # a high ledge: needs a rope ladder or climbing picks
const LEDGE_H := 4.2
const BOSS_X := 420.0           # the Fire Guardian's hall
const REMAINS3 := [
    [150.0, "We went in behind the falling water. The air grows warm the deeper you go. Bring torches."],
    [200.0, "Raiders live in these caves. They took the old travellers' guns. If you beat them, take the guns back."],
    [262.0, "We made a camp by the warm stones. The fire keeps the dark away. Past here, the floor glows red."],
    [338.0, "Do not touch the glowing rock. Cross on the stones. Mira slipped and we lost her pack."],
    [376.0, "A wall of rock blocks the way. We need a rope ladder, or the climber's picks."],
    [405.0, "The last guardian is made of fire. It breathes flame: hide behind the pillars. When its chest glows, it throws fire. Keep moving."],
]

const ROLES := ["Scout", "Climber", "Medic", "Mechanic", "Historian", "Forager", "Quartermaster"]
const ROLE_COLORS := [Color("#e5a950"), Color("#519797"), Color("#d77f74"), Color("#7f9c65"), Color("#a78caf"), Color("#c78b54"), Color("#7392bd")]

# Where things stand (x, north)
const CAMP := Vector2(0, 0)
const BONFIRE := Vector2(-5, 2)
const SEAL := Vector2(-2.7, 3.2)
const STEPWELL := Vector2(48, 14)
const BANDIT_CAMP := Vector2(-40, 12)

## Every creature on the island. kind: prey (flees), neutral (charges only when hurt), predator, bandit, gunner, boss.
const SPECIES := {
    "deer":    {"model": "res://assets/animals/deer.glb", "head": 1.45, "hp": 16, "walk": 1.3, "run": 6.0, "kind": "prey", "meat": 3},
    "stag":    {"model": "res://assets/animals/stag.glb", "head": 1.75, "hp": 24, "walk": 1.3, "run": 6.0, "kind": "prey", "meat": 4},
    "pig":     {"model": "res://assets/animals/pig.glb", "head": 0.75, "hp": 14, "walk": 0.9, "run": 3.6, "kind": "prey", "meat": 3},
    "alpaca":  {"model": "res://assets/animals/alpaca.glb", "head": 1.6, "hp": 16, "walk": 1.1, "run": 4.8, "kind": "prey", "meat": 3},
    "fox":     {"model": "res://assets/animals/fox.glb", "head": 0.5, "hp": 8, "walk": 1.4, "run": 6.5, "kind": "prey", "meat": 1},
    "horse":   {"model": "res://assets/animals/horse.glb", "head": 1.8, "hp": 30, "walk": 1.4, "run": 7.0, "kind": "prey", "meat": 0},
    "bull":    {"model": "res://assets/animals/bull.glb", "head": 1.5, "hp": 40, "walk": 1.0, "run": 5.2, "kind": "neutral", "meat": 5, "dmg": 14, "rate": 2.2, "reach": 2.6},
    "wolf":    {"model": "res://assets/animals/wolf.glb", "head": 0.85, "hp": 18, "walk": 1.5, "run": 5.6, "kind": "predator", "meat": 1, "dmg": 7, "rate": 1.2, "reach": 1.9, "aggro": 12.0},
    "tiger":   {"model": "res://assets/animals/tiger.gltf", "head": 1.12, "hp": 28, "walk": 1.4, "run": 6.2, "kind": "predator", "meat": 3, "dmg": 9, "rate": 1.4, "reach": 2.2, "aggro": 13.0},
    "lion":    {"model": "res://assets/animals/lion.gltf", "head": 1.2, "hp": 34, "walk": 1.3, "run": 5.6, "kind": "predator", "meat": 3, "dmg": 12, "rate": 2.0, "reach": 2.4, "aggro": 13.0},
    "bear":    {"model": "res://assets/animals/bear.gltf", "head": 1.3, "hp": 44, "walk": 1.1, "run": 4.4, "kind": "predator", "meat": 4, "dmg": 16, "rate": 2.3, "reach": 2.4, "aggro": 11.0},
    "bandit":  {"model": "", "head": 1.7, "hp": 24, "walk": 1.4, "run": 4.6, "kind": "bandit", "dmg": 6, "rate": 1.8, "reach": 1.9, "aggro": 14.0},
    "gunner":  {"model": "", "head": 1.7, "hp": 20, "walk": 1.4, "run": 4.2, "kind": "gunner", "dmg": 5, "rate": 2.6, "reach": 18.0, "aggro": 20.0},
    "phantomhound": {"model": "res://assets/castle/ghost.glb", "head": 1.55, "hp": 20, "walk": 1.8, "run": 5.6, "kind": "predator", "dmg": 7, "rate": 1.0, "reach": 1.9, "aggro": 14.0, "hover": 0.7},
    "armourknight": {"model": "res://assets/castle/skeletons/Skeleton_Warrior.glb", "head": 1.75, "hp": 70, "walk": 1.4, "run": 2.8, "kind": "predator", "dmg": 13, "rate": 2.0, "reach": 2.6, "aggro": 10.0, "blade": true},
    "dragon": {"model": "proc:dragon", "head": 12.0, "hp": 640, "walk": 3.0, "run": 6.0, "kind": "dragonboss", "dmg": 24, "rate": 2.2, "reach": 7.0, "aggro": 60.0},
    "phantom": {"model": "proc:phantom", "head": 7.0, "hp": 380, "walk": 2.2, "run": 3.6, "kind": "ghostboss", "dmg": 18, "rate": 2.0, "reach": 4.2, "aggro": 24.0},
    "frostwolf": {"model": "res://assets/animals/wolf.glb", "head": 0.9, "hp": 22, "walk": 1.6, "run": 6.0, "kind": "predator", "meat": 1, "dmg": 8, "rate": 1.1, "reach": 1.9, "aggro": 15.0, "tint": "frost"},
    "frostbear": {"model": "res://assets/animals/bear.gltf", "head": 1.7, "hp": 85, "walk": 1.2, "run": 4.6, "kind": "predator", "meat": 2, "dmg": 16, "rate": 1.6, "reach": 2.4, "aggro": 12.0, "tint": "frost"},
    "icegiant": {"model": "res://assets/monsters/guardian.glb", "head": 7.6, "hp": 420, "walk": 2.0, "run": 3.7, "kind": "iceboss", "dmg": 26, "rate": 2.2, "reach": 6.0, "aggro": 26.0, "tint": "ice"},
    "jackal": {"model": "res://assets/animals/wolf.glb", "head": 0.7, "hp": 14, "walk": 1.7, "run": 6.4, "kind": "predator", "meat": 1, "dmg": 6, "rate": 0.9, "reach": 1.8, "aggro": 15.0, "tint": "sand"},
    "sentinel": {"model": "res://assets/monsters/guardian.glb", "head": 2.7, "hp": 60, "walk": 1.3, "run": 2.5, "kind": "predator", "dmg": 14, "rate": 2.1, "reach": 2.7, "aggro": 11.0, "tint": "clay"},
    "riverboss": {"model": "res://assets/monsters/guardian.glb", "head": 6.4, "hp": 330, "walk": 1.8, "run": 3.1, "kind": "riverboss", "dmg": 20, "rate": 2.2, "reach": 4.8, "aggro": 24.0, "tint": "river"},
    "magmahound": {"model": "res://assets/animals/wolf.glb", "head": 0.95, "hp": 24, "walk": 1.6, "run": 6.0, "kind": "predator", "meat": 1, "dmg": 9, "rate": 1.1, "reach": 2.0, "aggro": 13.0, "tint": "magma"},
    "cavebear": {"model": "res://assets/animals/bear.gltf", "head": 1.45, "hp": 70, "walk": 1.1, "run": 4.6, "kind": "predator", "meat": 5, "dmg": 20, "rate": 2.2, "reach": 2.6, "aggro": 12.0, "tint": "cave"},
    "fireboss": {"model": "res://assets/monsters/guardian.glb", "head": 5.4, "hp": 260, "walk": 1.8, "run": 3.2, "kind": "fireboss", "dmg": 22, "rate": 2.0, "reach": 4.4, "aggro": 20.0, "tint": "fire"},
    "guardian2": {"model": "res://assets/monsters/guardian.glb", "head": 4.6, "hp": 120, "walk": 1.7, "run": 3.0, "kind": "boss", "dmg": 16, "rate": 2.3, "reach": 3.8, "aggro": 12.0, "tint": "wind"},
    "guardian": {"model": "res://assets/monsters/guardian.glb", "head": 4.1, "hp": 70, "walk": 1.6, "run": 2.8, "kind": "boss", "dmg": 15, "rate": 2.3, "reach": 3.6, "aggro": 9.5},
}

## Where everything starts: [id, species, x, n]. Shrine guardians are guardian0..2.
const CREATURES := [
    ["deer1", "deer", -46, 20], ["deer2", "deer", -49, 23], ["deer3", "deer", -43, 25], ["stag1", "stag", -52, 38],
    ["pig1", "pig", 18, 5], ["pig2", "pig", 21, 8], ["alpaca1", "alpaca", -28, 5], ["alpaca2", "alpaca", -31, 7],
    ["fox1", "fox", 8, 20], ["fox2", "fox", -60, 50], ["horse1", "horse", -60, 8], ["horse2", "horse", -63, 11],
    ["bull1", "bull", 27, -1], ["bull2", "bull", 31, 1],
    ["tiger1", "tiger", -21, 18], ["lion1", "lion", 23, 21], ["bear1", "bear", 40, 50],
    ["wolf1", "wolf", -40, 58], ["wolf2", "wolf", -43, 61], ["wolf3", "wolf", -37, 62],
    ["bandit1", "bandit", -38, 10], ["bandit2", "bandit", -42, 14], ["bandit3", "bandit", -36, 15], ["gunner1", "gunner", -44, 9],
    ["guardian0", "guardian", -28, 43], ["guardian1", "guardian", 0, 43], ["guardian2", "guardian", 28, 43],
    # Chapter 2: the jungle path (positions are offsets from the path where noted in world.gd)
    ["c2lion1", "lion", 16, 62], ["c2deer1", "deer", -18, 76], ["c2deer2", "deer", -21, 79], ["c2fox1", "fox", 14, 84],
    ["c2tiger1", "tiger", 12, 96], ["c2wolf1", "wolf", -16, 104], ["c2wolf2", "wolf", -19, 107], ["c2wolf3", "wolf", -14, 109], ["c2wolf4", "wolf", -18, 111],
    ["c2stag1", "stag", 20, 118], ["c2pig1", "pig", -16, 136], ["c2pig2", "pig", -19, 138], ["c2bear1", "bear", 16, 140],
    ["c2bandit1", "bandit", 12, 152], ["c2bandit2", "bandit", 15, 157], ["c2bandit3", "bandit", 10, 159], ["c2gunner1", "gunner", 17, 154], ["c2gunner2", "gunner", 18, 160],
    ["c2tiger2", "tiger", -13, 174], ["c2alpaca1", "alpaca", 14, 180], ["c2wolf5", "wolf", 18, 188], ["c2wolf6", "wolf", 21, 190],
    ["c2guardian0", "guardian2", -27, 238], ["c2guardian1", "guardian2", 0, 238], ["c2guardian2", "guardian2", 27, 238],
    # Chapter 3: the cave. For c3 creatures the numbers are [distance along the cave, offset from its centre line].
    ["c3hound1", "magmahound", 168, -2], ["c3hound2", "magmahound", 170, 1.5], ["c3hound3", "magmahound", 172, -0.5],
    ["c3bear1", "cavebear", 192, 1],
    ["c3bandit1", "bandit", 221, -3], ["c3bandit2", "bandit", 226, 3], ["c3bandit3", "bandit", 230, -1], ["c3gunner1", "gunner", 233, 4], ["c3gunner2", "gunner", 218, 4],
    ["c3hound4", "magmahound", 248, -1.5], ["c3hound5", "magmahound", 251, 1.5],
    ["c3bear2", "cavebear", 292, 0],
    ["c3hound6", "magmahound", 358, -2], ["c3hound7", "magmahound", 361, 2], ["c3hound8", "magmahound", 364, 0],
    ["c3bandit4", "bandit", 393, -2], ["c3gunner3", "gunner", 397, 3],
    ["c3fireboss", "fireboss", 426, 0],
    # chapter 4: [id, species, x along the valley, sideways offset from the road]
    ["c4jackal1", "jackal", 524, 9], ["c4jackal2", "jackal", 526, 11], ["c4jackal3", "jackal", 522, 12], ["c4jackal4", "jackal", 528, 8],
    ["c4bandit1", "bandit", 574, -9], ["c4bandit2", "bandit", 581, -12], ["c4bandit3", "bandit", 577, -15], ["c4bandit4", "bandit", 584, -7],
    ["c4gunner1", "gunner", 572, -16], ["c4gunner2", "gunner", 586, -14],
    ["c4jackal5", "jackal", 640, -8], ["c4jackal6", "jackal", 642, -10], ["c4jackal7", "jackal", 638, -11], ["c4jackal8", "jackal", 644, -7],
    ["c4sentinel1", "sentinel", 668, 6],
    ["c4sentinel2", "sentinel", 758, -7], ["c4sentinel3", "sentinel", 790, 7], ["c4sentinel4", "sentinel", 818, -6],
    ["c4jackal9", "jackal", 788, 10], ["c4jackal10", "jackal", 790, 12], ["c4jackal11", "jackal", 786, 13], ["c4jackal12", "jackal", 792, 9], ["c4jackal13", "jackal", 789, 7],
    ["c4gunner3", "gunner", 832, -13], ["c4gunner4", "gunner", 836, 13],
    ["c4bandit5", "bandit", 852, -4], ["c4bandit6", "bandit", 856, 5], ["c4bandit7", "bandit", 860, -2],
    ["c4sentinel5", "sentinel", 846, 8], ["c4sentinel6", "sentinel", 872, -8],
    ["c4sentinel7", "sentinel", 930, 10], ["c4sentinel8", "sentinel", 955, -10], ["c4sentinel9", "sentinel", 980, 9],
    ["c4jackal14", "jackal", 945, -14], ["c4jackal15", "jackal", 947, -16], ["c4jackal16", "jackal", 943, -12], ["c4jackal17", "jackal", 949, -15],
    ["c4gunner5", "gunner", 968, -18], ["c4bandit8", "bandit", 965, 16],
    ["c4riverboss", "riverboss", 1028, 0],
    # chapter 4, the Frozen Pass: [id, species, x, sideways offset]; the third letter of the id is the route
    # (n = north ridge, m = middle / frozen lake, s = south gorge)
    ["snmwolf1", "frostwolf", 1250, 8], ["snmwolf2", "frostwolf", 1252, 10], ["snmwolf3", "frostwolf", 1248, 11],
    ["snnwolf1", "frostwolf", 1330, 6], ["snnwolf2", "frostwolf", 1332, 8], ["snnwolf3", "frostwolf", 1328, 9], ["snnwolf4", "frostwolf", 1334, 5], ["snnwolf5", "frostwolf", 1331, 4],
    ["snnbear1", "frostbear", 1390, -5],
    ["snnwolf6", "frostwolf", 1440, -6], ["snnwolf7", "frostwolf", 1442, -8], ["snnwolf8", "frostwolf", 1438, -9], ["snnwolf9", "frostwolf", 1444, -5],
    ["snmbear1", "frostbear", 1365, 6], ["snmbear2", "frostbear", 1420, -6],
    ["snmwolf4", "frostwolf", 1462, 6], ["snmwolf5", "frostwolf", 1464, 8], ["snmwolf6", "frostwolf", 1460, 9],
    ["snsbandit1", "bandit", 1376, 4], ["snsbandit2", "bandit", 1382, -4], ["snsbandit3", "bandit", 1386, 3], ["snsbandit4", "bandit", 1379, -2],
    ["snsgunner1", "gunner", 1390, 5], ["snsgunner2", "gunner", 1373, -5],
    ["snsbear1", "frostbear", 1452, 4],
    ["snmwolf7", "frostwolf", 1560, 8], ["snmwolf8", "frostwolf", 1562, 10], ["snmwolf9", "frostwolf", 1558, 11], ["snmwolf10", "frostwolf", 1564, 7],
    ["snmbear3", "frostbear", 1588, -7], ["snmbear4", "frostbear", 1596, 7],
    ["snmbandit5", "bandit", 1610, -5], ["snmgunner3", "gunner", 1614, 6],
    ["snmicegiant", "icegiant", 1656, 0],
    # chapter 5, the Giggling Castle: [id, species, x, north]
    ["csknight1", "armourknight", 1874, 6], ["csknight2", "armourknight", 1874, -6],
    ["cshound1", "phantomhound", 1985, 6], ["cshound2", "phantomhound", 1987, -5], ["cshound3", "phantomhound", 1983, 0],
    ["cshound4", "phantomhound", 2122, 7], ["cshound5", "phantomhound", 2124, 9], ["cshound6", "phantomhound", 2120, 5], ["cshound7", "phantomhound", 2126, 6],
    ["csknight3", "armourknight", 2018, 7], ["csknight4", "armourknight", 2028, -5], ["csknight5", "armourknight", 2132, -8],
    ["csphantom", "phantom", 2148, 0],
    ["csdragon", "dragon", 2236, 0],
]

# ------------------------------------------------------------------ chapter 5: the giggling castle
# Over the Frozen Pass stands a haunted (and rather silly) castle. Rooms in a row along +x:
# courtyard (checkpoint) - dancing-armour hall - library (plate + lever) - hall of hidden floors (lantern) -
# bouncy bedroom - kitchen (twin levers) - tea party (checkpoint) - gallery - ballroom (the Phantom) - throne room.
const CHAPTER_CASTLE := "The Giggling Castle"
const CASTLE_START := 1760.0
const CS_Y := 0.0
const CS_ROOMS := [
    # [name, x0, x1, half width]
    ["Courtyard", 1796.0, 1840.0, 18.0], ["Hall of Dancing Skeletons", 1840.0, 1880.0, 10.0], ["Library", 1880.0, 1920.0, 12.0],
    ["Hall of Hidden Floors", 1920.0, 1965.0, 10.0], ["Bouncy Bedroom", 1965.0, 2005.0, 12.0], ["Kitchen", 2005.0, 2045.0, 12.0],
    ["Ghost Tea Party", 2045.0, 2070.0, 10.0], ["Gallery", 2070.0, 2115.0, 11.0], ["Ballroom", 2115.0, 2175.0, 18.0], ["Throne Room", 2175.0, 2200.0, 10.0],
    ["Dragon's Roost", 2200.0, 2262.0, 22.0],
]
const CS_CAMP_X := 1814.0
const CS_TEA_X := 2057.0
const CS_PIT := [1931.0, 1956.0]        # the chasm in the Hall of Hidden Floors
const CS_PLATE := Vector2(1902.0, -6.0)  # library pressure plate (x, north)
const CS_GATE1_X := 1918.0
const CS_LEVERS := {1: Vector2(1925.0, 6.0), 2: Vector2(1960.0, -6.0), 3: Vector2(2013.0, -9.5), 4: Vector2(2037.0, 9.5)}
const CS_GATE2_X := 2043.0
const CS_LANTERN := Vector2(1925.0, 7.0)
const CS_ALTAR_X := 2254.0           # the castle's seal, on the Dragon's Roost
## The Talwar puzzle: three gems free the sword from its stone in the throne room.
const CS_PEDESTAL := Vector2(2189.0, 0.0)
const CS_THRONE_X := 2186.0
const CS_ROOST_X := 2200.0
## Library riddle shelf: four glowing books on the north wall (colour, x). Press them in the order of the riddle.
const CS_BOOKS := [["red", 1886.0], ["gold", 1890.0], ["green", 1894.0], ["blue", 1898.0]]
const CS_BOOK_ORDER := ["green", "red", "blue", "gold"]     # jungle, ember caves, frozen pass, the seal
const CS_BOOK_N := 10.6
## The Bouncy Bedroom's grandfather clock: set it to the hour of the Tenth Seal.
const CS_CLOCK := Vector2(1999.0, 10.8)
const CS_CLOCK_HOUR := 10


func castle_zone(x: float) -> bool:
    return x >= CASTLE_START


func cs_room(x: float) -> Array:
    for r in CS_ROOMS:
        if x >= r[1] and x < r[2]: return r
    return CS_ROOMS[0] if x < CS_ROOMS[0][1] else CS_ROOMS[CS_ROOMS.size() - 1]


## The hidden stepping stones across the chasm (x, north).
func cs_stones() -> Array:
    return [Vector2(1933.5, 1.5), Vector2(1936.5, -1.0), Vector2(1939.5, 1.8), Vector2(1942.5, -0.5), Vector2(1945.5, 2.0), Vector2(1948.5, -1.2), Vector2(1951.5, 1.0), Vector2(1954.2, -0.3)]

# ------------------------------------------------------------------ chapter 4: the frozen pass
# Out of the Ember Caves onto snowy mountains. Three routes split after the first climb and meet again
# at the Shepherd's Hut; then the last climb to the Ice Giant. Beyond it, a pass leads down to the river valley.
const CHAPTER_ICE := "The Frozen Pass"
const SN_X0 := 1200.0
const SN_X1 := 1692.0
const SN_FORK := [1272.0, 1506.0]     # where the routes split and meet again
const SN_CAMP_X := 1214.0            # Frostgate Camp (checkpoint)
const SN_HUT_X := 1520.0             # Shepherd's Hut (checkpoint)
const SN_LAKE := [1345.0, 1445.0]    # the frozen lake on the middle route
const SN_ARENA_X := 1652.0
const SN_ALTAR_X := 1680.0
const SN_ROUTES := ["North ridge", "Frozen lake", "South gorge"]
const REMAINS_SN := [
    [1236.0, 1, 5.0, "Snow, after the heat of the caves. Three ways go east: the ridge, the lake and the gorge. All of them meet at the old hut."],
    [1320.0, 0, -4.0, "The ridge is quick but the wolves own it. They hunt in packs, even in the snow."],
    [1395.0, 1, 5.0, "The lake is frozen solid. The white bears fish here, and they do not like company."],
    [1400.0, 2, -4.0, "Bandits hide in the gorge. They took our coats. Their stash is by their fire."],
    [1585.0, 1, -6.0, "Above the hut lives a giant of ice with two heads. Once it sees you, it never stops following."],
]


func sn_split(x: float) -> float:
    return smoothstep(SN_FORK[0] - 2.0, SN_FORK[0] + 30.0, x) * (1.0 - smoothstep(SN_FORK[1] - 30.0, SN_FORK[1], x))


func sn_n(x: float, route := 1) -> float:
    var t := x - SN_X0
    var s := sn_split(x)
    var main := (6.0 * sin(t / 35.0)) * (1.0 - smoothstep(SN_ARENA_X - 40.0, SN_ARENA_X - 15.0, x))
    var off: float = [34.0, 0.0, -34.0][route] * s
    return main * (1.0 - s * 0.5) + off + 5.0 * sin(t / 23.0 + route * 2.0) * s


func sn_ph(x: float, route := 1) -> float:
    var s := sn_split(x)
    return 40.0 + (minf(x, SN_ARENA_X) - SN_X0) * 0.05 + [5.0, 0.0, -3.0][route] * s


func sn_point(x: float, route := 1, side := 0.0, lift := 0.0) -> Vector3:
    return pos(x, sn_n(x, route) + side, lift)


## Where the cave ends and the valley's ground begins. The whole Fire Guardian's hall, and the passage
## at its back, count as cave (the hall reaches x = 440 and its back wall a little further).
const VALLEY_START := 452.0


func snow_zone(x: float) -> bool:
    return x > SN_X0 - 40.0 and x < CASTLE_START


func valley_zone(x: float) -> bool:
    return x >= VALLEY_START and x < SN_X0 - 40.0


func sn_route_of(id: String) -> int:
    return {"n": 0, "m": 1, "s": 2}.get(id.substr(2, 1), 1)


func sn_flats() -> Array:
    return [[SN_CAMP_X, 0.0, 13.0], [SN_HUT_X, sn_n(SN_HUT_X), 14.0], [SN_ARENA_X, 0.0, 26.0], [SN_ALTAR_X + 6.0, 0.0, 9.0]]


func sn_height(x: float, n: float) -> float:
    var t := x - SN_X0
    var base := 40.0 + (minf(x, SN_ARENA_X) - SN_X0) * 0.05
    var peaks := (9.0 * sin(x * 0.045 + n * 0.03) + 6.0 * sin(x * 0.11 - n * 0.09) + 4.0 * sin(n * 0.17 + x * 0.02))
    var h := base + 24.0 + peaks + 14.0 * smoothstep(55.0, 95.0, absf(n))
    for r in 3:
        var rn := sn_n(x, r)
        var d := absf(n - rn)
        var floor_h := sn_ph(x, r) + 0.6 * sin(x * 0.3 + n * 0.2)
        h = lerpf(h, floor_h, 1.0 - smoothstep(4.5, 13.0 + 3.0 * (1.0 - sn_split(x)), d))
    for fl in sn_flats():
        var fd := Vector2(x - fl[0], n - fl[1]).length()
        h = lerpf(h, base, 1.0 - smoothstep(fl[2], fl[2] + 7.0, fd))
    h += smoothstep(SN_X0 + 7.0, SN_X0 - 6.0, x) * 30.0        # the cliff the cave comes out of
    h += smoothstep(SN_X1 - 2.0, SN_X1 + 12.0, x) * 26.0       # the peaks closing in at the far end
    return h


func sn_paint(x: float, n: float, h: float, slope: float) -> Color:
    var track := 0.0
    for r in 3:
        track = maxf(track, 1.0 - smoothstep(1.8, 3.2, absf(n - sn_n(x, r))))
    for fl in sn_flats():
        track = maxf(track, (1.0 - smoothstep(fl[2] - 3.0, fl[2], Vector2(x - fl[0], n - fl[1]).length())) * 0.7)
    var lake := 0.0
    if x > SN_LAKE[0] and x < SN_LAKE[1]:
        lake = (1.0 - smoothstep(9.0, 12.0, absf(n - sn_n(x, 1)))) * smoothstep(SN_LAKE[0], SN_LAKE[0] + 8.0, x) * (1.0 - smoothstep(SN_LAKE[1] - 8.0, SN_LAKE[1], x))
        track *= 1.0 - lake
    var rock := smoothstep(0.5, 0.85, slope)
    return Color(0.0, track, rock, lake)

# ------------------------------------------------------------------ chapter 4: the city of the seal-makers
# A long river valley east of the caves, leading to a walled Harappan city and its Great Bath.
const CHAPTER4 := "The City of the Seal-Makers"
const CLUE4 := "Go down the sealed steps where the city washed. Bricks set in bitumen keep the water true."
const OPTIONS4 := ["Granary", "Great Bath", "Citadel Mound"]
const ANSWER4 := 1
const C4_X0 := 470.0            # the cave comes out here...
const C4_X1 := 1090.0           # ...and the valley ends past the Great Bath (620 m)
const C4_CAMP_X := 486.0        # Sunrise Camp (checkpoint)
const C4_DACOIT_X := 579.0      # dacoit hideout
const C4_POTTER_X := 704.0      # Potter's Rest (checkpoint)
const C4_TOWN := [735.0, 880.0] # the ruined lower town
const C4_WALL_X := 900.0        # city wall and gateway
const C4_BATH_X := 1026.0       # the Great Bath
const C4_ALTAR_X := 1074.0
const REMAINS4 := [
    [512.0, 6.0, "Out of the caves at last. A river runs east. The old songs say the seal-makers lived beside it."],
    [600.0, -4.0, "Dacoits! They rob anyone who walks this road. Jackals follow them for the scraps."],
    [690.0, 5.0, "There is a potters' camp ahead. The kiln is still warm, as if they left yesterday."],
    [770.0, -3.4, "Look at these streets: straight as a rope, with covered drains of baked brick. Who built so well, so long ago?"],
    [840.0, 6.0, "The clay statues move. They guard the road to the city and they do not tire."],
    [885.0, -6.0, "The gate asks a question. The answer is where the city washed itself clean."],
]


func c4_n(x: float) -> float:
    var t := x - C4_X0
    return (16.0 * sin(t / 68.0) + 7.0 * sin(t / 29.0)) * (1.0 - smoothstep(850.0, 895.0, x))


func c4_ph(x: float) -> float:
    return 1.0 + (clampf(x, C4_X0, C4_WALL_X) - C4_X0) * 0.02


func c4_river_n(x: float) -> float:
    return c4_n(x) + 24.0 + 4.0 * sin(x / 37.0) + smoothstep(830.0, 895.0, x) * 16.0


func c4_point(x: float, side := 0.0, lift := 0.0) -> Vector3:
    var n := c4_n(x) + side
    if absf(x - C4_BATH_X) < 29.0 and absf(n) < 17.3:
        return Vector3(x, c4_ph(x) + lift, -n)       # standing on the Great Bath's deck
    return pos(x, n, lift)


## Inside the Ember Caves (as opposed to the island or the valley).
func cave_zone(x: float) -> bool:
    return x > CAVE_X0 - 20.0 and x < VALLEY_START


func in_valley(p: Vector3) -> bool:
    return valley_zone(p.x)


func c4_flats() -> Array:
    return [[C4_CAMP_X, c4_n(C4_CAMP_X), 13.0], [C4_DACOIT_X, c4_n(C4_DACOIT_X) - 12.0, 10.0], [C4_POTTER_X, c4_n(C4_POTTER_X) - 9.0, 12.0],
            [C4_WALL_X - 8.0, 0.0, 14.0], [C4_ALTAR_X, 0.0, 10.0]]


func c4_height(x: float, n: float) -> float:
    var pn := c4_n(x); var d := n - pn; var ph := c4_ph(x)
    var bump := (1.3 * sin(x * 0.071 + n * 0.05) + 0.9 * sin(x * 0.13 - n * 0.11)) * smoothstep(5.0, 11.0, absf(d))
    var rn := c4_river_n(x)
    var south := smoothstep(13.0, 44.0, -d) * (16.0 + 6.0 * sin(x * 0.031))
    var north := smoothstep(rn - pn + 9.0, rn - pn + 30.0, d) * (18.0 + 5.0 * sin(x * 0.027 + 1.0))
    var h := ph + bump * 0.6 + south + north
    if x > C4_TOWN[0] - 20.0 and x < C4_TOWN[1] + 10.0:      # the lower town stands on level ground
        var town := smoothstep(C4_TOWN[0] - 20.0, C4_TOWN[0] - 6.0, x) * (1.0 - smoothstep(C4_TOWN[1] - 4.0, C4_TOWN[1] + 10.0, x))
        h = lerpf(h, ph, town * (1.0 - smoothstep(36.0, 46.0, absf(d))))
    h = lerpf(h, ph - 2.6, 1.0 - smoothstep(5.0, 8.5, absf(n - rn)))     # the river
    h = lerpf(h, ph, 1.0 - smoothstep(3.0, 7.0, absf(d)))               # the road
    for fl in c4_flats():
        var fd := Vector2(x - fl[0], n - fl[1]).length()
        h = lerpf(h, c4_ph(fl[0]), 1.0 - smoothstep(fl[2], fl[2] + 6.0, fd))
    if x > 880.0:     # the city: level ground inside the walls
        h = lerpf(h, ph, (1.0 - smoothstep(30.0, 40.0, absf(n))) * smoothstep(880.0, 892.0, x))
    # under the Great Bath the ground drops away; the bath's own floor covers it
    var bx := maxf(0.0, absf(x - C4_BATH_X) - 28.0); var bn := maxf(0.0, absf(n) - 16.6)
    h = lerpf(h, ph - 7.0, 1.0 - smoothstep(0.0, 0.8, Vector2(bx, bn).length()))
    h += smoothstep(C4_X0 + 6.0, C4_X0 - 6.0, x) * 22.0      # the cliff the cave comes out of
    h += smoothstep(C4_X1 - 4.0, C4_X1 + 12.0, x) * 18.0     # hills closing the valley in the east
    return h


## Water level in the Great Bath's tank, and where the River Guardian stands (in the tank or on the deck).
func c4_pool_y() -> float:
    return c4_ph(C4_BATH_X) - 2.6


func c4_boss_y(x: float, n: float) -> float:
    if absf(x - C4_BATH_X) < 13.0 and absf(n) < 6.0: return c4_pool_y() - 0.6
    return c4_ph(x)


func c4_paint(x: float, n: float, h: float, slope: float) -> Color:
    var d := absf(n - c4_n(x))
    var road := 1.0 - smoothstep(2.2, 3.8, d)
    if x > 885.0: road = maxf(road, 1.0 - smoothstep(26.0, 30.0, absf(n)))     # paved city
    for fl in c4_flats():
        road = maxf(road, (1.0 - smoothstep(fl[2] - 2.0, fl[2] + 1.0, Vector2(x - fl[0], n - fl[1]).length())) * 0.85)
    var sand := clampf(0.55 + 0.25 * sin(x * 0.05 + n * 0.08), 0.0, 1.0) * (1.0 - road)
    var rock := clampf(smoothstep(0.45, 0.85, slope) + smoothstep(c4_ph(x) + 9.0, c4_ph(x) + 16.0, h), 0.0, 1.0)
    var wet := 1.0 - smoothstep(6.0, 9.0, absf(n - c4_river_n(x)))
    return Color(sand * (1.0 - rock), road * (1.0 - rock), rock, wet * 0.6)
const STEPWELL_SIZE := 26.0                       # longest side in metres
const STEPWELL_HALF := Vector2(12.18, 13.0)       # half footprint (x, n) at that size
const STEPWELL_RIM := 1.2                         # ground level around the stepwell
## All stepwells: [x, north, size in metres, name]. The first is the big one near camp.
const STEPWELLS := [
    [48.0, 14.0, 26.0, "Toorji ka Jhalra"],
    [-56.0, 44.0, 18.0, "Panna Meena ka Kund"],
    [37.0, 98.0, 18.0, "Rani ki Vav"],
    [-46.0, 172.0, 20.0, "Chand Baori"],
]
var _well_rim := {}


func well_half(i: int) -> Vector2:
    return STEPWELL_HALF * (STEPWELLS[i][2] / STEPWELL_SIZE)


## Ground level around a stepwell (its rim). The big one sits on its plaza; the others on the land around them.
func well_rim(i: int) -> float:
    if i == 0: return STEPWELL_RIM
    if not _well_rim.has(i):
        _well_rim[i] = _pre_height(STEPWELLS[i][0], STEPWELLS[i][1])
    return _well_rim[i]


## Is a spot on or right next to any stepwell?
func near_well(x: float, n: float, margin: float) -> bool:
    for i in STEPWELLS.size():
        var hf := well_half(i)
        if absf(x - STEPWELLS[i][0]) < hf.x + margin and absf(n - STEPWELLS[i][1]) < hf.y + margin:
            return true
    return false
const SHRINE_N := 41.0

var _shrine_h := []
var _path_h := {}
var _pool_h := []
const POOL_N := [11.0, 24.5]       # the two tidal pools on the Mangrove trail


func pos(x: float, n: float, lift := 0.0) -> Vector3:
    return Vector3(x, height(x, n) + lift, -n)


func north_of(p: Vector3) -> float:
    return -p.z


func trail_center(i: int, n: float) -> float:
    return TRAIL_X[i] * clampf(n / TRAIL_LEN, 0.0, 1.0)


## Distance from (x, n) to the nearest trail centre line, and which trail.
func nearest_trail(x: float, n: float) -> Vector2:
    var best := 1e9
    var idx := 0
    for i in 3:
        var d := absf(x - trail_center(i, n))
        if d < best:
            best = d
            idx = i
    return Vector2(best, idx)


func _crest(x: float, n: float, cx: float, cn: float, wx: float, wn: float) -> float:
    return exp(-(pow((x - cx) / wx, 2) + pow((n - cn) / wn, 2)))


## Rolling hills, distant peaks and ridges between the three trails.
func raw_height(x: float, n: float) -> float:
    var rise := clampf((n - 3.0) / 22.0, 0.0, 1.0)
    var flank := 12.0 * _crest(x, n, -35, 29, 13, 17) + 16.0 * _crest(x, n, 42, 38, 14, 18)
    var peaks := 21.0 * _crest(x, n, -27, 71, 19, 16) + 25.0 * _crest(x, n, 23, 77, 17, 18)
    var h := flank + peaks + rise * (2.3 + 2.1 * sin(n * 0.14) + 1.55 * sin(x * 0.12) + 0.065 * n)
    if n > 8.0:
        var d := nearest_trail(x, n).x
        var k := clampf((d - 4.5) / 5.0, 0.0, 1.0)
        var s := k * k * (3.0 - 2.0 * k)
        h += 2.6 * s * clampf((n - 8.0) / 8.0, 0.0, 1.0) * clampf((50.0 - n) / 6.0, 0.0, 1.0) * (0.75 + 0.25 * sin(n * 0.31 + x * 0.17))
    return h


## Final ground height, including the flat shrine pads and the stepwell pits.
func height(x: float, n: float) -> float:
    if x >= CASTLE_START:
        return CS_Y
    if x > SN_X0 - 40.0:
        return sn_height(x, n)
    if x >= VALLEY_START:
        return c4_height(x, n)
    var h := _pre_height(x, n)
    for i in STEPWELLS.size():
        var w: Array = STEPWELLS[i]
        var hf := well_half(i)
        var rim := well_rim(i)
        # A flat stone apron all round each stepwell, so its rim never stands above the ground
        # and nobody gets trapped against its walls.
        var dx := maxf(0.0, absf(x - w[0]) - hf.x)
        var dn := maxf(0.0, absf(n - w[1]) - hf.y)
        var reach: float = 10.0 * w[2] / STEPWELL_SIZE
        h = lerpf(h, rim, 1.0 - smoothstep(reach * 0.4, reach, Vector2(dx, dn).length()))
        # The stepwell is sunk into the ground; the ground inside its walls drops away beneath it.
        if absf(x - w[0]) < hf.x - 1.5 and absf(n - w[1]) < hf.y - 1.5:
            h = rim - 10.5 * w[2] / STEPWELL_SIZE
    return h


func _pre_height(x: float, n: float) -> float:
    if _shrine_h.is_empty():
        for i in 3:
            _shrine_h.append(_base_height(TRAIL_X[i], SHRINE_N))
    var h := _base_height(x, n)
    # Tidal pools on the Mangrove trail sit in a small flat hollow, never hanging off a slope
    if _pool_h.is_empty():
        for pn in POOL_N:
            _pool_h.append(_base_height(pool_center(POOL_N.find(pn)).x, pn))
    for k in 2:
        var pc := pool_center(k)
        var pd := Vector2((x - pc.x) / 1.4, n - pc.y).length()
        h = lerpf(h, _pool_h[k] - 0.3 * (1.0 - smoothstep(0.0, 1.8, pd)), 1.0 - smoothstep(2.0, 4.2, pd))
    for i in 3:
        var d := Vector2((x - TRAIL_X[i]) * 0.8, n - SHRINE_N).length()
        h = lerpf(h, _shrine_h[i], 1.0 - smoothstep(5.5, 9.0, d))
    h = _chapter2_height(x, n, h)
    return h


# ------------------------------------------------------------------ chapter 2 path and mountain
## Centre of the winding jungle path at a given distance north.
func path_x(n: float) -> float:
    var wind := 18.0 * sin((n - 54.0) / 24.0) + 7.0 * sin((n - 54.0) / 11.0)
    return wind * smoothstep(54.0, 66.0, n) * (1.0 - smoothstep(168.0, 186.0, n))


## Smoothed ground height along the path (an average of the hills around it), cached per metre.
func path_height(n: float) -> float:
    var k := int(round(clampf(n, 50.0, 205.0)))
    if not _path_h.has(k):
        var total := 0.0
        for o in range(-10, 11, 2):
            var nn := clampf(float(k + o), 50.0, 205.0)
            total += raw_height(path_x(nn), nn)
        _path_h[k] = total / 11.0
    return _path_h[k]


func plaza_height() -> float:
    return path_height(PLAZA_N) + RIDGE_H


## The Broken Ridge: everything north of it sits a cliff's height higher.
func ridge(n: float) -> float:
    return RIDGE_H * smoothstep(RIDGE_N - 0.9, RIDGE_N + 0.9, n)


func ladder_point() -> Vector2:
    return Vector2(path_x(RIDGE_N), RIDGE_N)


func c2_shrine_height(_i: int) -> float:
    return plaza_height() + C2_LEDGE


func rest_point() -> Vector2:
    return Vector2(path_x(REST) + 7.0, REST)


# ------------------------------------------------------------------ the mountain river that feeds the waterfall
const FALL_N := 242.0           # the waterfall sheet (behind the east shrine)
const FALL_DROP := 18.0         # how far the water falls
const LAKE_N := 274.0           # a mountain lake higher up, where the river starts
const LAKE_R := 6.5


func river_x(n: float) -> float:
    return C2_SHRINE_X[2] + 3.2 * sin((n - 244.0) / 8.0) * smoothstep(244.0, 252.0, n)


## Height of the river's water (absolute), from the lip of the falls up to the lake.
func river_surface(n: float) -> float:
    return plaza_height() + C2_LEDGE + FALL_DROP - 0.1 + maxf(0.0, minf(n, LAKE_N) - 243.6) * 0.35


func lake_center() -> Vector2:
    return Vector2(river_x(LAKE_N), LAKE_N)


func near_river(x: float, n: float, margin: float) -> bool:
    if n < FALL_N - 1.0 or n > LAKE_N + LAKE_R + margin: return false
    if Vector2(x, n).distance_to(lake_center()) < LAKE_R + margin: return true
    return absf(x - river_x(n)) < 2.5 + margin


func _river_mountain(x: float, n: float, h: float, base: float) -> float:
    var ledge := base + C2_LEDGE
    var dx := absf(x - C2_SHRINE_X[2])
    if n > FALL_N - 1.0 and dx < 18.0:
        # a cliff right behind the falling water, and a raised shelf the river runs along
        var rim := ledge + FALL_DROP + 0.9 + maxf(0.0, n - 243.6) * 0.35
        var side := 1.0 - smoothstep(9.0, 16.0, dx)
        if n < 244.0:
            var face := smoothstep(242.6, 244.0, n)
            h = lerpf(h, lerpf(ledge, rim, face), side)
        else:
            h = lerpf(h, maxf(h, rim), side)
    if n > 242.8 and n < LAKE_N + 2.0:
        # the river bed, winding up the mountain
        var bed := river_surface(n) - RIDGE_H - 0.6 - plaza_height() + base + RIDGE_H
        var carve := (1.0 - smoothstep(2.0, 3.8, absf(x - river_x(n)))) * smoothstep(242.8, 243.6, n)
        h = lerpf(h, minf(h, bed), carve)
    var ld := Vector2(x, n).distance_to(lake_center())
    if ld < LAKE_R + 5.0:
        var lake_bed := river_surface(LAKE_N) - plaza_height() + base - 1.1
        h = lerpf(h, minf(h, lake_bed), 1.0 - smoothstep(LAKE_R - 1.0, LAKE_R + 2.5, ld))
    return h


func _chapter2_height(x: float, n: float, h: float) -> float:
    if n < 50.0:
        return h
    var base := plaza_height() - RIDGE_H
    # the mountain rises behind the gate wall: a steep face, then a long climb to the summit
    if n > 203.0:
        var m := smoothstep(205.0, 214.0, n) * 10.0 + smoothstep(214.0, 288.0, n) * 42.0
        m += (2.5 * sin(x * 0.17 + n * 0.09) + 1.5 * sin(x * 0.41)) * smoothstep(206.0, 222.0, n)
        m += 8.0 * smoothstep(55.0, 78.0, absf(x))     # walls of the valley
        h = lerpf(h, base + m, smoothstep(197.0, 205.0, n))
        # three canyons climb from the gates to the shrine ledges
        for i in 3:
            var t := clampf((n - 205.0) / (C2_SHRINE_N - 2.0 - 205.0), 0.0, 1.0)
            var lx: float = lerpf(C2_GATE_X[i], C2_SHRINE_X[i], t)
            var d := absf(x - lx)
            var ramp := base + C2_LEDGE * smoothstep(0.0, 1.0, t)
            if n < C2_SHRINE_N + 2.0:
                h = lerpf(h, ramp, 1.0 - smoothstep(2.8, 5.5, d))
            var ld := Vector2((x - C2_SHRINE_X[i]) * 0.9, n - C2_SHRINE_N).length()
            h = lerpf(h, base + C2_LEDGE, 1.0 - smoothstep(6.0, 9.0, ld))
        h = _river_mountain(x, n, h, base)
    # short paths from each of the first shrines to the Jungle Gate
    if n > 44.0 and n < 58.0 and not _shrine_h.is_empty():
        for i in 3:
            var a := Vector2(TRAIL_X[i], 45.5)
            var b := Vector2(0.0, JUNGLE_GATE_N + 2.0)
            var ab := b - a
            var t := clampf((Vector2(x, n) - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
            var d := (Vector2(x, n) - (a + ab * t)).length()
            var target := lerpf(_shrine_h[i], path_height(JUNGLE_GATE_N + 2.0), smoothstep(0.0, 1.0, t))
            h = lerpf(h, target, 1.0 - smoothstep(2.8, 6.0, d))
    # the path itself, gently smoothed
    if n < 206.0:
        var d := absf(x - path_x(n))
        var w := (1.0 - smoothstep(2.6, 6.5, d)) * smoothstep(50.0, 56.0, n)
        h = lerpf(h, path_height(n), w * 0.9)
    # flat clearings: jungle gate, Traveller's Rest, bandit ambush, mountain foot
    var spots := [[Vector2(0, JUNGLE_GATE_N), 6.0, path_height(JUNGLE_GATE_N)], [rest_point(), 11.0, path_height(REST)],
                  [Vector2(path_x(AMBUSH_N) + 13.0, AMBUSH_N), 9.0, path_height(AMBUSH_N)], [Vector2(0, PLAZA_N + 2.0), 15.0, base]]
    for sp in spots:
        var sd: float = (Vector2(x, n) - (sp[0] as Vector2)).length()
        h = lerpf(h, sp[2], 1.0 - smoothstep(sp[1], sp[1] + 6.0, sd))
    # flatten a strip either side of the ridge so the cliff is a clean wall, then raise the north side
    var near := 1.0 - smoothstep(2.0, 5.0, absf(n - RIDGE_N))
    h = lerpf(h, path_height(RIDGE_N), near)
    return h + ridge(n)


# ------------------------------------------------------------------ chapter 3: the cave
## The cave winds east. For a point x along it: centre line z, floor height, half width and ceiling height.
func cave_z(x: float) -> float:
    return 14.0 * sin((x - CAVE_X0) / 23.0) + 6.0 * sin((x - CAVE_X0) / 9.0)


func cave_half(x: float) -> float:
    var w := 4.0 + 1.0 * sin(x * 0.11)
    for c in [[CAVE_X0 + 6.0, 6.0, 7.0], [RAIDER_X, 9.0, 11.0], [EMBER_X, 8.0, 9.0], [(LAVA_X[0] + LAVA_X[1]) * 0.5, 7.0, 24.0], [BOSS_X, 15.0, 15.0]]:
        w = maxf(w, c[1] * (1.0 - smoothstep(c[2] * 0.6, c[2], absf(x - c[0]))) + 4.0)
    return minf(w, 17.0)


func cave_floor(x: float) -> float:
    var y := CAVE_Y - 7.0 * sin(clampf((x - CAVE_X0) / (CAVE_X1 - CAVE_X0), 0.0, 1.0) * PI) + 0.8 * sin(x * 0.21)
    if x > LEDGE_X: y += LEDGE_H * smoothstep(LEDGE_X - 0.4, LEDGE_X + 0.4, x)    # the high ledge
    # flatten the camps, the lava hall and the boss hall
    for c in [RAIDER_X, EMBER_X, BOSS_X]:
        y = lerpf(y, _cave_flat(c), 1.0 - smoothstep(7.0, 11.0, absf(x - c)))
    var mid := (LAVA_X[0] + LAVA_X[1]) * 0.5
    y = lerpf(y, _cave_flat(mid), 1.0 - smoothstep(24.0, 30.0, absf(x - mid)))
    return y


func _cave_flat(x: float) -> float:
    var y := CAVE_Y - 7.0 * sin(clampf((x - CAVE_X0) / (CAVE_X1 - CAVE_X0), 0.0, 1.0) * PI) + 0.8 * sin(x * 0.21)
    if x > LEDGE_X: y += LEDGE_H
    return y


func cave_ceiling(x: float) -> float:
    var h := 6.0 + 1.5 * sin(x * 0.07)
    if absf(x - BOSS_X) < 18.0: h = 13.0
    elif absf(x - (LAVA_X[0] + LAVA_X[1]) * 0.5) < 26.0: h = 10.0
    return h


## Is a world point inside the cave's walkable area?
func in_cave(p: Vector3, margin := 0.8) -> bool:
    return p.x > CAVE_X0 - 2.0 and p.x < CAVE_X1 + 15.0 and absf(p.z - cave_z(p.x)) < cave_half(p.x) - margin


func cave_point(x: float, side := 0.0, lift := 0.0) -> Vector3:
    return Vector3(x, cave_floor(x) + lift, cave_z(x) + side)


func cave_entrance() -> Vector2:
    return Vector2(C2_SHRINE_X[2], C2_SHRINE_N + 6.0)


## The lava hall floor is molten except for a winding line of stepping stones.
func in_lava(p: Vector3) -> bool:
    return p.x > LAVA_X[0] and p.x < LAVA_X[1] and in_cave(p, 0.0) and p.y < cave_floor(p.x) + 0.22


## Stepping stones across the lava: [x, z offset].
func lava_stones() -> Array:
    var out := []
    var x := LAVA_X[0] - 1.0
    while x < LAVA_X[1] + 1.0:
        out.append([x, 3.2 * sin((x - LAVA_X[0]) * 0.16)])
        x += 1.95
    return out


func on_path(x: float, n: float, margin := 4.5) -> bool:
    return n > 52.0 and n < 206.0 and absf(x - path_x(n)) < margin


func pool_center(k: int) -> Vector2:
    return Vector2(trail_center(0, POOL_N[k]) - 4.2, POOL_N[k])


func pool_height(k: int) -> float:
    height(0, 0)
    return _pool_h[k]


func shrine_height(i: int) -> float:
    height(0, 0)
    return _shrine_h[i]


## Ground height before shrine pads and the stepwell pit: trails and camp are smoothed so walking feels right; south of camp is beach and sea.
func _base_height(x: float, n: float) -> float:
    var h := raw_height(x, n)
    if n > 4.0 and n < 46.0:
        var d := nearest_trail(x, n).x
        var w := 1.0 - smoothstep(2.6, 5.5, d)
        var smooth := clampf((n - 3.0) / 22.0, 0.0, 1.0) * (2.3 + 0.065 * n) + 0.6 * sin(n * 0.14)
        h = lerpf(h, smooth, w * 0.85)
    var camp := 1.0 - smoothstep(9.0, 14.0, Vector2(x, n).length())
    h = lerpf(h, 0.15, camp)
    if n < -2.0:
        h = -minf(3.2, (-2.0 - n) * 0.12) + 0.04 * sin(x * 0.4)
    elif n < 1.5:
        h = lerpf(h, 0.0, smoothstep(1.5, -2.0, n))
    # Flat plaza for the stepwell
    var sw := Vector2(x - STEPWELL.x, n - STEPWELL.y).length()
    h = lerpf(h, STEPWELL_RIM, 1.0 - smoothstep(19.0, 24.0, sw))
    return h


## Terrain paint weights: x = sand, y = forest floor (trails), z = rock, w = wet.
func paint(x: float, n: float, h: float, slope: float) -> Color:
    var sand := smoothstep(1.2, -1.5, n)
    var wet := smoothstep(-0.25, -0.6, h)
    var trail := 0.0
    if n > 3.0 and n < 46.0:
        trail = 1.0 - smoothstep(2.0, 3.6, nearest_trail(x, n).x)
    var camp := 1.0 - smoothstep(6.5, 9.0, Vector2(x, n).length())
    var sw := 0.0
    for w in STEPWELLS:
        sw = maxf(sw, 1.0 - smoothstep(w[2] * 0.7, w[2] * 0.81, Vector2(x - w[0], n - w[1]).length()))
    if n > 52.0 and n < 206.0:
        trail = maxf(trail, 1.0 - smoothstep(1.8, 3.4, absf(x - path_x(n))))
    if n > 44.0 and n < 57.0:
        for i in 3:
            var a := Vector2(TRAIL_X[i], 45.5)
            var ab := Vector2(0.0, JUNGLE_GATE_N + 2.0) - a
            var t := clampf((Vector2(x, n) - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
            trail = maxf(trail, 1.0 - smoothstep(1.6, 3.0, (Vector2(x, n) - (a + ab * t)).length()))
    if n > 186.0 and n < 205.0:
        trail = maxf(trail, (1.0 - smoothstep(10.0, 14.0, Vector2(x, n - PLAZA_N - 2.0).length())) * 0.8)
    var rp := rest_point()
    camp = maxf(camp, 1.0 - smoothstep(6.5, 9.0, Vector2(x - rp.x, n - rp.y).length()))
    if n > 205.0:
        for i in 3:
            var t := clampf((n - 205.0) / (C2_SHRINE_N - 2.0 - 205.0), 0.0, 1.0)
            trail = maxf(trail, (1.0 - smoothstep(1.8, 3.2, absf(x - lerpf(C2_GATE_X[i], C2_SHRINE_X[i], t)))) * float(n < C2_SHRINE_N))
    var ground := clampf(maxf(trail, maxf(camp * 0.85, sw * 0.7)), 0.0, 1.0)
    # bare rock on steep slopes and high ground; "high" is measured from the land around it,
    # so the jungle path and the mountain foot stay green while cliffs and the summit turn to stone
    var ground_level := 0.0 if n < 60.0 else lerpf(0.0, plaza_height(), smoothstep(60.0, 190.0, n))
    var rock := clampf(smoothstep(0.5, 0.9, slope) + smoothstep(ground_level + 14.0, ground_level + 24.0, h), 0.0, 1.0)
    rock = maxf(rock, 1.0 - smoothstep(0.6, 1.4, absf(n - RIDGE_N)))   # the Broken Ridge is bare rock
    if absf(n - RIDGE_N) < 1.4: trail = 0.0
    if near_river(x, n, 1.6): rock = maxf(rock, 0.85)      # stony river bed and banks
    return Color(sand, ground * (1.0 - sand), rock * (1.0 - sand), wet)
