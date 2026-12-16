-- The Editor's Bugs page (Larry, 2026-11-30): the errors BugGrabber has caught
-- that are GSE's, each as a bug report laid out as the issue template is, with
-- what the game can tell filled in.
--
-- The page's plain Lua (which errors are GSE's, the list line, the report) is
-- lifted from GSE_GUI/Editor_Bugs.lua and run here. The rest is read as text.
describe("the Editor's Bugs page", function()
  local function readSource(path)
    local fh = assert(io.open(path, "r"))
    local src = fh:read("*a")
    fh:close()
    return (src:gsub("\r\n", "\n"):gsub("\r", "\n"))
  end
  local bugs = readSource("GSE_GUI/Editor_Bugs.lua")

  local function logic()
    local s = assert(bugs:find("-- BUGS LOGIC BEGIN", 1, true), "start of the logic not found")
    local e = assert(bugs:find("-- BUGS LOGIC END", s, true), "end of the logic not found")
    local compile = loadstring or load
    local GSE = { GUI = {} }
    -- A fixed clock, so the times in a report do not depend on the machine's zone.
    local function date(format, when) return os.date("!" .. format, when) end
    assert(compile("local GSE, date = ...\n" .. bugs:sub(s, e - 1)))(GSE, date)
    return GSE.GUI
  end

  local WHEN = 1795996800 -- 2026-11-30 00:00 UTC
  local function err(message, stack, extra)
    local e = { message = message, stack = stack, session = 7, time = WHEN, counter = 1 }
    for k, v in pairs(extra or {}) do e[k] = v end
    return e
  end

  describe("which errors are GSE's", function()
    local GUI = logic()
    local function mine(message, stack)
      return #GUI.GSEErrors({ err(message, stack) }) == 1
    end

    it("one whose message names a file of GSE's", function()
      assert.is_true(mine("Interface/AddOns/GSE_GUI/Editor.lua:6276: attempt to index field '?' (a nil value)"))
      assert.is_true(mine("Interface\\AddOns\\GSE\\API\\Storage.lua:12: boom"))
      assert.is_true(mine("...ace/AddOns/GSE_Actionbar/Actions.lua:9: boom"))
    end)

    it("one that only passes through a file of GSE's", function()
      assert.is_true(mine("Interface/AddOns/Blizzard_ActionBar/ActionButton.lua:5: bad",
        "[Interface/AddOns/Blizzard_ActionBar/ActionButton.lua]:5: in function 'Update'\n"
        .. "[Interface/AddOns/GSE/API/Events.lua]:300: in function <Interface/AddOns/GSE/API/Events.lua:290>"))
    end)

    it("one where a protected action was blocked for GSE", function()
      assert.is_true(mine("[ADDON_ACTION_BLOCKED] AddOn 'GSE' tried to call the protected function 'Button:SetAttribute()'."))
      assert.is_false(mine("[ADDON_ACTION_BLOCKED] AddOn 'Questie' tried to call the protected function 'coResume()'."))
    end)

    it("not another addon's", function()
      assert.is_false(mine("Interface/AddOns/Chattynator/Skins/ElvUI.lua:56: attempt to index upvalue 'S' (a nil value)",
        "[Interface/AddOns/Chattynator/Skins/ElvUI.lua]:56: in function <...>"))
      -- Larry's own addons beside GSE are not GSE.
      assert.is_false(mine("Interface/AddOns/GSE_Tracker/tracker/core.lua:4: boom"))
      assert.is_false(mine("Interface/AddOns/GSE_Companion/Companion.lua:4: boom"))
    end)

    it("not one that only passes through the shared libraries in GSE's Lib folder", function()
      assert.is_false(mine("Interface/AddOns/ElvUI/Core/General/Math.lua:10: boom",
        "[Interface/AddOns/ElvUI/Core/General/Math.lua]:10: in function 'f'\n"
        .. "[Interface/AddOns/GSE/Lib/CallbackHandler-1.0/CallbackHandler-1.0.lua]:19: in function <...>\n"
        .. "[Interface/AddOns/GSE/Lib/AceEvent-3.0/AceEvent-3.0.lua]:70: in function <...>"))
      -- A library's own error with GSE's own code in the stack still is.
      assert.is_true(mine("Interface/AddOns/GSE/Lib/AceLocale-3.0/AceLocale-3.0.lua:27: Missing entry",
        "[Interface/AddOns/GSE/Lib/AceLocale-3.0/AceLocale-3.0.lua]:27: in function <...>\n"
        .. "[Interface/AddOns/GSE_GUI/Editor.lua]:2356: in function <...>"))
    end)

    it("lists them newest first, and survives a list that is not one", function()
      local older = err("Interface/AddOns/GSE/API/Storage.lua:1: first")
      local other = err("Interface/AddOns/Questie/Questie.lua:1: not ours")
      local newer = err("Interface/AddOns/GSE_GUI/Editor.lua:2: second")
      local found = GUI.GSEErrors({ older, other, newer })
      assert.are.equal(2, #found)
      assert.are.equal(newer, found[1])
      assert.are.equal(older, found[2])
      assert.are.equal(0, #GUI.GSEErrors(nil))
      assert.are.equal(0, #GUI.GSEErrors({ "text", { message = 5 } }))
    end)
  end)

  describe("a list line", function()
    local GUI = logic()
    it("is the count, the time and the message's first line from the file on", function()
      local line = GUI.BugListLine(err("Interface/AddOns/GSE_GUI/Editor.lua:6276: attempt to index field '?' (a nil value)\nmore",
        nil, { counter = 3 }))
      assert.are.equal("3x  11-30 00:00  Editor.lua:6276: attempt to index field '?' (a nil value)", line)
    end)
  end)

  describe("a report", function()
    local GUI = logic()
    local info = {
      os = "Windows 64bit", game = "WoW Forever 1.60.2 (build 71139, interface 16001)", gse = "3.3.41",
      session = 7, context = { "Locale: enUS", "Bar addons loaded: Bartender4 4.15" },
    }
    local report = GUI.BugReportText(err("Interface/AddOns/GSE_GUI/Editor.lua:6276: |cffff0000attempt|r to index",
      "[Interface/AddOns/GSE_GUI/Editor.lua]:6276: in function 'GUIDrawMacroEditor'\n",
      { counter = 3, locals = "editframe = <table> {\n}\n" }), info)

    it("has the issue template's sections, in its order", function()
      local template = readSource(".github/ISSUE_TEMPLATE/bug_report.md")
      local at = 1
      for _, heading in ipairs({ "Describe the bug:", "To reproduce:", "The error:", "Screenshots:",
        "Expected behavior:", "GSE.lua file:", "Desktop", "GSE Version:", "Additional context:" }) do
        assert.truthy(template:find("**" .. heading, 1, true), "the template has no " .. heading)
        local found = report:find("**" .. heading, at, true)
        assert.truthy(found, "the report has no " .. heading .. " after the one before it")
        at = found
      end
    end)

    it("carries the error whole, as plain text in a code block", function()
      assert.truthy(report:find("```\n3x Interface/AddOns/GSE_GUI/Editor.lua:6276: attempt to index\n"
        .. "[Interface/AddOns/GSE_GUI/Editor.lua]:6276: in function 'GUIDrawMacroEditor'\n\nLocals:\neditframe = <table> {\n}\n```",
        1, true))
    end)

    it("fills in what the game told", function()
      assert.truthy(report:find(" - OS: Windows 64bit", 1, true))
      assert.truthy(report:find(" - Game Version: WoW Forever 1.60.2 (build 71139, interface 16001)", 1, true))
      assert.truthy(report:find(" - Version: 3.3.41", 1, true))
      assert.truthy(report:find(" - Seen 3 times, last 2026-11-30 00:00, this session", 1, true))
      assert.truthy(report:find(" - Locale: enUS\n - Bar addons loaded: Bartender4 4.15", 1, true))
    end)

    it("says when the error is from an earlier session, and cuts long locals", function()
      local old = GUI.BugReportText(err("Interface/AddOns/GSE/API/Storage.lua:1: x", nil,
        { session = 3, locals = string.rep("a", 5000) }), info)
      assert.truthy(old:find(" - Seen 1 time, last 2026-11-30 00:00, in an earlier session", 1, true))
      assert.truthy(old:find(string.rep("a", 4000) .. "\n(cut here)", 1, true))
      assert.is_nil(old:find(string.rep("a", 4001), 1, true))
    end)

    it("is still a report with nothing told", function()
      local bare = GUI.BugReportText({ message = "Interface/AddOns/GSE/API/Storage.lua:1: x" })
      assert.truthy(bare:find(" - OS: ?", 1, true))
      assert.truthy(bare:find(" - Seen 1 time", 1, true))
    end)
  end)

  describe("in the Editor", function()
    local editor = readSource("GSE_GUI/Editor.lua")

    it("is the last tab, and opens as a page", function()
      local s = assert(editor:find("local function editorTabList()", 1, true))
      local list = editor:sub(s, assert(editor:find("\nend\n", s, true)))
      local keys = {}
      for key in list:gmatch('{ key = "(%w+)"') do keys[#keys + 1] = key end
      assert.are.equal("bugs", keys[#keys])
      assert.truthy(list:find('GSE.GUI.OpenEditorPage(editframe, "bugs")', 1, true))
      assert.truthy(editor:find('page == "import" or page == "help" or page == "bugs"', 1, true))
      assert.truthy(editor:find("GSE.GUI.DrawBugsPage(container,", 1, true))
    end)

    it("is loaded before the Editor, with an icon and its strings", function()
      local toc = readSource("GSE_GUI/GSE_GUI.toc")
      local page, main = toc:find("\nEditor_Bugs.lua\n", 1, true), toc:find("\nEditor.lua\n", 1, true)
      assert.truthy(page and main and page < main)
      assert.truthy(readSource("GSE/API/Statics.lua"):find("Statics.Icons.Bugs = ", 1, true))
      local enUS = readSource("GSE/Localization/ModL_enUS.lua")
      for key in bugs:gmatch('L%["(.-)"%]') do
        assert.truthy(enUS:find('L["' .. key .. '"] = true', 1, true), "no English string for: " .. key)
      end
      assert.truthy(enUS:find('L["Bugs"] = true', 1, true))
    end)

    -- Resizing the Editor on the Bugs tab grew the list to the pane's height
    -- (Larry, 2026-12-01): the resize sized the sequence page's boxes, which
    -- the page had been built of once they were let go.
    it("lets go of the sequence page's boxes when a page opens, before the page is drawn", function()
      local s = assert(editor:find("function GSE.GUI.OpenEditorPage(editframe, page)", 1, true))
      local body = editor:sub(s, assert(editor:find("\nend\n", s, true)))
      local released = assert(body:find("container:ReleaseChildren()", 1, true))
      local dropped = assert(body:find("editframe.scroller, editframe.baseContainer = nil, nil", 1, true))
      local drawn = assert(body:find("GSE.GUI.DrawBugsPage(container,", 1, true))
      assert.is_true(released < dropped and dropped < drawn)
    end)

    it("fits its report to the pane when the Editor is resized, without drawing it again", function()
      assert.truthy(editor:find("editframe.fitPage = GSE.GUI.DrawBugsPage(container,", 1, true))
      local s = assert(editor:find("local function fitEditorPage()", 1, true))
      local rest = editor:sub(s)
      local stop = assert(rest:find('editframe:SetCallback("OnResizeStop"', 1, true))
      assert.truthy(rest:find("fitEditorPage()", stop, true))
      -- And as the window is sized, a drag included.
      assert.truthy(rest:find('"OnSizeChanged"', stop, true))
      assert.truthy(rest:find("            fitEditorPage()\n        end\n    )", 1, true))
      local f = assert(bugs:find("return function(newRoom)", 1, true))
      local fit = bugs:sub(f, assert(bugs:find("\nend\n", f, true)))
      assert.truthy(fit:find("report:SetNumLines(reportLines(room, listed))", 1, true))
      assert.is_nil(fit:find("redraw()", 1, true))
    end)

    -- Wiping the bugs in BugSack left them listed here (Larry, 2026-12-01).
    it("draws the pages that are up again when BugGrabber's list is wiped, and forgets a page that left", function()
      local s = assert(bugs:find("local function watchReset()", 1, true))
      local _, e = bugs:find("\nend\n", s, true)
      local watch = bugs:sub(s, assert(e))
      assert.truthy(watch:find('hooksecurefunc(grabber, "Reset"', 1, true))
      assert.truthy(watch:find("for _, draw in pairs(openPages) do draw() end", 1, true))
      -- Run it: one wipe draws every page that is up, once, and none that left.
      local hook, later
      local env = setmetatable({
        _G = { BugGrabber = { Reset = function() end } },
        hooksecurefunc = function(_, name, fn) assert.are.equal("Reset", name); hook = fn end,
        C_Timer = { After = function(_, fn) later = fn end },
      }, { __index = _G })
      local chunk = assert(loadstring("local openPages = {}\nlocal resetWatched\n" .. watch .. "\nreturn watchReset, openPages"))
      setfenv(chunk, env)
      local watchReset, openPages = chunk()
      watchReset()
      watchReset()
      local drawn = { up = 0, left = 0 }
      openPages.up = function() drawn.up = drawn.up + 1 end
      openPages.left = function() drawn.left = drawn.left + 1 end
      openPages.left = nil
      hook()
      later()
      assert.are.same({ up = 1, left = 0 }, drawn)
      assert.truthy(bugs:find("openPages[outer] = redraw", 1, true))
      assert.truthy(bugs:find('outer:SetCallback("OnRelease", function() openPages[outer] = nil end)', 1, true))
    end)

    -- Options > Tools & Diagnostics > Show the Bugs Tab (Larry, 2026-12-01).
    it("can be turned off in the Options, and is on where it was never chosen", function()
      local s = assert(editor:find("function GSE.GUI.BugsTabHidden()", 1, true))
      local _, e = editor:find("\nend\n", s, true)
      local env = setmetatable({ GSE = { GUI = {} } }, { __index = _G })
      local chunk = assert(loadstring(editor:sub(s, assert(e)) .. "\nreturn GSE.GUI.BugsTabHidden"))
      setfenv(chunk, env)
      local hidden = chunk()
      assert.is_false(hidden())
      env.GSE.GSEOptions = {}
      assert.is_false(hidden())
      env.GSE.GSEOptions.HideBugsTab = true
      assert.is_true(hidden())
      assert.truthy(editor:find('button:SetShown(not hidden and not (noBugs and key == "bugs"))', 1, true))

      local options = readSource("GSE/Options/Options.lua")
      local row = assert(options:find('"gseShowBugsTab"', 1, true))
      local before = options:sub(row - 500, row)
      assert.truthy(before:find("GSEOptions.HideBugsTab ~= true", 1, true))
      assert.truthy(before:find("GSEOptions.HideBugsTab = (not value) and true or nil", 1, true))
      assert.truthy(before:find("GSE.GUI.RefreshEditorTabsHidden()", 1, true))
      assert.truthy(readSource("GSE/API/InitialOptions.lua"):find("GSEOptions.HideBugsTab = nil", 1, true))
      local enUS = readSource("GSE/Localization/ModL_enUS.lua")
      assert.truthy(enUS:find('L["Show the Bugs Tab"] = true', 1, true))
    end)

    it("gives the two places a report goes, and never calls the protected clipboard function", function()
      assert.truthy(bugs:find('"https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/issues"', 1, true))
      assert.truthy(bugs:find('"https://discord.gg/gseunited"', 1, true))
      assert.is_nil(bugs:find("CopyToClipboard", 1, true))
    end)
  end)
end)
