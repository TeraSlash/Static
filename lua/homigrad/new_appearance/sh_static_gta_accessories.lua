-- GTA Online accessories (addons "[GTA ONLINE] Accessories Pack" and "[GTA ONLINE] Duffle bags").
-- Needs both addons on the server and on the clients. The offsets below were worked out from the model bounds,
-- not tested in game - tweak malepos / fempos (Vector offset, Angle, scale) if something sits off.
hg = hg or {}

local function Register()
hg.Accessories = hg.Accessories or {}
local missing = 0
-- only registered when the addon is actually mounted, so nobody gets error-model entries in the menu
local function add(key, data)
    if not file.Exists(data.model, "GAME") then missing = missing + 1 return end
    hg.Accessories[key] = data
end

add("gta airglasses", {
    model = "models/airglasses/airglasses.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Air Glasses"
})

add("gta aviators", {
    model = "models/aviators/aviators.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Aviators"
})

add("gta biggiglasses", {
    model = "models/biggiglasses/biggiglasses.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Big Glasses"
})

add("gta eyeglasses_03", {
    model = "models/eyeglasses_03/eyeglasses_03.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Eyeglasses 03"
})

add("gta eyeglasses_05", {
    model = "models/eyeglasses_05/eyeglasses_05.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Eyeglasses 05"
})

add("gta quadglasses", {
    model = "models/quadglasses/quadglasses.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Quad Glasses"
})

add("gta shotgalsses", {
    model = "models/shotgalsses/shotgalsses.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Shot Glasses"
})

add("gta biker_glasses", {
    model = "models/biker_glasses/biker_glasses.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,-1.7,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,-1.61,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Biker Glasses"
})

add("gta business_nerd_glasses_01", {
    model = "models/business_nerd_glasses_01/business_nerd_glasses_01.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(5.35,-4.3,0), Angle(0,-80,-90), 1},
    fempos = {Vector(4.67,-4.08,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Business Nerd Glasses"
})

add("gta exclusive_glasses", {
    model = "models/exclusive_glasses/exclusive_glasses.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(5.35,-4.3,0), Angle(0,-80,-90), 1},
    fempos = {Vector(4.67,-4.08,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Exclusive Glasses"
})

add("gta hat01", {
    model = "models/hat01/hat01.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "head",
    name = "GTA Hat 01"
})

add("gta hat02", {
    model = "models/hat02/hat02.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "head",
    name = "GTA Hat 02"
})

add("gta panama.001", {
    model = "models/panama.001/panama.001.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "head",
    name = "GTA Panama Hat"
})

add("gta snowbeanie", {
    model = "models/snowbeanie/snowbeanie.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "head",
    name = "GTA Snow Beanie"
})

add("gta vietnam_helmet", {
    model = "models/vietnam_helmet/vietnam_helmet.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "head",
    name = "GTA Vietnam Helmet"
})

add("gta bicycle_armor", {
    model = "models/bicycle_armor/bicycle_armor.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "head",
    name = "GTA Bicycle Helmet"
})

add("gta bikergtaband", {
    model = "models/bikergtaband/bikergtaband.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "head",
    name = "GTA Biker Headband"
})

add("gta bucket", {
    model = "models/bucket/bucket.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "head",
    name = "GTA Bucket Hat"
})

add("gta focusshat", {
    model = "models/focusshat/focusshat.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "head",
    name = "GTA Focus Hat"
})

add("gta depoliceman", {
    model = "models/depoliceman/depoliceman.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "head",
    name = "GTA Police Hat"
})

add("gta arab", {
    model = "models/arab/arab.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "head",
    name = "GTA Arab Scarf"
})

add("gta gingerbrad", {
    model = "models/gingerbrad/gingerbrad.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "head",
    name = "GTA Gingerbread Head"
})

add("gta cluckinballs", {
    model = "models/cluckinballs/cluckinballs.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(0.7,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(0.25,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "head",
    name = "GTA Cluckin Bell Head"
})

add("gta anima", {
    model = "models/anima/anima.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-26.9,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(-25.97,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Anima Mask"
})

add("gta animm", {
    model = "models/animm/animm.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-26.9,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(-25.97,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Animm Mask"
})

add("gta balaclava", {
    model = "models/balaclava/balaclava.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-26.9,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(-25.97,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Balaclava"
})

add("gta balaclava_hood", {
    model = "models/balaclava_hood/balaclava_hood.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-26.9,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(-25.97,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Balaclava Hood"
})

add("gta bandana01", {
    model = "models/bandana01/bandana01.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-26.9,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(-25.97,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Bandana"
})

add("gta bignessmask", {
    model = "models/bignessmask/bignessmask.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-26.9,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(-25.97,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Bigness Mask"
})

add("gta gaiter", {
    model = "models/gaiter/gaiter.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-26.9,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(-25.97,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Gaiter"
})

add("gta gasmask", {
    model = "models/gasmask/gasmask.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-26.9,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(-25.97,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Gas Mask"
})

add("gta hallowen", {
    model = "models/hallowen/hallowen.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-26.9,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(-25.97,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Halloween Mask"
})

add("gta killer228", {
    model = "models/killer228/killer228.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-26.9,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(-25.97,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Killer Mask"
})

add("gta killer228debil", {
    model = "models/killer228debil/killer228debil.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-26.9,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(-25.97,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Killer Mask Debil"
})

add("gta lucha", {
    model = "models/lucha/lucha.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-26.9,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(-25.97,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Lucha Mask"
})

add("gta smailface", {
    model = "models/smailface/smailface.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-26.9,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(-25.97,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Smiley Face Mask"
})

add("gta ls", {
    model = "models/ls/ls.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-14.8,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(-14.47,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA LS Mask"
})

add("gta teef", {
    model = "models/teef/teef.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-14.8,0,0), Angle(0,-80,-90), 1},
    fempos = {Vector(-14.47,0,0), Angle(0,-85,-90), 0.95},
    skin = 0,
    norender = true,
    placement = "face",
    name = "GTA Teeth Mask"
})

add("gta beanie", {
    model = "models/beanie/beanie.mdl",
    bone = "ValveBiped.Bip01_Head1",
    malepos = {Vector(-3.2,0,0), Angle(0,-80,0), 1.05},
    fempos = {Vector(-3.46,0,0), Angle(0,-85,0), 1},
    skin = 0,
    norender = true,
    placement = "head",
    name = "GTA Beanie"
})

add("gta lightvest", {
    model = "models/lightvest/lightvest.mdl",
    bone = "ValveBiped.Bip01_Spine2",
    malepos = {Vector(-13.3,0,0), Angle(0,90,90), 0.85},
    fempos = {Vector(-12.3,0,0), Angle(0,90,90), 0.75},
    skin = 0,
    norender = false,
    placement = "torso",
    name = "GTA Light Vest"
})

add("gta wristwatches01", {
    model = "models/wristwatches01/wristwatches01.mdl",
    bone = "ValveBiped.Bip01_L_Hand",
    malepos = {Vector(0,0,0), Angle(0,0,0), 1},
    fempos = {Vector(0,0,0), Angle(0,0,0), 0.9},
    skin = 0,
    norender = false,
    placement = "spine",
    name = "GTA Wrist Watch"
})

add("gta biker_accs", {
    model = "models/biker_accs/biker_accs.mdl",
    bone = "ValveBiped.Bip01_L_Hand",
    malepos = {Vector(0,0,0), Angle(0,0,0), 1},
    fempos = {Vector(0,0,0), Angle(0,0,0), 0.9},
    skin = 0,
    norender = false,
    placement = "spine",
    name = "GTA Biker Wristband"
})

-- duffle bags: they carry the player skeleton, so they are bonemerged (no offsets needed)
add("gta robberybag", {
    model = "models/robberybag/robberybag.mdl",
    bone = "ValveBiped.Bip01_Spine2",
    malepos = {Vector(0, 0, 0), Angle(0, 0, 0), 1},
    fempos = {Vector(0, 0, 0), Angle(0, 0, 0), 1},
    skin = 0,
    norender = false,
    bonemerge = true,
    placement = "spine",
    name = "GTA Robbery Bag"
})

add("gta robberybag empty", {
    model = "models/robberybag/robberybag_empty.mdl",
    bone = "ValveBiped.Bip01_Spine2",
    malepos = {Vector(0, 0, 0), Angle(0, 0, 0), 1},
    fempos = {Vector(0, 0, 0), Angle(0, 0, 0), 1},
    skin = 0,
    norender = false,
    bonemerge = true,
    placement = "spine",
    name = "GTA Robbery Bag (Empty)"
})

add("gta sportbag3", {
    model = "models/sportbag3/sportbag3.mdl",
    bone = "ValveBiped.Bip01_Spine2",
    malepos = {Vector(0, 0, 0), Angle(0, 0, 0), 1},
    fempos = {Vector(0, 0, 0), Angle(0, 0, 0), 1},
    skin = 0,
    norender = false,
    bonemerge = true,
    placement = "spine",
    name = "GTA Sport Bag 3"
})

add("gta sportbag3 empty", {
    model = "models/sportbag3/sportbag3_empty.mdl",
    bone = "ValveBiped.Bip01_Spine2",
    malepos = {Vector(0, 0, 0), Angle(0, 0, 0), 1},
    fempos = {Vector(0, 0, 0), Angle(0, 0, 0), 1},
    skin = 0,
    norender = false,
    bonemerge = true,
    placement = "spine",
    name = "GTA Sport Bag 3 (Empty)"
})

add("gta sportbag4", {
    model = "models/sportbag4/sportbag4.mdl",
    bone = "ValveBiped.Bip01_Spine2",
    malepos = {Vector(0, 0, 0), Angle(0, 0, 0), 1},
    fempos = {Vector(0, 0, 0), Angle(0, 0, 0), 1},
    skin = 0,
    norender = false,
    bonemerge = true,
    placement = "spine",
    name = "GTA Sport Bag 4"
})

add("gta sportbag4 empty", {
    model = "models/sportbag4/sportbag4_empty.mdl",
    bone = "ValveBiped.Bip01_Spine2",
    malepos = {Vector(0, 0, 0), Angle(0, 0, 0), 1},
    fempos = {Vector(0, 0, 0), Angle(0, 0, 0), 1},
    skin = 0,
    norender = false,
    bonemerge = true,
    placement = "spine",
    name = "GTA Sport Bag 4 (Empty)"
})

if missing > 0 then print("[Static] GTA accessories: " .. missing .. " model(s) not found (are the GTA Online addons installed?), skipped") end

end

Register()
-- again once everything has loaded, in case another file replaced hg.Accessories after this one
hook.Add("InitPostEntity", "Static_GTAAccessories", Register)
