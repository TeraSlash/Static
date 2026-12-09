local function check(self, ent, ply)
    if not ply:ZCTools_GetAccess() then return false end 
	if ( !IsValid( ent ) ) then return false end
	if ( ent:IsPlayer() ) then return true end
    local pEnt = hg.RagdollOwner( ent )
    if ( ent:IsRagdoll() ) and pEnt and pEnt:IsPlayer() and pEnt:Alive() then return true end
end
properties.Add( "notify", {
	MenuLabel = "Notify", -- Name to display on the context menu
	Order = 1, -- The order to display this property relative to other properties
	MenuIcon = "icon16/note_add.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
        Derma_StringRequest(
            "Notify ".. ent:GetPlayerName(), 
            "Write a message",
            "",
            function(text) 
                self:MsgStart()
                    net.WriteEntity( ent )
                    net.WriteString( text )
                self:MsgEnd()
            end
        )

	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        local text = net.ReadString()

		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent

		ent:Notify( text, 0 )
		print(tostring(ply:Nick() or ply) .." has notfied ".. tostring(ent:Nick() or ent) .." with the following message; "..text)
	end 
} )

properties.Add( "givegun", {
	MenuLabel = "Give", -- Name to display on the context menu
	Order = 2, -- The order to display this property relative to other properties
	MenuIcon = "icon16/gun.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
        Derma_StringRequest(
            "Give ".. ent:GetPlayerName(), 
            "Write a entity class name",
            "",
            function(text) 
                self:MsgStart()
                    net.WriteEntity( ent )
                    net.WriteString( text )
                self:MsgEnd()
            end
        )

	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        local text = net.ReadString()
		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent

		local spawned = ent:Give( text )
        if not IsValid(spawned) then return end
        spawned:Use(ent)
		print(tostring(ply:Nick() or ply) .." has given ".. tostring(ent:Nick() or ent) .." a SWEP; "..text)
	end 
} )

properties.Add( "strip", {
	MenuLabel = "Strip", -- Name to display on the context menu
	Order = 3, -- The order to display this property relative to other properties
	MenuIcon = "icon16/basket_delete.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
        Derma_Query(
            "The player will be stripped down to only their fists.",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                self:MsgEnd()
            end,
        	"No"
        )

	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()

		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent
		ent:StripWeapons( )
        ent:Give("weapon_hands_sh")
		print(tostring(ply:Nick() or ply) .." has stripped ".. tostring(ent:Nick() or ent) .." of their weapons.")
	end 
} )

properties.Add( "fullstrip", {
	MenuLabel = "Full Strip", -- Name to display on the context menu
	Order = 4, -- The order to display this property relative to other properties
	MenuIcon = "icon16/lorry_delete.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
        Derma_Query(
            "All weapons, including fists, will be stripped.",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                self:MsgEnd()
            end,
        	"No"
        )

	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()

		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent

		ent:StripWeapons( )
		print(tostring(ply:Nick() or ply) .." has full stripped ".. tostring(ent:Nick() or ent) .." of their weapons and fist.")
	end 
} )

properties.Add( "reset_org", {
	MenuLabel = "Reset organism", -- Name to display on the context menu
	Order = 5, -- The order to display this property relative to other properties
	MenuIcon = "icon16/heart_add.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
        Derma_Query(
            "Organism will be new like a respawn",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                self:MsgEnd()
            end,
        	"No"
        )

	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()

		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent
        
		hg.organism.Clear( ent.organism )
		print(tostring(ply:Nick() or ply) .." reset the health of ".. tostring(ent:Nick() or ent))
	end 
} )

properties.Add( "freeze", {
	MenuLabel = "Freeze", -- Name to display on the context menu
	Order = 6, -- The order to display this property relative to other properties
	MenuIcon = "icon16/control_pause_blue.png", -- The icon to display next to the property

	Filter = function( self, ent, ply )
        if not ply:ZCTools_GetAccess() then return false end 
	    if ( !IsValid( ent ) ) then return false end
        local pEnt = hg.RagdollOwner( ent ) or ent
        self.MenuLabel = pEnt:IsPlayer() and pEnt:IsFrozen() and "Unfreeze" or "Freeze"
        self.MenuIcon = pEnt:IsPlayer() and pEnt:IsFrozen() and "icon16/control_pause.png" or "icon16/control_pause_blue.png"
	    if ( ent:IsPlayer() ) then return true end
        if ( ent:IsRagdoll() ) and pEnt and pEnt:IsPlayer() and pEnt:Alive() then return true end
    end,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
        self:MsgStart()
            net.WriteEntity( ent )
        self:MsgEnd()
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()

		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent
        
		ent:Freeze(not ent:IsFrozen())
		print(tostring(ply:Nick() or ply) .. (not ent:IsFrozen() and " has frozen " or " has unfrozen ").. tostring(ent:Nick() or ent))
	end 
} )

properties.Add( "snatch", {
	MenuLabel = "Snatch", -- Name to display on the context menu
	Order = 7, -- The order to display this property relative to other properties
	MenuIcon = "icon16/cross.png", -- The icon to display next to the property

	Filter = function(self, ent, ply)
        if !CurrentRound then return false end
        
        return check(self, ent, ply)
    end,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
        Derma_Query(
            "If no players are around, he will simply disappear.",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                self:MsgEnd()
            end,
        	"No"
        )

	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()

		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent

		local bot = ents.Create("bot_fear")
        bot.Victim = ent
        bot:Spawn()
		print(tostring(ply:Nick() or ply) .." has snatched ".. tostring(ent:Nick() or ent))
	end 
} )

properties.Add( "ragdollize", {
	MenuLabel = "Stun/Get up", -- Name to display on the context menu
	Order = 8, -- The order to display this property relative to other properties
	MenuIcon = "icon16/anchor.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
		self:MsgStart()
			net.WriteEntity( ent )
		self:MsgEnd()
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()

		if not self:Filter(ent, ply) then return end
        ent = hg.RagdollOwner(ent) or ent

		if not IsValid(ent.FakeRagdoll) then
			print(tostring(ply:Nick() or ply) .." has stunned ".. tostring(ent:Nick() or ent))
			hg.LightStunPlayer(ent, 5)
		else
			print(tostring(ply:Nick() or ply) .." has unstunned ".. tostring(ent:Nick() or ent))
			hg.FakeUp(ent)
		end
	end 
} )

properties.Add( "vomit", {
	MenuLabel = "Make vomit", -- Name to display on the context menu
	Order = 9, -- The order to display this property relative to other properties
	MenuIcon = "pluv/pluv51.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
		self:MsgStart()
			net.WriteEntity( ent )
		self:MsgEnd()
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()

		if not self:Filter(ent, ply) then return end
        ent = hg.RagdollOwner(ent) or ent

		hg.organism.Vomit(ent)
		print(tostring(ply:Nick() or ply) .." forced ".. tostring(ent:Nick() or ent) .." to vomit.")
	end 
} )

properties.Add( "lobotomize", {
	MenuLabel = "Lobotomize", -- Name to display on the context menu
	Order = 10, -- The order to display this property relative to other properties
	MenuIcon = "pluv/pluv51.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
		self:MsgStart()
			net.WriteEntity( ent )
		self:MsgEnd()
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        
		if not self:Filter(ent, ply) then return end
        ent = hg.RagdollOwner(ent) or ent
        
        ent.organism.brain = ent.organism.brain + 0.05
        ply:ChatPrint("Lobotomized brain to "..math.Round(ent.organism.brain * 100).."%")
        print(tostring(ply:Nick() or ply) .." has lobotomized ".. tostring(ent:Nick() or ent))

        if ent.organism.brain >= 0.25 and ent.organism.brain < 0.3 then
            ply:ChatPrint("Consciousness loss on the next lobotomization!")
        end
    end 
} )

properties.Add("killsilent", {
	MenuLabel = "Kill (Silent)",
	Order = 11,
	MenuIcon = "icon16/cross.png",

	Filter = check,
	Action = function( self, ent )
		self:MsgStart()
			net.WriteEntity( ent )
		self:MsgEnd()
	end,
	Receive = function( self, length, ply )
		local ent = net.ReadEntity()

		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent
		print(tostring(ply:Nick() or ply) .." has silently killed ".. tostring(ent:Nick() or ent))
		ent:Kill()
	end 
})

properties.Add("removeply", {
	MenuLabel = "Remove",
	Order = 12,
	MenuIcon = "icon16/cross.png",

	Filter = check,
	Action = function( self, ent )
		self:MsgStart()
			net.WriteEntity( ent )
		self:MsgEnd()
	end,
	Receive = function( self, length, ply )
		local ent = net.ReadEntity()

		if ( !self:Filter( ent, ply ) ) then return end
        ent = hg.RagdollOwner( ent ) or ent
		print(tostring(ply:Nick() or ply) .." has removed ".. tostring(ent:Nick() or ent))
		ent:KillSilent()
		ent:Remove()
	end 
})

properties.Add( "setplayerclass", {
	MenuLabel = "Set player class", -- Name to display on the context menu
	Order = 15, -- The order to display this property relative to other properties
	MenuIcon = "vgui/entities/npc_nukude_proto_h", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
		self:MsgStart()
			net.WriteEntity( ent )
		self:MsgEnd()
	end,
	PlayerClass = function( self, ent, name )
		self:MsgStart()
			net.WriteEntity( ent )
			net.WriteString( name )
		self:MsgEnd()
	end,
	Receive = function( self, length, ply )
		local ent = net.ReadEntity()
		if not self:Filter(ent, ply) then return end -- this line was not here before
		local class = net.ReadString( )

		ent = hg.RagdollOwner(ent) or hg.GetCurrentCharacter(ent) or ent
		if IsValid(ent) and ent:IsPlayer() and player.classList[class] then
			ent:SetPlayerClass(class)
		end
	end,
	MenuOpen = function( self, option, ent, tr )
		local submenu = option:AddSubMenu()

		for name, tbl in pairs(player.classList) do
			local opt = submenu:AddOption(name)
			opt:SetRadio(true)
			opt:SetChecked(ent.PlayerClassName == name)
			opt:SetIsCheckable(true)
			opt.OnChecked = function(s, checked)
				self:PlayerClass(ent, name)
			end	
		end
	end
} )

properties.Add( "break_limb", {
	MenuLabel = "Break Limb",
	Order = 13,
	MenuIcon = "pluv/pluv51.png",

	Filter = check,
	MenuOpen = function( self, option, ent, tr )
		ent = hg.RagdollOwner(ent) or hg.GetCurrentCharacter(ent) or ent

		local submenu = option:AddSubMenu()

		submenu:AddOption("Neck", function() self:BreakLimb(ent, 0) end)

		submenu:AddOption("Left Arm", function() self:BreakLimb(ent, 1) end)

		submenu:AddOption("Right Arm", function() self:BreakLimb(ent, 2) end)

		submenu:AddOption("Left Leg", function() self:BreakLimb(ent, 3) end)

		submenu:AddOption("Right Leg", function() self:BreakLimb(ent, 4) end)

		submenu:AddOption("Spine 1", function() self:BreakLimb(ent, 5) end)

		submenu:AddOption("Spine 2", function() self:BreakLimb(ent, 6) end)

		submenu:AddOption("Spine 3", function() self:BreakLimb(ent, 7) end)
	end,

	BreakLimb = function( self, ent, id )
		self:MsgStart()
			net.WriteEntity( ent )
			net.WriteUInt( id, 8 )
		self:MsgEnd()
	end,

	Receive = function( self, length, ply )
		local ent = net.ReadEntity()
		local limb = net.ReadUInt( 8 )
        
		if not self:Filter(ent, ply) then return end
       	ent = hg.RagdollOwner(ent) or hg.GetCurrentCharacter(ent) or ent
        
        local dmgInfo = DamageInfo()
		if limb == 0 then
            hg.BreakNeck(ent)
        elseif limb == 1 then
            hg.organism.input_list.larmup(ent.organism, 0, 1, dmgInfo)
		elseif limb == 2 then
			hg.organism.input_list.rarmup(ent.organism, 0, 1, dmgInfo)
		elseif limb == 3 then
			hg.organism.input_list.llegup(ent.organism, 0, 1, dmgInfo)
		elseif limb == 4 then
			hg.organism.input_list.rlegup(ent.organism, 0, 1, dmgInfo)
		elseif limb == 5 or limb == 6 then
			-- spine 1 / spine 2 only count as broken once the damage reaches 1 (fake_spine1/2); a damage of 1 here
			-- only did ~0.7 of that, so they were left "almost broken" (disorientation only). Use enough damage to
			-- really break them, then make sure of it.
			local name = limb == 5 and "spine1" or "spine2"
			local org = ent.organism
			if org[name] < hg.organism["fake_" .. name] then
				hg.organism.input_list[name](org, 0, 10, dmgInfo)
				org[name] = math.max(org[name], hg.organism["fake_" .. name])
			end
		elseif limb == 7 then
			hg.organism.input_list.spine3(ent.organism, 0, 1, dmgInfo)
		end
	end
} )

properties.Add( "amputate_limb", {
	MenuLabel = "Amputate Limb",
	Order = 14,
	MenuIcon = "effects/arc9_eft/evil.png",

	Filter = check,
	MenuOpen = function( self, option, ent, tr )
		ent = hg.RagdollOwner(ent) or hg.GetCurrentCharacter(ent) or ent

		local submenu = option:AddSubMenu()

		submenu:AddOption("Head", function() self:AmputateLimb(ent, 0) end)

		submenu:AddOption("Left Arm", function() self:AmputateLimb(ent, 1) end)

		submenu:AddOption("Right Arm", function() self:AmputateLimb(ent, 2) end)

		submenu:AddOption("Left Leg", function() self:AmputateLimb(ent, 3) end)

		submenu:AddOption("Right Leg", function() self:AmputateLimb(ent, 4) end)

		submenu:AddOption("Amputate Torso", function() self:AmputateLimb(ent, 5) end)
	end,

	AmputateLimb = function( self, ent, id )
		self:MsgStart()
			net.WriteEntity( ent )
			net.WriteUInt( id, 8 )
		self:MsgEnd()
	end,

	Receive = function( self, length, ply )
		local ent = net.ReadEntity()
		local limb = net.ReadUInt( 8 )
        
		if not self:Filter(ent, ply) then return end
        ent = hg.RagdollOwner(ent) or ent
        
        local dmgInfo = DamageInfo()
		if limb == 0 then
			if SERVER and not ent.noHead then
				hg.ExplodeHead(ent)
			end
        elseif limb == 1 then
            hg.organism.AmputateLimb(ent.organism, "larm")
		elseif limb == 2 then
			hg.organism.AmputateLimb(ent.organism, "rarm")
		elseif limb == 3 then
			hg.organism.AmputateLimb(ent.organism, "lleg")
		elseif limb == 4 then
			hg.organism.AmputateLimb(ent.organism, "rleg")
		elseif limb == 5 then
			if not (ent.organism and ent.organism.torsoamputated) then
				hg.AmputateTorso(ent, VectorRand(-250, 250), false)
			end
		end
	end
} )

properties.Add( "nuggify", {
	MenuLabel = "Nuggify ♥", -- the heart
	Order = 16, -- The order to display this property relative to other properties
	MenuIcon = "icon16/heart.png", -- The icon to display next to the property

	Filter = check,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )
		self:MsgStart()
			net.WriteEntity( ent )
		self:MsgEnd()
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()

		if ( !self:Filter( ent, ply ) ) then return end
		ent = hg.RagdollOwner( ent ) or ent
		if not IsValid( ent ) or not ent:IsPlayer() then return end

		-- all four limbs off, healed, and no pain / depression / panic until they respawn (sv_afk_limbs_off_autoheal.lua)
		if not hg.NuggifyPlayer or not hg.NuggifyPlayer( ent, "You were nuggified." ) then
			ply:ChatPrint( "Could not nuggify " .. ent:Nick() .. " (dead, or the AFK script is not loaded)." )
			return
		end

		ply:ChatPrint( "Nuggified " .. ent:Nick() .. "." )
		print(tostring(ply:Nick() or ply) .." has nuggified ".. tostring(ent:Nick() or ent))
	end
} )

properties.Add( "heal_basic_wounds", {
	MenuLabel = "Heal Basic Wounds",
	Order = 5.5, -- right under "Reset organism"
	MenuIcon = "icon16/heart.png",

	Filter = check,
	Action = function( self, ent )
		Derma_Query(
			"Organism will be healed of basic wounds.",
			"Are you sure?",
			"Yes",
			function()
				self:MsgStart()
					net.WriteEntity( ent )
				self:MsgEnd()
			end,
			"No"
		)
	end,
	Receive = function( self, length, ply )
		local ent = net.ReadEntity()

		if ( !self:Filter( ent, ply ) ) then return end
		ent = hg.RagdollOwner( ent ) or ent
		if not IsValid( ent ) or not ent:IsPlayer() then return end

		-- bleeding, pain, blood, broken bones - a blown off limb stays blown off (sv_static_heal_tools.lua)
		if not hg.HealBasicWounds or not hg.HealBasicWounds( ent ) then
			ply:ChatPrint( "Could not heal " .. ent:Nick() .. " (dead?)." )
			return
		end

		print(tostring(ply:Nick() or ply) .." healed the basic wounds of ".. tostring(ent:Nick() or ent))
	end
} )

properties.Add( "slit_throat", {
	MenuLabel = "Slit Throat",
	Order = 15,
	MenuIcon = "icon16/cut.png",

	Filter = check,
	Action = function( self, ent )
		self:MsgStart()
			net.WriteEntity( ent )
		self:MsgEnd()
	end,
	Receive = function( self, length, ply )
		local ent = net.ReadEntity()

		if ( !self:Filter( ent, ply ) ) then return end
		ent = hg.RagdollOwner( ent ) or ent
		if not IsValid( ent ) or not ent:IsPlayer() then return end

		if not hg.SlitThroat or not hg.SlitThroat( ent, ply ) then
			ply:ChatPrint( "Could not slit the throat of " .. ent:Nick() .. " (dead?)." )
			return
		end

		print(tostring(ply:Nick() or ply) .." slit the throat of ".. tostring(ent:Nick() or ent))
	end
} )

local function doorCheck(self, ent, ply)
    if not ply:IsAdmin() then return false end
    if not IsValid(ent) then return false end
    if not ent:GetClass():lower():find("door") then return false end
    return true
end

properties.Add( "door_toggle", {
    MenuLabel = "Toggle Door",
    Order = 7,
    MenuIcon = "icon16/door.png",
    Filter = doorCheck,
    Action = function(self, ent)
        self:MsgStart()
            net.WriteEntity(ent)
        self:MsgEnd()
    end,
    Receive = function(self, length, ply)
        local ent = net.ReadEntity()
        if not self:Filter(ent, ply) then return end
        ent:Fire("toggle")
    end
})

properties.Add( "door_lock", {
    MenuLabel = "Lock Door",
    Order = 8,
    MenuIcon = "icon16/lock.png",
    Filter = doorCheck,
    Action = function(self, ent)
        self:MsgStart()
            net.WriteEntity(ent)
        self:MsgEnd()
    end,
    Receive = function(self, length, ply)
        local ent = net.ReadEntity()
        if not self:Filter(ent, ply) then return end
        ent:Fire("lock")
    end
})

properties.Add( "door_unlock", {
    MenuLabel = "Unlock Door",
    Order = 9,
    MenuIcon = "icon16/lock_open.png",
    Filter = doorCheck,
    Action = function(self, ent)
        self:MsgStart()
            net.WriteEntity(ent)
        self:MsgEnd()
    end,
    Receive = function(self, length, ply)
        local ent = net.ReadEntity()
        if not self:Filter(ent, ply) then return end
        ent:Fire("unlock")
    end
})

local defaultinv = {
    Weapons = {},
    Ammo = {},
    Armor = {},
    Attachments = {}
}
local function Respawn(ply,body)
    if ply:Alive() then
        ply:Kill()
    end
    ply.gottarespawn = true
    //OverrideSpawn = true
    timer.Simple(0.1, function()
        ply:Spawn()
        //OverrideSpawn = false
        timer.Simple(0.1, function()
            ply.inventory = table.Copy(body.inventory or defaultinv)
            --PrintTable(ply.inventory)
            
            ply:SetNetVar("Inventory", ply.inventory)
            ply:SetNetVar("Armor",body:GetNetVar( "Armor", {} ))
            ply:SetNetVar("HideArmorRender", body:GetNetVar("HideArmorRender", false))
            body:SetNetVar( "Armor", {} )
            body:SetNetVar("HideArmorRender", false)

            for k,v in pairs( ply.inventory["Weapons"] ) do
                --print(k,v)
                if v == true or not IsValid(v) then continue end
                v:SetParent( ply )
                v:SetOwner( ply )
                v:Use( ply )
            end
            for k,v in pairs( ply.inventory["Ammo"] ) do
                --print(k,v)
                ply:SetAmmo( v, k )
            end
            ply:Give( "weapon_hands_sh" )
            hg.Fake( ply, body )
            hg.LightStunPlayer( ply )

            timer.Simple(0.1,function()
                if body.CurAppearance then
                    local color = body:GetNWVector("PlayerColor", vector_origin)
                    body.CurAppearance.AColor = Color( color[1] * 255,color[2] * 255,color[3] * 255 )
                    ply:SetPlayerColor(color)
                    hg.Appearance.ForceApplyAppearance( ply, body.CurAppearance )
                    ply:SetModel(body:GetModel())
                else
                    -- prevent funny submaterial glitch
                    local Appearance = ply.CurAppearance or hg.Appearance.GetRandomAppearance()
                    Appearance.AColthes = ""
                    ply:SetNetVar("Accessories", "")
                    ply:SetModel(body:GetModel())
                    ply:SetSubMaterial()
                    ply:SetPlayerColor(ply:GetNWVector("PlayerColor", vector_origin))
                end
                ply:Give( "weapon_hands_sh" )
            end)
        end)
    end)
end

hg.RespawnIntoBody = Respawn

properties.Add( "respawn_ply_in_rag", {
	MenuLabel = "Respawn Player", -- Name to display on the context menu
	Order = 1, -- The order to display this property relative to other properties
	MenuIcon = "icon16/heart.png", -- The icon to display next to the property

	Filter = function( self, ent, ply )
        if not ply:ZCTools_GetAccess() then return false end 
	    if ( !IsValid( ent ) ) then return false end
        local pEnt = hg.RagdollOwner( ent ) or ent
        if ( pEnt:IsRagdoll() ) then return true end
    end,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )

        hg.DermaPlayerQuery(
            function( ply )
                self:MsgStart()
                    net.WriteEntity( ent )
                    net.WriteEntity( ply )
                self:MsgEnd()
        end)
        
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        local sPly = net.ReadEntity()
		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        --ent = hg.RagdollOwner( ent ) or ent
        
		Respawn(sPly,ent)
	end 
} )

properties.Add( "respawn_lply_in_rag", {
	MenuLabel = "Spawn Self", -- Name to display on the context menu
	Order = 2, -- The order to display this property relative to other properties
	MenuIcon = "icon16/heart.png", -- The icon to display next to the property

	Filter = function( self, ent, ply )
        if not ply:ZCTools_GetAccess() then return false end 
	    if ( !IsValid( ent ) ) then return false end
        local pEnt = hg.RagdollOwner( ent ) or ent
        if ( pEnt:IsRagdoll() ) then return true end
    end,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )

        Derma_Query(
            "You will take over this body, and respawn as this character.",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                    net.WriteEntity( LocalPlayer() )
                self:MsgEnd()
            end,
        	"No"
        )    
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        local sPly = net.ReadEntity()
		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        --ent = hg.RagdollOwner( ent ) or ent
        
		Respawn(sPly,ent)
	end 
} )

properties.Add( "respawn_ragply_in_rag", {
	MenuLabel = "Spawn RagOwner", -- Name to display on the context menu
	Order = 3, -- The order to display this property relative to other properties
	MenuIcon = "icon16/heart.png", -- The icon to display next to the property

	Filter = function( self, ent, ply )
        if not ply:ZCTools_GetAccess() then return false end 
	    if ( !IsValid( ent ) ) then return false end
        local pEnt = hg.RagdollOwner( ent ) or ent
        if ( pEnt:IsRagdoll() ) then return true end
    end,
	Action = function( self, ent ) -- The action to perform upon using the property ( Clientside )

        Derma_Query(
            "The Player of this ragdoll will be respawned into his body",
            "Are you sure?",
            "Yes",
            function()
                self:MsgStart()
                    net.WriteEntity( ent )
                self:MsgEnd()
            end,
        	"No"
        )    
	end,
	Receive = function( self, length, ply ) -- The action to perform upon using the property ( Serverside )
		local ent = net.ReadEntity()
        local sPly = ent.ply
		--if ( !properties.CanBeTargeted( ent, ply ) ) then return end
		if ( !self:Filter( ent, ply ) ) then return end
        if not sPly then return end
        --ent = hg.RagdollOwner( ent ) or ent
        
		Respawn(sPly,ent)
	end 
} )


--hg.Fake(owner, body)


properties.Add( "ignite_player", {
	MenuLabel = "Ignite",
	Order = 20,
	MenuIcon = "icon16/fire.png",

	Filter = check,
	Action = function( self, ent )
		self:MsgStart()
			net.WriteEntity( ent )
		self:MsgEnd()
	end,
	Receive = function( self, length, ply )
		local ent = net.ReadEntity()

		if ( !self:Filter( ent, ply ) ) then return end
		ent = hg.RagdollOwner( ent ) or ent
		if not IsValid( ent ) or not ent:IsPlayer() or not ent:Alive() then return end

		ent:Ignite( 15 )
		if IsValid( ent.FakeRagdoll ) then ent.FakeRagdoll:Ignite( 15 ) end

		print(tostring(ply:Nick() or ply) .." set ".. tostring(ent:Nick() or ent) .." on fire")
	end
} )

-- Remove left / right eye (the eye is popped out and that side goes blind; see organism/sv_eyegore.lua)
for _, eye in ipairs({
	{ name = "remove_eye_left",  label = "Remove Left Eye",  side = "l", word = "left"  },
	{ name = "remove_eye_right", label = "Remove Right Eye", side = "r", word = "right" },
}) do
	properties.Add( eye.name, {
		MenuLabel = eye.label,
		Order = 21,
		MenuIcon = "icon16/eye.png",

		Filter = check,
		Action = function( self, ent )
			self:MsgStart()
				net.WriteEntity( ent )
			self:MsgEnd()
		end,
		Receive = function( self, length, ply )
			local ent = net.ReadEntity()

			if ( !self:Filter( ent, ply ) ) then return end
			ent = hg.RagdollOwner( ent ) or ent
			if not IsValid( ent ) or not ent:IsPlayer() then return end

			if not hg.RemoveEye or not hg.RemoveEye( ent, eye.side ) then
				ply:ChatPrint( "Could not remove the " .. eye.word .. " eye of " .. ent:Nick() .. " (dead, or already gone)." )
				return
			end

			print(tostring(ply:Nick() or ply) .." removed the ".. eye.word .." eye of ".. tostring(ent:Nick() or ent))
		end
	} )
end

-- ---------------------------------------------------------------------------------------------
-- Sounds: play one of the ambient body sounds (fart, stomach grumble, ...) on a player.
-- The events themselves live in organism/tier_1/modules/sv_random_event.lua.
-- ---------------------------------------------------------------------------------------------
local bodySounds = {
	{ label = "Fart",             event = "Fart"   },
	{ label = "Stomach grumble",  event = "Hungry" },
	{ label = "Burp",             event = "Burp"   },
	{ label = "Cough",            event = "Cough"  },
	{ label = "Sneeze",           event = "Sneeze" },
}

properties.Add( "body_sounds", {
	MenuLabel = "Sounds",
	Order = 18,
	MenuIcon = "icon16/sound.png",

	Filter = check,
	MenuOpen = function( self, option, ent, tr )
		ent = hg.RagdollOwner(ent) or hg.GetCurrentCharacter(ent) or ent

		local submenu = option:AddSubMenu()

		for id, snd in ipairs(bodySounds) do
			submenu:AddOption(snd.label, function() self:PlayBodySound(ent, id) end)
		end

		submenu:AddSpacer()
		submenu:AddOption("Random", function() self:PlayBodySound(ent, 0) end)
	end,

	PlayBodySound = function( self, ent, id )
		self:MsgStart()
			net.WriteEntity( ent )
			net.WriteUInt( id, 8 )
		self:MsgEnd()
	end,

	Receive = function( self, length, ply )
		local ent = net.ReadEntity()
		local id = net.ReadUInt( 8 )

		if not self:Filter(ent, ply) then return end
		ent = hg.RagdollOwner(ent) or ent
		if not IsValid(ent) or not ent:IsPlayer() then return end

		local snd = bodySounds[id == 0 and math.random(#bodySounds) or id]
		if not snd then return end

		local module = hg.organism and hg.organism.module and hg.organism.module.random_events
		if not module or not module.PlayBodySound then return end

		if module.PlayBodySound(ent, snd.event) then
			print(tostring(ply:Nick() or ply) .." played the '".. snd.label .."' sound on ".. tostring(ent:Nick() or ent) ..".")
		end
	end
} )

-- ---------------------------------------------------------------------------------------------
-- Torture: Break Limb / Make vomit / Lobotomize / Ignite, plus a "Tera's Stuff" sub-menu (Nuggify, Slit Throat,
-- and any new custom command of yours) and a "Super Torture" sub-menu (Furrify).
-- The original entries are hidden from the main list (client side only - the server keeps using their
-- Receive / Filter) and are shown inside this sub-menu instead. To put another command in here, add it to
-- the `items` table below (use { label = "...", icon = "...", items = {...} } for a nested sub-menu).
-- ---------------------------------------------------------------------------------------------
if CLIENT then
	local tortureItems = {
		"break_limb",
		"vomit",
		"lobotomize",
		"ignite_player",
		-- Tera's Stuff: add any new custom command of yours to this list
		{ label = "Tera's Stuff", icon = "icon16/star.png", items = { "nuggify", "slit_throat", "remove_eye_left", "remove_eye_right" } },
		{ label = "Super Torture", icon = "icon16/bomb.png", items = { "furrify" } },
	}

	-- hide the original entry from the main context menu; keep its real filter for the sub-menu
	-- (some of them, like furrify, are registered by another file, so this retries until they exist)
	local function HideProp(name)
		local prop = properties.List and properties.List[name]
		if not prop then return false end
		if not prop.TortureHidden then
			prop.TortureHidden = true
			prop.TortureFilter = prop.Filter
			prop.Filter = function() return false end
		end
		return true
	end

	local function Walk(items, fn)
		for _, item in ipairs(items) do
			if istable(item) then Walk(item.items, fn) else fn(item) end
		end
	end

	-- the stock sandbox "Ignite" would show up a second time on a player's ragdoll; Torture > Ignite covers that
	local function PatchStockIgnite()
		local prop = properties.List and properties.List["ignite"]
		if not prop then return false end -- not registered (yet)
		if not prop.StaticPatched then
			prop.StaticPatched = true
			local oldFilter = prop.Filter
			prop.Filter = function(self, ent, ply)
				if IsValid(ent) and hg.RagdollOwner(ent) then return false end
				if oldFilter then return oldFilter(self, ent, ply) end
				return true
			end
		end
		return true
	end

	local function HideAll()
		local all = PatchStockIgnite()
		Walk(tortureItems, function(name) if not HideProp(name) then all = false end end)
		return all
	end

	if not HideAll() then
		local giveUp = RealTime() + 60 -- (the stock Ignite may not exist at all; don't look forever)
		hook.Add("Think", "Static_TortureHideProps", function()
			if HideAll() or RealTime() > giveUp then hook.Remove("Think", "Static_TortureHideProps") end
		end)
	end

	local function Applies(name, ent)
		local prop = properties.List and properties.List[name]
		return prop and prop.TortureFilter and prop:TortureFilter(ent, LocalPlayer())
	end

	local function HasAny(items, ent)
		for _, item in ipairs(items) do
			if istable(item) then
				if HasAny(item.items, ent) then return true end
			elseif Applies(item, ent) then
				return true
			end
		end
		return false
	end

	local function Fill(menu, items, ent, tr)
		for _, item in ipairs(items) do
			if istable(item) then
				if HasAny(item.items, ent) then
					local submenu, opt = menu:AddSubMenu(item.label)
					if item.icon and IsValid(opt) then opt:SetIcon(item.icon) end
					Fill(submenu, item.items, ent, tr)
				end
			elseif Applies(item, ent) then
				local prop = properties.List[item]
				local opt
				if prop.MenuOpen then
					opt = menu:AddOption(prop.MenuLabel)
					prop:MenuOpen(opt, ent, tr)
				else
					opt = menu:AddOption(prop.MenuLabel, function() prop:Action(ent, tr) end)
				end
				if prop.MenuIcon and IsValid(opt) then opt:SetIcon(prop.MenuIcon) end
			end
		end
	end

	properties.Add("torture", {
		MenuLabel = "Torture",
		Order = 19,
		MenuIcon = "icon16/lightning.png",

		Filter = function(self, ent, ply)
			return HasAny(tortureItems, ent)
		end,

		MenuOpen = function(self, option, ent, tr)
			Fill(option:AddSubMenu(), tortureItems, ent, tr)
		end,

		Action = function() end
	})
end
