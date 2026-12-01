local _, ns = ...
ns.deferred = ns.deferred or {}

-- The Editor's Bugs page (Larry, 2026-11-30): the errors BugGrabber has caught
-- that are GSE's, each as a bug report laid out as the issue template is
-- (.github/ISSUE_TEMPLATE/bug_report.md) with everything the game can tell
-- already filled in, ready to copy into a new issue.
--
-- BugGrabber is the store: BugSack only shows what BugGrabber holds. Nothing
-- is caught here, so without BugGrabber the page says so and lists nothing.
local function setup()
local GSE = ns.GSE
local UI = GSE.UI
local L = GSE.L

local ISSUES_URL = "https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/issues"
local DISCORD_URL = "https://discord.gg/gseunited"

-- BUGS LOGIC BEGIN: plain Lua, lifted and run by spec/bugspage_spec.lua.

-- The AddOn folders that are GSE's own.
local GSE_MODULES = {
    GSE = true, GSE_GUI = true, GSE_Utils = true, GSE_Options = true,
    GSE_LDB = true, GSE_Help = true, GSE_QoL = true, GSE_Actionbar = true,
}
-- Locals can run to many screens; this much of them goes in a report.
local LOCALS_LIMIT = 4000

-- Whether a piece of error text names GSE: a file in one of its folders, or
-- GSE as the AddOn a protected action was blocked for. A file under GSE's
-- Lib folder does not count: the Ace libraries are shared, and whichever copy
-- loaded first runs every addon's callbacks, so another addon's error passes
-- through it.
local function namesGSE(text)
    if type(text) ~= "string" then return false end
    local blocked = text:match("AddOn '([%w_]+)'")
    if blocked and GSE_MODULES[blocked] then return true end
    local from = 1
    while true do
        local s, e, folder = text:find("[\\/]([%w_]+)%f[\\/]", from)
        if not s then return false end
        if GSE_MODULES[folder] and not text:find("^[\\/]Lib[\\/]", e + 1) then return true end
        from = e + 1
    end
end

--- The errors in BugGrabber's list (db) that are GSE's, newest first.
function GSE.GUI.GSEErrors(db)
    local found = {}
    if type(db) ~= "table" then return found end
    -- BugGrabber adds to the end of its list.
    for i = #db, 1, -1 do
        local err = db[i]
        if type(err) == "table" and type(err.message) == "string"
            and (namesGSE(err.message) or namesGSE(err.stack)) then
            found[#found + 1] = err
        end
    end
    return found
end

-- Colour codes out: a report is pasted as plain text.
local function plain(text)
    if type(text) ~= "string" then return nil end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    text = text:gsub("%s+$", "")
    if text == "" then return nil end
    return text
end

--- One line for an error in the page's list: how often, when, and its
--- message's first line without the path in front of the file.
function GSE.GUI.BugListLine(err)
    local message = plain(err.message) or "?"
    message = message:match("^[^\n]*") or message
    message = message:gsub("^.-[\\/]([^\\/]+%.lua:%d+:)", "%1")
    local when = type(err.time) == "number" and date("%m-%d %H:%M", err.time) or ""
    return string.format("%dx  %s  %s", tonumber(err.counter) or 1, when, message)
end

--- The bug report for one error, laid out as the issue template is. info is
--- what the game told: os, game, gse, session (this session's number) and
--- context (a list of further lines). The parts only the player knows are
--- left as prompts.
function GSE.GUI.BugReportText(err, info)
    info = info or {}
    local lines = {}
    local function add(text) lines[#lines + 1] = text end
    local count = tonumber(err.counter) or 1

    add("**Describe the bug:**")
    add("(What went wrong, in a sentence or two.)")
    add("")
    add("**To reproduce:**")
    add("1. ")
    add("")
    add("**The error:**")
    add("```")
    add((count > 1 and (count .. "x ") or "") .. (plain(err.message) or "?"))
    local stack = plain(err.stack)
    if stack then add(stack) end
    local locals = plain(err.locals)
    if locals then
        add("")
        add("Locals:")
        if #locals > LOCALS_LIMIT then locals = locals:sub(1, LOCALS_LIMIT) .. "\n(cut here)" end
        add(locals)
    end
    add("```")
    add("")
    add("**Screenshots:**")
    add("")
    add("**Expected behavior:**")
    add("")
    add("**GSE.lua file:**")
    add("(Attach WTF\\Account\\YourAccountName\\SavedVariables\\GSE.lua, renamed GSE.lua.txt, "
        .. "or paste the export string of the sequence involved.)")
    add("")
    add("**Desktop:**")
    add(" - OS: " .. (info.os or "?"))
    add(" - Game Version: " .. (info.game or "?"))
    add("")
    add("**GSE Version:**")
    add(" - Version: " .. (info.gse or "?"))
    add(" - Downloaded From: ")
    add("")
    add("**Additional context:**")
    local seen = " - Seen " .. count .. (count == 1 and " time" or " times")
    if type(err.time) == "number" then seen = seen .. ", last " .. date("%Y-%m-%d %H:%M", err.time) end
    if info.session ~= nil and err.session ~= nil then
        seen = seen .. (err.session == info.session and ", this session" or ", in an earlier session")
    end
    add(seen)
    for _, line in ipairs(info.context or {}) do add(" - " .. line) end
    return table.concat(lines, "\n")
end

-- BUGS LOGIC END

-- An AddOn's version when it is loaded, else nil.
local function loadedVersion(name)
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or _G.IsAddOnLoaded
    if not (isLoaded and isLoaded(name)) then return nil end
    local metadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or _G.GetAddOnMetadata
    local version = metadata and metadata(name, "Version")
    return (type(version) == "string" and version ~= "") and version or ""
end

-- The bar addons GSE works with: which is loaded says which code ran.
local BAR_ADDONS = {
    "Bartender4", "Dominos", "ElvUI", "NDui", "ConsolePort", "ButtonForge",
    "EllesmereUI", "DaylightUI", "Masque",
}
local MODULE_ORDER = { "GSE_GUI", "GSE_Utils", "GSE_Options", "GSE_LDB", "GSE_Help", "GSE_QoL", "GSE_Actionbar" }

local function gameName()
    if GSE.IsForever then return "WoW Forever" end
    local names = {
        WOW_PROJECT_MAINLINE = "Retail",
        WOW_PROJECT_CLASSIC = "Classic Era",
        WOW_PROJECT_BURNING_CRUSADE_CLASSIC = "Burning Crusade Classic",
        WOW_PROJECT_WRATH_CLASSIC = "Wrath Classic",
        WOW_PROJECT_CATACLYSM_CLASSIC = "Cataclysm Classic",
        WOW_PROJECT_MISTS_CLASSIC = "Mists of Pandaria Classic",
    }
    for global, name in pairs(names) do
        if _G[global] ~= nil and _G[global] == _G.WOW_PROJECT_ID then return name end
    end
    return "WoW"
end

-- What the game can tell for a report. The OS's own version, and where GSE
-- was downloaded from, it cannot.
local function collectInfo()
    local info = { context = {} }
    local os = (IsWindowsClient and IsWindowsClient() and "Windows")
        or (IsMacClient and IsMacClient() and "macOS")
        or (_G.IsLinuxClient and _G.IsLinuxClient() and "Linux") or "?"
    if _G.Is64BitClient and _G.Is64BitClient() then os = os .. " 64bit" end
    info.os = os .. " (its version is not readable in game)"

    local version, build, _, interface = GetBuildInfo()
    info.game = string.format("%s %s (build %s, interface %s)", gameName(), tostring(version), tostring(build),
        tostring(interface))

    local gse = tostring(GSE.VersionString or "?")
    if gse:find("@", 1, true) or gse:find("development", 1, true) then gse = gse .. " (development copy)" end
    info.gse = gse

    local grabber = _G.BugGrabber
    if grabber and grabber.GetSessionId then info.session = grabber:GetSessionId() end

    local context = info.context
    local _, class = UnitClass("player")
    context[#context + 1] = string.format("Character: %s level %s", tostring(class), tostring(UnitLevel("player")))
    context[#context + 1] = "Locale: " .. tostring(GetLocale())
    if GSE.GetEffectiveSkinMode then context[#context + 1] = "GSE look: " .. tostring(GSE.GetEffectiveSkinMode()) end
    local modules = {}
    for _, name in ipairs(MODULE_ORDER) do
        if loadedVersion(name) then modules[#modules + 1] = name end
    end
    context[#context + 1] = "GSE modules loaded: " .. (#modules > 0 and table.concat(modules, ", ") or "none")
    local bars = {}
    for _, name in ipairs(BAR_ADDONS) do
        local barVersion = loadedVersion(name)
        if barVersion then bars[#bars + 1] = barVersion ~= "" and (name .. " " .. barVersion) or name end
    end
    context[#context + 1] = "Bar addons loaded: " .. (#bars > 0 and table.concat(bars, ", ") or "none of those GSE knows")
    local grabberVersion = loadedVersion("!BugGrabber")
    if grabberVersion then context[#context + 1] = "Caught by BugGrabber " .. grabberVersion end
    return info
end

-- A link to copy: its name above a box holding it, all of it selected when
-- the box is clicked, and put back if it is typed over.
local function linkBox(labelText, url)
    local box = UI:Create("EditBox")
    box:SetLabel(labelText)
    box:SetText(url)
    box:DisableButton(true)
    box:SetRelativeWidth(0.5)
    local edit = box.editbox or box.editBox
    if edit then
        edit:SetScript("OnEditFocusGained", function(self) self:HighlightText(0, -1) end)
        edit:SetScript("OnTextChanged", function(self, userInput)
            if userInput then
                self:SetText(url)
                self:HighlightText(0, -1)
            end
        end)
    end
    return box
end

-- A Label is 20 tall on one line. The list is as tall as its rows, and
-- scrolls past six: the room it does not need is the report's.
local LIST_ROW_HEIGHT = 20
local LIST_MAX_ROWS = 6
local function listHeight(count)
    return math.min(count, LIST_MAX_ROWS) * (LIST_ROW_HEIGHT + 2) + 14
end
-- Under the list: the report's label, the buttons' row, the links' row and
-- the gaps between them all.
local PAGE_CHROME = 150

-- The report's lines: what the pane has left under the list.
local function reportLines(room, count)
    return math.max(6, math.floor(((room or 0) - listHeight(count) - PAGE_CHROME) / 16))
end

-- The pages that are up, each with what draws it again.
local openPages = {}
local resetWatched

-- BugSack's wipe goes through BugGrabber:Reset, as any other wipe of the
-- list does, and that tells nobody: the pages that are up are drawn again
-- after it, with what is left (Larry, 2026-12-01).
local function watchReset()
    local grabber = _G.BugGrabber
    if resetWatched or not (grabber and type(grabber.Reset) == "function") then return end
    resetWatched = true
    hooksecurefunc(grabber, "Reset", function()
        -- Not from inside the wipe: it may be a click on one of the pages.
        C_Timer.After(0, function()
            for _, draw in pairs(openPages) do draw() end
        end)
    end)
end

--- The Bugs page, in the Editor's pane. room: the height the pane has.
--- Returns the page's fit: called with the pane's new height when the
--- Editor is resized, it sizes the report to it. What is typed in the
--- report stays.
function GSE.GUI.DrawBugsPage(container, room)
    local outer = UI:Create("SimpleGroup")
    outer:SetFullWidth(true)
    outer:SetFullHeight(true)
    outer:SetLayout("List")
    if outer.SetListPadding then outer:SetListPadding(12, 10, 12, 10) end
    if outer.SetListGap then outer:SetListGap(6) end
    container:AddChild(outer)

    -- The report box and how many errors are listed, as last drawn.
    local report, listed

    local function redraw()
        outer:ReleaseChildren()
        report, listed = nil, 0

        local heading = UI:Create("Label")
        heading:SetFullWidth(true)
        outer:AddChild(heading)

        local grabber = _G.BugGrabber
        local errors = {}
        if not (grabber and grabber.GetDB) then
            heading:SetText(L["GSE lists here the errors of its own that BugSack catches. BugSack (with BugGrabber) is not loaded: install or enable it, then reload."])
        else
            errors = GSE.GUI.GSEErrors(grabber:GetDB())
            heading:SetText(#errors == 0 and L["BugSack has caught no GSE errors. Nothing to report."]
                or string.format(L["%d GSE errors caught by BugSack, newest first. Pick one for its report."], #errors))
        end

        local hint
        local selected = 1
        local rows = {}
        local info

        local function showReport()
            for index, row in ipairs(rows) do
                if index == selected then row:SetColor(1, 0.82, 0) else row:SetColor(0.85, 0.85, 0.85) end
            end
            if report and errors[selected] then
                info = info or collectInfo()
                report:SetText(GSE.GUI.BugReportText(errors[selected], info))
            end
            if hint then hint:SetText(L["Select All, then press Ctrl+C to copy."]) end
        end

        if #errors > 0 then
            local listBox = UI:Create("SimpleGroup")
            listBox:SetFullWidth(true)
            listBox:SetHeight(listHeight(#errors))
            listBox:SetLayout("Fill")
            outer:AddChild(listBox)
            local list = UI:Create("ScrollFrame")
            list:SetLayout("List")
            if list.SetListGap then list:SetListGap(2) end
            list:SetFullWidth(true)
            listBox:AddChild(list)
            for index, err in ipairs(errors) do
                local row = UI:Create("InteractiveLabel")
                row:SetFullWidth(true)
                local text = row.label or row.text
                -- One line each: the whole message is in the report.
                if text and text.SetWordWrap then text:SetWordWrap(false) end
                row:SetText(GSE.GUI.BugListLine(err))
                row:SetCallback("OnClick", function()
                    selected = index
                    showReport()
                end)
                list:AddChild(row)
                rows[index] = row
            end

            report = UI:Create("MultiLineEditBox")
            report:SetLabel(L["Bug report: fill in what only you know, then copy it into a new issue"])
            listed = #errors
            report:SetNumLines(reportLines(room, listed))
            report:DisableButton(true)
            report:SetFullWidth(true)
            outer:AddChild(report)
        end

        local buttons = UI:Create("SimpleGroup")
        buttons:SetLayout("Flow")
        buttons:SetFullWidth(true)
        if buttons.SetFlowVAlign then buttons:SetFlowVAlign("CENTER") end
        outer:AddChild(buttons)
        if report then
            local selectAll = UI:Create("Button")
            selectAll:SetText(L["Select All"])
            selectAll:SetWidth(120)
            selectAll:SetCallback("OnClick", function()
                local edit = report.editBox or report.editbox
                if not edit then return end
                edit:SetFocus()
                if edit.SetCursorPosition then edit:SetCursorPosition(0) end
                edit:HighlightText(0, -1)
                if hint then hint:SetText("|cFF00FF00" .. L["Text selected. Press Ctrl+C to Copy"] .. "|r") end
            end)
            buttons:AddChild(selectAll)
        end
        local refresh = UI:Create("Button")
        refresh:SetText(L["Refresh"])
        refresh:SetWidth(100)
        refresh:SetCallback("OnClick", function()
            -- Not from inside the click: the button is one of what goes.
            C_Timer.After(0, function() if outer.parent then redraw() end end)
        end)
        buttons:AddChild(refresh)
        if report then
            hint = UI:Create("Label")
            hint:SetWidth(320)
            buttons:AddChild(hint)
        end

        -- Where a report goes, and where to ask.
        local links = UI:Create("SimpleGroup")
        links:SetLayout("Flow")
        links:SetFullWidth(true)
        outer:AddChild(links)
        links:AddChild(linkBox(L["GSE's issues on GitHub (a new report goes here)"], ISSUES_URL))
        links:AddChild(linkBox(L["GSE United Discord (help)"], DISCORD_URL))

        showReport()
    end
    redraw()

    -- Up until its group is let go, which is when the page leaves the pane.
    watchReset()
    openPages[outer] = redraw
    outer:SetCallback("OnRelease", function() openPages[outer] = nil end)

    return function(newRoom)
        room = newRoom
        -- Gone with its page: nothing to fit.
        if not (outer.parent and report) then return end
        report:SetNumLines(reportLines(room, listed))
        if container.DoLayout then container:DoLayout() end
    end
end

end
table.insert(ns.deferred, setup)
