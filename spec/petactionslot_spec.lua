-- A Pet Action fires WoW's secure "pet" type, which calls
-- CastPetAction(action, unit). That needs the pet bar slot as a NUMBER: the
-- string "5" the Editor saves errors with "Usage: CastPetAction(index, target)"
-- (#2314). The slot must be a number in the compiled step, and stay one through
-- the secure snippet that packs every step as text.
describe(
  "Pet Action slot",
  function()
    local Statics
    local function read(path)
      local f = assert(io.open(path, "rb"))
      local s = f:read("*a")
      f:close()
      return s
    end

    setup(
      function()
        require("../spec/mockGSE")
        require("../GSE/API/Statics")
        require("../GSE/API/InitialOptions")
        require("../GSE/API/StringFunctions")
        require("../GSE/API/CharacterFunctions")
        require("../GSE/API/Storage")
        require("../GSE/API/translator")
        Statics = GSE.Static
        GSE.GetGCD = function() return 1.5 end
        GSE.GetClickRate = function() return 100 end
        GSE.GetSpellInfo = function() return nil end
        GSE.GetSpellId = function() return nil end
      end
    )

    it(
      "compiles a typed slot as a number",
      function()
        local compiled = GSE.CompileTemplate({Actions = {
          {Type = Statics.Actions.Action, type = "pet", action = "5", unit = "target"},
        }})
        assert.equals("pet", compiled[1].type)
        assert.equals(5, compiled[1].action)
        assert.equals("target", compiled[1].unit)
      end
    )

    it(
      "leaves a slot that is not a number as written",
      function()
        local compiled = GSE.CompileTemplate({Actions = {
          {Type = Statics.Actions.Action, type = "pet", action = "Claw"},
        }})
        assert.equals("Claw", compiled[1].action)
      end
    )

    it(
      "casts a number past the pet bar's slots as that pet spell's ID",
      function()
        local compiled = GSE.CompileTemplate({Actions = {
          {Type = Statics.Actions.Action, type = "pet", action = "16827", unit = "target"},
        }})
        assert.equals("spell", compiled[1].type)
        assert.equals(16827, compiled[1].spell)
        assert.is_nil(compiled[1].action)
        assert.equals("target", compiled[1].unit)
        local slot = GSE.CompileTemplate({Actions = {
          {Type = Statics.Actions.Action, type = "pet", action = "10"},
        }})
        assert.equals("pet", slot[1].type)
        assert.equals(10, slot[1].action)
      end
    )

    it(
      "lists the pet's spellbook on Tab in a Pet block: bar slot if on the bar, else spell ID",
      function()
        local src = read("GSE_QoL/QoL.lua")
        local s = assert(src:find("local function actionTypeOf", 1, true))
        local e = assert(src:find("\nend", src:find("GSE.OnEditorSpellTab = function", 1, true), true))
        local menu, onTab
        local env = {
          type = type, ipairs = ipairs, pairs = pairs, tostring = tostring, table = table,
          Enum = {SpellBookSpellBank = {Pet = 1}},
          C_SpellBook = {
            HasPetSpells = function() return 4 end,
            GetSpellBookItemInfo = function(i, bank)
              assert(bank == 1, "reads the pet bank")
              return ({
                {name = "Growl", spellID = 2649},
                {name = "Claw", spellID = 16827},
                {name = "Avoidance", spellID = 65220, isPassive = true},
                {name = "Bite", spellID = 17253},
              })[i]
            end,
          },
          L = setmetatable({}, {__index = function(_, k) return k end}),
          GSE = {isEmpty = function(v) return v == nil or v == "" end, Store = function() return {} end},
          NUM_PET_ACTION_SLOTS = 10,
          PET_ACTION_ATTACK = "Attack",
          GetPetActionInfo = function(slot)
            if slot == 1 then return "PET_ACTION_ATTACK", "PET_ATTACK_TEXTURE", true end
            if slot == 5 then return "Claw", 132140, false, nil, nil, nil, 16827 end
          end,
          getPlayerSpells = function() return {"Serpent Sting"} end,
          MenuUtil = {CreateContextMenu = function(_, gen)
            menu = {}
            local root = {
              CreateTitle = function(_, t) menu[#menu + 1] = "#" .. t end,
              CreateButton = function(_, t, fn) menu[#menu + 1] = t; menu[t] = fn end,
            }
            gen(nil, root)
          end},
        }
        env._G = env
        local fn = assert(loadstring(src:sub(s, e + 3)))
        setfenv(fn, env)
        fn()
        local applied
        local box = {editBox = {SetScript = function(_, _, f) onTab = f end}}
        local pet = {type = "pet"}
        env.GSE.OnEditorSpellTab(box, nil, function(v) applied = v end, pet)
        onTab()
        assert.same({"#Pet Ability", "Bite", "Claw", "Growl", "#Insert GSE Variable"},
          {menu[1], menu[2], menu[3], menu[4], menu[5]})
        menu["Claw"]()
        assert.equals("5", applied, "on the bar: its slot")
        menu["Bite"]()
        assert.equals("17253", applied, "off the bar: its spell ID")
        pet.type = "spell"
        onTab()
        assert.same({"#Insert Spell", "Serpent Sting"}, {menu[1], menu[2]})
      end
    )

    it(
      "is a number again after the secure snippet unpacks the steps",
      function()
        local storage = read("GSE/API/Storage.lua")
        local unpack = assert(storage:match("(        for _, j in ipairs%(splitB%) do.-\n        end)\r?\n"))
        local run = assert(loadstring(
          "local splitB = ...\nlocal spelllist, k, x = {{{}}}, 1, 1\n" .. unpack .. "\nreturn spelllist[1][1]"))
        local step = run({"type\002pet", "action\0025", "unit\002target", "spell\00217"})
        assert.equals(5, step.action)
        assert.equals(17, step.spell)
        assert.equals("pet", step.type)
        assert.equals("target", step.unit)
      end
    )

    it(
      "shows the pet bar slot's icon in the Editor",
      function()
        local editor = read("GSE_GUI/Editor.lua")
        assert.truthy(editor:find('and actionType ~= "toy" and actionType ~= "pet" then', 1, true))
        assert.truthy(editor:find("local _, texture, isToken = GetPetActionInfo(slot)", 1, true))
        assert.truthy(editor:find("if isToken then texture = _G[texture] end", 1, true))
        assert.truthy(editor:find("if slot and slot > (NUM_PET_ACTION_SLOTS or 10) then", 1, true))
      end
    )
  end
)
