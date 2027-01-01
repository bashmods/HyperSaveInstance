local main_ref, lib_ref, apps_ref, settings_ref, explorer_ref, scriptviewer_ref, env_ref, service_ref, plr_ref

local plugin_data = {
	name = "BashTools",
	FriendlyName = "Bash Tools",
}

local function initDeps(data)
	main_ref = data.Main
	lib_ref = data.Lib
	apps_ref = data.Apps
	settings_ref = data.Settings
	env_ref = data.env
	service_ref = data.service
	plr_ref = data.plr
end

local function initAfterMain(t)
	explorer_ref = t.Explorer
	scriptviewer_ref = t.ScriptViewer
end

local C = {
	bg = Color3.fromRGB(12, 8, 8),
	panel = Color3.fromRGB(20, 10, 10),
	panel2 = Color3.fromRGB(30, 12, 12),
	accent = Color3.fromRGB(190, 25, 25),
	accent2 = Color3.fromRGB(120, 18, 18),
	text = Color3.fromRGB(255, 235, 235),
	muted = Color3.fromRGB(185, 125, 125),
	good = Color3.fromRGB(255, 160, 120),
	bad = Color3.fromRGB(255, 70, 70),
}

local function pathOf(obj)
	if not obj then return "?" end
	local ok, full = pcall(function() return obj:GetFullName() end)
	return ok and full or tostring(obj)
end

local function sanitize(name)
	return (tostring(name):gsub("[^%w_%-%.]", "_"):sub(1, 110))
end

local function joinList(list, sep, limit)
	local parts = {}
	for i = 1, math.min(#list, limit or #list) do
		parts[i] = tostring(list[i])
	end
	return table.concat(parts, sep)
end

local function collectScripts()
	local seen, out = {}, {}
	local function add(inst)
		if typeof(inst) == "Instance" and inst:IsA("LuaSourceContainer") and not seen[inst] then
			seen[inst] = true
			out[#out + 1] = inst
		end
	end
	local ok, desc = pcall(function() return game:GetDescendants() end)
	if ok and type(desc) == "table" then
		for _, inst in desc do add(inst) end
	end
	local nilf = getnilinstances or get_nil_instances
	if nilf then
		local okN, nils = pcall(nilf)
		if okN and type(nils) == "table" then
			for _, inst in nils do add(inst) end
		end
	end
	if getloadedmodules then
		local okM, mods = pcall(getloadedmodules)
		if okM and type(mods) == "table" then
			for _, inst in mods do add(inst) end
		end
	end
	return out
end

local function extractStrings(bc)
	local out, seen, buf = {}, {}, {}
	if type(bc) ~= "string" then return out end
	local function flush()
		if #buf >= 4 then
			local s = table.concat(buf)
			if not seen[s] then
				seen[s] = true
				out[#out + 1] = s
			end
		end
		buf = {}
	end
	for i = 1, #bc do
		local b = string.byte(bc, i)
		if b >= 32 and b <= 126 then
			buf[#buf + 1] = string.char(b)
		else
			flush()
			if #out >= 50 then break end
		end
	end
	flush()
	return out
end

local function inferPurpose(name)
	local s = string.lower(tostring(name or ""))
	local rules = {
		{ "Combat", { "weapon", "sword", "gun", "combat", "attack", "damage", "hitbox", "ability" } },
		{ "Economy", { "shop", "store", "buy", "cash", "coin", "gem", "currency", "market" } },
		{ "Data", { "data", "save", "profile", "datastore", "inventory", "load" } },
		{ "UI", { "gui", "ui", "hud", "menu", "frame", "button", "screen" } },
		{ "Remotes", { "remote", "network", "server", "client", "event", "rpc" } },
		{ "Player", { "player", "character", "humanoid", "avatar", "team" } },
		{ "Pets", { "pet", "unit", "npc", "enemy", "boss", "spawner" } },
		{ "Progression", { "quest", "mission", "level", "xp", "rebirth", "prestige" } },
		{ "World", { "map", "world", "zone", "teleport", "door", "portal" } },
		{ "Security", { "admin", "ban", "kick", "anti", "detect", "secure", "auth" } },
		{ "Audio/VFX", { "sound", "music", "audio", "animation", "effect", "vfx", "camera", "tween" } },
		{ "Config", { "config", "settings", "util", "helper", "library", "module" } },
	}
	for _, r in rules do
		for _, kw in r[2] do
			if s:find(kw, 1, true) then return r[1] end
		end
	end
	return "General"
end

local function base64Encode(data)
	local b = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	local out = {}
	for i = 1, #data, 3 do
		local a, b1, c = string.byte(data, i, i + 2)
		local n = (a or 0) * 65536 + (b1 or 0) * 256 + (c or 0)
		local x1 = math.floor(n / 262144) % 64
		local x2 = math.floor(n / 4096) % 64
		local x3 = math.floor(n / 64) % 64
		local x4 = n % 64
		out[#out + 1] = b:sub(x1 + 1, x1 + 1)
			.. b:sub(x2 + 1, x2 + 1)
			.. (b1 and b:sub(x3 + 1, x3 + 1) or "=")
			.. (c and b:sub(x4 + 1, x4 + 1) or "=")
	end
	return table.concat(out)
end

local function hashString(s)
	local h = 2166136261
	for i = 1, #s do
		h = bit32 and bit32.bxor(h, string.byte(s, i)) or (h + string.byte(s, i)) % 4294967296
		h = (h * 16777619) % 4294967296
	end
	return string.format("%08x", h)
end

local cachePath = "hyper_cache/bashdex_script_cache.json"
local scriptCache
local function loadCache()
	if scriptCache then return scriptCache end
	scriptCache = {}
	if readfile and isfile and isfile(cachePath) then
		local ok, raw = pcall(readfile, cachePath)
		if ok and type(raw) == "string" and raw ~= "" then
			local okD, data = pcall(function() return service_ref.HttpService:JSONDecode(raw) end)
			if okD and type(data) == "table" then scriptCache = data end
		end
	end
	return scriptCache
end
local function saveCache()
	if not (writefile and scriptCache) then return end
	pcall(function()
		local ok, js = pcall(function() return service_ref.HttpService:JSONEncode(scriptCache) end)
		if ok then
			if makefolder and isfolder and not isfolder("hyper_cache") then makefolder("hyper_cache") end
			writefile(cachePath, js)
		end
	end)
end
local function bytecodeHash(scr)
	if env_ref.getscriptbytecode then
		local ok, bc = pcall(env_ref.getscriptbytecode, scr)
		if ok and type(bc) == "string" and bc ~= "" then return hashString(bc) end
	end
	return nil
end

local function remoteDecompile(scr)
	if not (env_ref.request and env_ref.getscriptbytecode) then return nil end
	local ok, bc = pcall(env_ref.getscriptbytecode, scr)
	if not ok or type(bc) ~= "string" or bc == "" then return nil end
	local enc
	if base64encode then
		local okE, e = pcall(base64encode, bc)
		if okE and type(e) == "string" then enc = e end
	end
	enc = enc or base64Encode(bc)
	local hs = service_ref.HttpService
	local okReq, res = pcall(env_ref.request, {
		Url = "https://api.lua.expert/v1/decompile",
		Method = "POST",
		Headers = { ["content-type"] = "application/json" },
		Body = hs:JSONEncode({ script = enc }),
	})
	if okReq and type(res) == "table" then
		local status = res.StatusCode or res.status
		local body = res.Body or res.body
		if status == 200 and type(body) == "string" and #body > 0 and not body:match("^%s*<") then
			return body
		end
	end
	return nil
end

local function decompileAny(scr, useRemote)
	local cache = loadCache()
	local key = pathOf(scr)
	local bHash = bytecodeHash(scr)
	local cached = cache[key]
	if cached and type(cached.source) == "string" and cached.source ~= "" and (not bHash or cached.hash == bHash) then
		return cached.source
	end
	local src
	if env_ref.decompile then
		local ok, result = pcall(env_ref.decompile, scr)
		if ok and type(result) == "string" and result ~= "" then src = result end
	end
	local failed = not src or src:find("^%-%- Failed") ~= nil or src:find("^%-%- Unable") ~= nil or src:find("^%-%- Your Executor") ~= nil
	if failed and useRemote then
		local okR, rem = pcall(remoteDecompile, scr)
		if okR and type(rem) == "string" and rem ~= "" then
			src = rem
			failed = false
		end
	end
	if src and not failed then
		cache[key] = { hash = bHash, source = src, bytes = #src, time = os.time() }
	end
	return src
end

local function hooksRegistry()
	if not getgenv then return {} end
	local g = getgenv()
	if type(g.BashDexHooks) ~= "table" then g.BashDexHooks = {} end
	return g.BashDexHooks
end

if getgenv and not getgenv().BashDexRegisterHook then
	getgenv().BashDexRegisterHook = function(name, description, enableFn, disableFn)
		local hooks = hooksRegistry()
		hooks[#hooks + 1] = {
			name = name,
			description = description or "",
			enabled = disableFn == nil,
			enable = enableFn,
			disable = disableFn,
		}
		return #hooks
	end
end

local function triggerHyperSave(extra)
	local fn
	if getgenv then
		local g = getgenv()
		fn = g.hypersaveinstance or g.saveinstance or g.BashDexSaveInstance
	end
	fn = fn or env_ref.saveinstance
	if type(fn) ~= "function" then return false, "HyperSaveInstance loader not available" end
	local opts = {
		mode = "all",
		AllInOne = true,
		Decompile = true,
		SaveBytecode = true,
		SaveBytecodeFiles = true,
		NilInstances = true,
		SaveAssets = true,
		RuntimeCapture = true,
		RuntimePropertyDiff = true,
		ServerRecovery = true,
		FreeModelLookup = true,
		SaveLoadedModules = true,
		SaveHiddenServices = true,
		RequestStreamingRegions = true,
		RemoteSchemaCapture = true,
		InspectClosures = true,
		ExportProject = true,
		ScriptGraph = true,
		Verify = true,
		Checkpoint = true,
		RemoteDecompile = true,
		RecoverScriptsFromAssets = true,
		ReadMe = true,
	}
	if type(extra) == "table" then
		for k, v in pairs(extra) do opts[k] = v end
	end
	local filename = "HyperSave_" .. tostring(game.PlaceId) .. "_" .. os.date("%Y-%m-%d_%H-%M-%S")
	local ok, err = pcall(fn, game, filename, opts)
	return ok, err
end

local function main()
	local tools = {}
	tools.PluginData = plugin_data

	local window, content, statusText
	local tabFrames = {}
	local activeTab

	local function makeButton(parent, text, pos, size, cb)
		local btn = Instance.new("TextButton")
		btn.BackgroundColor3 = C.accent2
		btn.BorderColor3 = C.accent
		btn.BorderSizePixel = 1
		btn.TextColor3 = C.text
		btn.Font = Enum.Font.SourceSansSemibold
		btn.TextSize = 12
		btn.Text = text
		btn.AutoButtonColor = false
		btn.Position = pos
		btn.Size = size
		btn.Parent = parent
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 3)
		btn.MouseEnter:Connect(function() btn.BackgroundColor3 = C.accent end)
		btn.MouseLeave:Connect(function() btn.BackgroundColor3 = C.accent2 end)
		btn.MouseButton1Click:Connect(function()
			local ok, err = pcall(cb)
			if not ok then warn("BashTools: " .. tostring(err)) end
		end)
		return btn
	end

	local function makeLabel(parent, text, pos, size)
		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.TextColor3 = C.muted
		lbl.Font = Enum.Font.SourceSans
		lbl.TextSize = 13
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextTruncate = Enum.TextTruncate.AtEnd
		lbl.Position = pos
		lbl.Size = size
		lbl.Text = text
		lbl.Parent = parent
		return lbl
	end

	local function makeInput(parent, placeholder, pos, size)
		local box = Instance.new("TextBox")
		box.BackgroundColor3 = C.panel
		box.BorderColor3 = C.accent2
		box.BorderSizePixel = 1
		box.PlaceholderColor3 = C.muted
		box.TextColor3 = C.text
		box.Font = Enum.Font.Code
		box.TextSize = 13
		box.ClearTextOnFocus = false
		box.PlaceholderText = placeholder
		box.Text = ""
		box.Position = pos
		box.Size = size
		box.Parent = parent
		return box
	end

	local function makeScroll(parent, pos, size)
		local sf = Instance.new("ScrollingFrame")
		sf.BackgroundColor3 = C.bg
		sf.BorderSizePixel = 0
		sf.Position = pos
		sf.Size = size
		sf.CanvasSize = UDim2.new(0, 0, 0, 0)
		sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
		sf.ScrollBarThickness = 8
		sf.ScrollBarImageColor3 = C.accent
		sf.Parent = parent
		local layout = Instance.new("UIListLayout", sf)
		layout.Padding = UDim.new(0, 2)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		return sf
	end

	local function clearScroll(sf)
		for _, c in ipairs(sf:GetChildren()) do
			if c:IsA("TextButton") or c:IsA("Frame") then c:Destroy() end
		end
	end

	local function addRow(parent, text, scr, color)
		local row = Instance.new("TextButton")
		row.BackgroundColor3 = C.panel
		row.BorderSizePixel = 0
		row.AutoButtonColor = false
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.Font = Enum.Font.Code
		row.TextSize = 12
		row.TextColor3 = color or C.text
		row.Text = " " .. tostring(text)
		row.TextTruncate = Enum.TextTruncate.AtEnd
		row.Size = UDim2.new(1, -8, 0, 24)
		row.Parent = parent
		row.MouseEnter:Connect(function() row.BackgroundColor3 = C.panel2 end)
		row.MouseLeave:Connect(function() row.BackgroundColor3 = C.panel end)
		row.MouseButton1Click:Connect(function()
			if scr and scriptviewer_ref and typeof(scr) == "Instance" then
				pcall(function() scriptviewer_ref.ViewScript(scr) end)
			end
		end)
		row.MouseButton2Click:Connect(function()
			if setclipboard then
				local textToCopy = scr and typeof(scr) == "Instance" and pathOf(scr) or row.Text
				pcall(setclipboard, textToCopy)
			end
		end)
		return row
	end

	local function showTab(name)
		activeTab = name
		for key, frame in pairs(tabFrames) do
			frame.Visible = (key == name)
		end
	end

	tools.Init = function()
		window = lib_ref.Window.new()
		window:SetTitle("Bash Tools")
		window:Resize(820, 520)
		tools.Window = window
		content = window.GuiElems.Content

		local toolbar = Instance.new("Frame")
		toolbar.BackgroundColor3 = Color3.fromRGB(24, 10, 10)
		toolbar.BorderSizePixel = 0
		toolbar.Size = UDim2.new(1, 0, 0, 46)
		toolbar.Parent = content

		local tabNames = { "Search", "Decompile", "AI Fix", "Graph", "Results", "Diff", "Memory", "Caps", "Hooks", "Players" }
		for i, name in ipairs(tabNames) do
			tabFrames[name] = Instance.new("Frame")
			tabFrames[name].BackgroundTransparency = 1
			tabFrames[name].Size = UDim2.new(1, 0, 1, -46)
			tabFrames[name].Position = UDim2.new(0, 0, 0, 46)
			tabFrames[name].Visible = false
			tabFrames[name].Parent = content
			makeButton(toolbar, name, UDim2.new(0, 2 + (i - 1) * 64, 0, 3), UDim2.new(0, 62, 0, 18), function()
				showTab(name)
			end)
		end

		makeButton(toolbar, "Save All (All-In-One)", UDim2.new(0, 4, 0, 24), UDim2.new(0, 150, 0, 18), function()
			statusText.Text = "Saving with HyperSaveInstance..."
			task.spawn(function()
				local ok, err = triggerHyperSave()
				statusText.Text = ok and "HyperSaveInstance save started/finished" or ("Save failed: " .. tostring(err))
			end)
		end)

		local function runFullInvestigation()
			statusText.Text = "Full 1:1 investigation: starting save + security scan..."
			task.spawn(function()
				local ok, err = triggerHyperSave({ AIFixMode = true })
				if not ok then
					statusText.Text = "Full investigation save failed: " .. tostring(err)
					return
				end
				local patterns = {
					{ "Remotes", { "FireServer", "InvokeServer", "RemoteEvent", "RemoteFunction" } },
					{ "DataStore", { "DataStoreService", "GetDataStore", "SetAsync", "UpdateAsync" } },
					{ "HttpService", { "HttpService", "HttpGet", "HttpPost", "GetAsync", "PostAsync" } },
					{ "DynamicExec", { "loadstring", "getfenv", "setfenv", "require" } },
					{ "Obfuscation", { "string.char", "debug.", "coroutine.wrap", "bit32" } },
					{ "Admin", { "admin", "ban", "kick", "anti", "detect", "whitelist" } },
					{ "Assets", { "rbxassetid://" } },
					{ "Prompts", { "ProximityPrompt", "ClickDetector", "TouchTransmitter" } },
				}
				local scripts = collectScripts()
				local matches = {}
				local seenCounts = {}
				for i, scr in ipairs(scripts) do
					local src = decompileAny(scr, false)
					if type(src) == "string" then
						for _, p in patterns do
							for _, kw in p[2] do
								if string.find(src, kw, 1, true) then
									seenCounts[p[1]] = (seenCounts[p[1]] or 0) + 1
									if #matches < 400 then
										matches[#matches + 1] = { script = pathOf(scr), category = p[1], keyword = kw, purpose = inferPurpose(scr.Name) }
									end
								end
							end
						end
					end
					if i % 10 == 0 then task.wait() end
				end
				local report = {
					generatedAt = os.time(),
					placeId = game.PlaceId,
					scriptCount = #scripts,
					categoryCounts = seenCounts,
					matches = matches,
				}
				if writefile and service_ref then
					pcall(function()
						if makefolder and isfolder and not isfolder("bashdex") then makefolder("bashdex") end
						local okJ, js = pcall(function() return service_ref.HttpService:JSONEncode(report) end)
						if okJ then writefile("bashdex/investigation_report.json", js) end
					end)
				end
				statusText.Text = "Full investigation complete: " .. #scripts .. " scripts scanned, " .. #matches .. " matches -> bashdex/investigation_report.json"
			end)
		end
		makeButton(toolbar, "Full 1:1 Investigation", UDim2.new(0, 160, 0, 24), UDim2.new(0, 170, 0, 18), runFullInvestigation)
		makeButton(toolbar, "Load Results", UDim2.new(0, 336, 0, 24), UDim2.new(0, 100, 0, 18), function()
			showTab("Results")
		end)

		statusText = Instance.new("TextLabel")
		statusText.BackgroundTransparency = 1
		statusText.TextColor3 = C.muted
		statusText.Font = Enum.Font.Code
		statusText.TextSize = 12
		statusText.TextXAlignment = Enum.TextXAlignment.Left
		statusText.Position = UDim2.new(0, 0, 1, -18)
		statusText.Size = UDim2.new(1, -8, 0, 18)
		statusText.Text = "Ready"
		statusText.Parent = content

		-- Search tab
		do
			local tab = tabFrames.Search
			local box = makeInput(tab, "Search all scripts (click = open, right-click = copy path)", UDim2.new(0, 4, 0, 4), UDim2.new(1, -94, 0, 22))
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 52), UDim2.new(1, -8, 1, -54))
			local searching = false

			local function runSearch()
				if searching then return end
				local kw = string.lower(box.Text)
				if #kw < 2 then statusText.Text = "Enter at least 2 characters" return end
				searching = true
				clearScroll(results)
				task.spawn(function()
					local scripts = collectScripts()
					local hits = 0
					for i, scr in ipairs(scripts) do
						if hits >= 300 then break end
						local src = decompileAny(scr, false)
						if type(src) == "string" then
							local lower = string.lower(src)
							local pos = string.find(lower, kw, 1, true)
							if pos then
								hits += 1
								local snip = src:sub(math.max(1, pos - 40), pos + #kw + 80):gsub("\n", " ")
								addRow(results, pathOf(scr) .. "  ::  " .. snip, scr, C.accent)
							end
						end
						if i % 8 == 0 then
							statusText.Text = "Searching... " .. i .. "/" .. #scripts .. "  hits=" .. hits
							task.wait()
						end
					end
					saveCache()
					statusText.Text = "Search complete: " .. hits .. " hit(s) / " .. #scripts .. " scripts"
					searching = false
				end)
			end

			makeButton(tab, "Search", UDim2.new(1, -86, 0, 4), UDim2.new(0, 82, 0, 22), runSearch)
			makeLabel(tab, "Presets:", UDim2.new(0, 4, 0, 29), UDim2.new(0, 54, 0, 18))
			local presets = {
				{ "Remotes", "FireServer" },
				{ "DataStore", "DataStoreService" },
				{ "Http", "HttpService" },
				{ "Exec", "loadstring" },
				{ "Obf", "string.char" },
				{ "Admin", "admin" },
				{ "Assets", "rbxassetid://" },
				{ "Prompts", "ProximityPrompt" },
			}
			for i, preset in ipairs(presets) do
				makeButton(tab, preset[1], UDim2.new(0, 58 + (i - 1) * 62, 0, 29), UDim2.new(0, 60, 0, 18), function()
					box.Text = preset[2]
					runSearch()
				end)
			end
		end

		-- Decompile queue tab
		do
			local tab = tabFrames.Decompile
			makeLabel(tab, "Decompile all scripts locally + lua.expert fallback -> bashdex/dumps", UDim2.new(0, 4, 0, 4), UDim2.new(1, -8, 0, 20))
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 54), UDim2.new(1, -8, 1, -58))
			local running = false
			makeButton(tab, "Decompile All", UDim2.new(0, 4, 0, 26), UDim2.new(0, 110, 0, 22), function()
				if running then return end
				running = true
				clearScroll(results)
				task.spawn(function()
					if makefolder and isfolder and not isfolder("bashdex/dumps") then pcall(makefolder, "bashdex") pcall(makefolder, "bashdex/dumps") end
					local scripts = collectScripts()
					local okCount, failCount, cached = 0, 0, 0
					local index = {}
					for i, scr in ipairs(scripts) do
						local key = pathOf(scr)
						local before = loadCache()[key]
						local src = decompileAny(scr, true)
						local failed = not src or src:find("^%-%- Failed") ~= nil
						if failed then
							failCount += 1
						else
							okCount += 1
							if before and before.source == src then cached += 1 end
							local file = "bashdex/dumps/" .. sanitize(key) .. ".txt"
							if writefile then pcall(writefile, file, "-- " .. key .. "\n\n" .. src) end
							index[#index + 1] = { path = key, file = file, bytes = #src, status = "ok" }
						end
						addRow(results, (failed and "[FAIL] " or "[OK] ") .. key .. "  (" .. tostring(src and #src or 0) .. " bytes)", scr, failed and C.bad or C.good)
						statusText.Text = "Decompiling " .. i .. "/" .. #scripts .. "  ok=" .. okCount .. " fail=" .. failCount .. " cached=" .. cached
						if i % 3 == 0 then task.wait() end
					end
					saveCache()
					if writefile and service_ref then
						local okJ, js = pcall(service_ref.HttpService.JSONEncode, service_ref.HttpService, { generatedAt = os.time(), scripts = index })
						if okJ then pcall(writefile, "bashdex/dumps/_index.json", js) end
					end
					statusText.Text = "Decompile complete: ok=" .. okCount .. " fail=" .. failCount .. " cached=" .. cached
					running = false
				end)
			end)
			makeButton(tab, "Clear List", UDim2.new(0, 120, 0, 26), UDim2.new(0, 90, 0, 22), function()
				clearScroll(results)
			end)
			makeButton(tab, "Clear Cache", UDim2.new(0, 216, 0, 26), UDim2.new(0, 90, 0, 22), function()
				scriptCache = {}
				saveCache()
				statusText.Text = "Script cache cleared"
			end)
		end

		-- AI Fix tab
		do
			local tab = tabFrames["AI Fix"]
			makeLabel(tab, "Failed/server scripts, inferred purpose, bytecode string clues, AI Fix save", UDim2.new(0, 4, 0, 4), UDim2.new(1, -8, 0, 20))
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 54), UDim2.new(1, -8, 1, -58))
			local scanning = false
			makeButton(tab, "Scan AI Fix", UDim2.new(0, 4, 0, 26), UDim2.new(0, 110, 0, 22), function()
				if scanning then return end
				scanning = true
				clearScroll(results)
				task.spawn(function()
					local scripts = collectScripts()
					local issues = 0
					for i, scr in ipairs(scripts) do
						local src = decompileAny(scr, false)
						local failed = not src or src:find("^%-%- Failed") ~= nil or #src < 4
						local isServer = scr.ClassName == "Script" and scr.RunContext ~= Enum.RunContext.Client
						if failed or isServer then
							issues += 1
							local purpose = inferPurpose(scr.Name)
							local clues = {}
							if env_ref.getscriptbytecode then
								local okB, bc = pcall(env_ref.getscriptbytecode, scr)
								if okB and type(bc) == "string" and bc ~= "" then
									local strs = extractStrings(bc)
									for j = 1, math.min(#strs, 6) do clues[#clues + 1] = strs[j] end
								end
							end
							local text = "[" .. (isServer and "SERVER" or "FAIL") .. "] " .. pathOf(scr) .. " | purpose=" .. purpose
							if #clues > 0 then text = text .. " | strings=" .. table.concat(clues, ", ") end
							addRow(results, text, scr, isServer and C.accent or C.bad)
						end
						if i % 8 == 0 then
							statusText.Text = "AI Fix scan " .. i .. "/" .. #scripts .. " issues=" .. issues
							task.wait()
						end
					end
					saveCache()
					statusText.Text = "AI Fix scan complete: " .. issues .. " script(s) need recovery"
					scanning = false
				end)
			end)
			makeButton(tab, "Run AI Fix Save", UDim2.new(0, 120, 0, 26), UDim2.new(0, 130, 0, 22), function()
				statusText.Text = "Starting HyperSaveInstance All-In-One + AI Fix Mode..."
				task.spawn(function()
					local ok, err = triggerHyperSave({ AIFixMode = true })
					statusText.Text = ok and "AI Fix save started/finished" or ("Save failed: " .. tostring(err))
				end)
			end)
		end

		-- Graph tab
		do
			local tab = tabFrames.Graph
			local filter = makeInput(tab, "Filter script_graph.json (path/requires/remotes)", UDim2.new(0, 4, 0, 4), UDim2.new(1, -124, 0, 22))
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 32), UDim2.new(1, -8, 1, -34))
			local graphData
			local function renderGraph()
				clearScroll(results)
				if type(graphData) ~= "table" then return end
				local kw = string.lower(filter.Text)
				local shown = 0
				for _, item in ipairs(graphData.scripts or {}) do
					local line = "[" .. tostring(item.status or "?") .. "] " .. tostring(item.path)
						.. " | req=" .. joinList(item.requires or {}, ", ", 4)
						.. " | svc=" .. joinList(item.services or {}, ", ", 4)
						.. " | rem=" .. joinList(item.remotes or {}, ", ", 4)
						.. " | child=" .. joinList(item.children or {}, ", ", 4)
					if kw == "" or string.find(string.lower(line), kw, 1, true) then
						shown += 1
						if shown <= 500 then addRow(results, line, nil, item.status == "missing" and C.bad or C.accent) end
					end
				end
				statusText.Text = "Graph: " .. shown .. " / " .. #(graphData.scripts or {}) .. " scripts"
			end
			local function loadGraph()
				if not readfile then statusText.Text = "readfile unavailable" return end
				local ok, raw = pcall(readfile, "script_graph.json")
				if not ok or type(raw) ~= "string" then
					statusText.Text = "script_graph.json not found. Run HyperSaveInstance All-In-One first."
					return
				end
				local okD, data = pcall(function() return service_ref.HttpService:JSONDecode(raw) end)
				if not okD or type(data) ~= "table" then statusText.Text = "Failed to parse script_graph.json" return end
				graphData = data
				renderGraph()
			end
			makeButton(tab, "Load Graph", UDim2.new(1, -116, 0, 4), UDim2.new(0, 112, 0, 22), loadGraph)
			filter:GetPropertyChangedSignal("Text"):Connect(renderGraph)
		end

		-- Results tab
		do
			local tab = tabFrames.Results
			local preview = Instance.new("TextBox")
			preview.BackgroundColor3 = C.bg
			preview.BorderColor3 = C.accent2
			preview.BorderSizePixel = 1
			preview.TextColor3 = C.text
			preview.Font = Enum.Font.Code
			preview.TextSize = 12
			preview.TextXAlignment = Enum.TextXAlignment.Left
			preview.TextYAlignment = Enum.TextYAlignment.Top
			preview.ClearTextOnFocus = false
			preview.MultiLine = true
			preview.TextWrapped = false
			preview.Position = UDim2.new(0, 4, 0, 54)
			preview.Size = UDim2.new(1, -8, 1, -58)
			preview.Text = "Select a saved result file above to inspect it."
			preview.Parent = tab
			local files = {
				"save_verification.json",
				"ai_summary.md",
				"runtime_capture.json",
				"script_graph.json",
				"remote_schema.json",
				"remote_spy_log.json",
				"closures.json",
				"assets_manifest.json",
				"project_manifest.json",
				"investigation_report.json",
			}
			for i, fname in ipairs(files) do
				local col = (i - 1) % 5
				local row = math.floor((i - 1) / 5)
				makeButton(tab, (fname:gsub("%.json$", ""):gsub("%.md$", "")), UDim2.new(0, 4 + col * 130, 0, 4 + row * 24), UDim2.new(0, 126, 0, 20), function()
					if not readfile then statusText.Text = "readfile unavailable" return end
					local ok, raw = pcall(readfile, fname)
					if not ok or type(raw) ~= "string" then
						preview.Text = "File not found or unreadable: " .. fname
						statusText.Text = "Missing " .. fname
						return
					end
					if #raw > 120000 then raw = raw:sub(1, 120000) .. "\n\n... truncated ..." end
					preview.Text = raw
					statusText.Text = "Loaded " .. fname .. " (" .. #raw .. " chars)"
				end)
			end
		end

		-- Diff tab
		do
			local tab = tabFrames.Diff
			local a = makeInput(tab, "File A path (JSON)", UDim2.new(0, 4, 0, 4), UDim2.new(0.5, -8, 0, 22))
			local b = makeInput(tab, "File B path (JSON)", UDim2.new(0.5, 4, 0, 4), UDim2.new(0.5, -8, 0, 22))
			a.Text = "save_verification.json"
			b.Text = "runtime_capture.json"
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 54), UDim2.new(1, -8, 1, -58))
			local function flatten(tbl, prefix, out)
				out = out or {}
				prefix = prefix or ""
				for k, v in pairs(tbl) do
					local key = prefix == "" and tostring(k) or (prefix .. "." .. tostring(k))
					if type(v) == "table" then
						if next(v) == nil then
							out[key] = "{}"
						elseif #v > 0 and #v <= 30 and type(v[1]) ~= "table" then
							out[key] = "[array:" .. #v .. "] " .. tostring(v)
						else
							flatten(v, key, out)
						end
					else
						out[key] = tostring(v)
					end
				end
				return out
			end
			makeButton(tab, "Compare JSON", UDim2.new(0, 4, 0, 28), UDim2.new(0, 120, 0, 20), function()
				if not readfile then statusText.Text = "readfile unavailable" return end
				local okA, rawA = pcall(readfile, a.Text)
				local okB, rawB = pcall(readfile, b.Text)
				clearScroll(results)
				if not okA or not okB then
					statusText.Text = "Could not read one of the files"
					return
				end
				local okDA, dataA = pcall(function() return service_ref.HttpService:JSONDecode(rawA) end)
				local okDB, dataB = pcall(function() return service_ref.HttpService:JSONDecode(rawB) end)
				if not okDA or not okDB or type(dataA) ~= "table" or type(dataB) ~= "table" then
					statusText.Text = "Both files must be valid JSON"
					return
				end
				local flatA, flatB = flatten(dataA), flatten(dataB)
				local keys, seen = {}, {}
				for k in pairs(flatA) do if not seen[k] then seen[k] = true keys[#keys + 1] = k end end
				for k in pairs(flatB) do if not seen[k] then seen[k] = true keys[#keys + 1] = k end end
				table.sort(keys)
				local added, removed, changed = 0, 0, 0
				for _, k in ipairs(keys) do
					local va, vb = flatA[k], flatB[k]
					if va == nil then
						added += 1
						addRow(results, "+ " .. k .. " = " .. tostring(vb), nil, C.good)
					elseif vb == nil then
						removed += 1
						addRow(results, "- " .. k .. " = " .. tostring(va), nil, C.bad)
					elseif va ~= vb then
						changed += 1
						addRow(results, "~ " .. k .. " : " .. tostring(va) .. " -> " .. tostring(vb), nil, C.accent)
					end
				end
				statusText.Text = "Diff complete: +" .. added .. " -" .. removed .. " ~" .. changed
			end)
		end

		-- Memory tab
		do
			local tab = tabFrames.Memory
			local reportLines = {}
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 54), UDim2.new(1, -8, 1, -58))
			makeLabel(tab, "GC / closures / nil-instance scanner", UDim2.new(0, 4, 0, 4), UDim2.new(1, -8, 0, 20))
			local function scanGC()
				clearScroll(results)
				reportLines = {}
				local gc = getgc or get_gc_objects
				if type(gc) ~= "function" then
					statusText.Text = "getgc not supported by executor"
					return
				end
				local ok, objs = pcall(gc, true)
				if not ok or type(objs) ~= "table" then ok, objs = pcall(gc) end
				if not ok or type(objs) ~= "table" then
					statusText.Text = "getgc failed"
					return
				end
				local fnCount, tabCount, threadCount, shown = 0, 0, 0, 0
				local getuv
				if type(getupvalues) == "function" then getuv = getupvalues
				elseif debug and type(debug.getupvalues) == "function" then getuv = debug.getupvalues end
				for _, obj in objs do
					local t = typeof(obj)
					if t == "function" then
						fnCount += 1
						if shown < 180 then
							local src, line
							local okInfo, packed = pcall(function()
								if debug and type(debug.info) == "function" then
									return table.pack(debug.info(obj, "sl"))
								end
								return table.pack(nil, nil)
							end)
							if okInfo and type(packed) == "table" then src = packed[1] line = packed[2] end
							local uvNames = {}
							if getuv then
								local okU, uvs = pcall(getuv, obj)
								if okU and type(uvs) == "table" then
									local n = 0
									for k, v in pairs(uvs) do
										n += 1
										if n > 8 then break end
										uvNames[#uvNames + 1] = tostring(k) .. ":" .. typeof(v)
									end
								end
							end
							local lineText = "fn " .. tostring(src or "?") .. ":" .. tostring(line or "?") .. "  upvalues=[" .. table.concat(uvNames, ", ") .. "]"
							addRow(results, lineText, nil, C.text)
							reportLines[#reportLines + 1] = lineText
							shown += 1
						end
					elseif t == "table" then tabCount += 1
					elseif t == "thread" then threadCount += 1 end
				end
				local nilCount = 0
				local nilf = getnilinstances or get_nil_instances
				if nilf then local okN, nils = pcall(nilf); if okN and type(nils) == "table" then nilCount = #nils end end
				statusText.Text = "GC objects: functions=" .. fnCount .. " tables=" .. tabCount .. " threads=" .. threadCount .. " nilInstances=" .. nilCount
				table.insert(reportLines, 1, statusText.Text)
			end
			makeButton(tab, "Scan GC", UDim2.new(0, 4, 0, 26), UDim2.new(0, 90, 0, 22), scanGC)
			makeButton(tab, "Copy Report", UDim2.new(0, 98, 0, 26), UDim2.new(0, 100, 0, 22), function()
				if setclipboard then setclipboard(table.concat(reportLines, "\n")) end
				statusText.Text = "Copied GC report"
			end)
		end

		-- Capabilities tab
		do
			local tab = tabFrames.Caps
			makeLabel(tab, "Executor / API capability panel", UDim2.new(0, 4, 0, 4), UDim2.new(1, -8, 0, 20))
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 54), UDim2.new(1, -8, 1, -58))
			local caps = {
				"getgenv", "getgc", "getreg", "getnilinstances", "getloadedmodules", "decompile",
				"getscriptbytecode", "hookmetamethod", "hookfunction", "setclipboard", "writefile",
				"readfile", "isfile", "isfolder", "makefolder", "listfiles", "delfile", "appendfile",
				"request", "http_request", "identifyexecutor", "setfflag", "gethui", "protect_gui",
				"firetouchinterest", "fireclickdetector", "fireproximityprompt", "filtergc",
				"isfunctionhooked", "getupvalues", "getconstants", "getinfo", "base64encode",
				"crypt", "loadstring", "islclosure", "checkcaller", "setthreadidentity",
				"queue_on_teleport", "getcustomasset", "getrenv", "getsenv", "getloadedmodules",
			}
			local function checkGlobal(name)
				local ok, v = pcall(function()
					local env = getfenv and getfenv(0) or _G
					return env[name]
				end)
				if ok and v ~= nil then return true end
				return rawget(_G, name) ~= nil
			end
			makeButton(tab, "Scan Capabilities", UDim2.new(0, 4, 0, 26), UDim2.new(0, 130, 0, 22), function()
				clearScroll(results)
				local have, missing = 0, 0
				for _, name in ipairs(caps) do
					local present = checkGlobal(name)
					if present then have += 1 else missing += 1 end
					addRow(results, (present and "[+] " or "[X] ") .. name, nil, present and C.good or C.bad)
				end
				statusText.Text = "Capabilities: " .. have .. " available, " .. missing .. " missing"
			end)
		end

		-- Hooks tab
		do
			local tab = tabFrames.Hooks
			makeLabel(tab, "Hook manager (uses getgenv().BashDexHooks / BashDexRegisterHook)", UDim2.new(0, 4, 0, 4), UDim2.new(1, -8, 0, 20))
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 54), UDim2.new(1, -8, 1, -58))
			local function refreshHooks()
				clearScroll(results)
				local hooks = hooksRegistry()
				if #hooks == 0 then
					addRow(results, "No hooks registered. Plugins can call getgenv().BashDexRegisterHook(...)", nil, C.muted)
				end
				for i, h in ipairs(hooks) do
					local row = Instance.new("Frame")
					row.BackgroundColor3 = C.panel
					row.BorderSizePixel = 0
					row.Size = UDim2.new(1, -8, 0, 26)
					row.Parent = results
					local lbl = Instance.new("TextLabel")
					lbl.BackgroundTransparency = 1
					lbl.TextColor3 = C.text
					lbl.Font = Enum.Font.Code
					lbl.TextSize = 12
					lbl.TextXAlignment = Enum.TextXAlignment.Left
					lbl.Position = UDim2.new(0, 4, 0, 0)
					lbl.Size = UDim2.new(1, -130, 1, 0)
					lbl.Text = tostring(h.name) .. " [" .. (h.enabled and "ON" or "OFF") .. "] - " .. tostring(h.description)
					lbl.TextTruncate = Enum.TextTruncate.AtEnd
					lbl.Parent = row
					makeButton(row, h.enabled and "Disable" or "Enable", UDim2.new(1, -126, 0, 3), UDim2.new(0, 60, 0, 20), function()
						if h.enabled then
							if h.disable then pcall(h.disable) end
							h.enabled = false
						else
							if h.enable then pcall(h.enable) end
							h.enabled = true
						end
						refreshHooks()
					end)
					makeButton(row, "Remove", UDim2.new(1, -64, 0, 3), UDim2.new(0, 60, 0, 20), function()
						table.remove(hooks, i)
						refreshHooks()
					end)
				end
				statusText.Text = "Hooks: " .. #hooks
			end
			makeButton(tab, "Refresh Hooks", UDim2.new(0, 4, 0, 26), UDim2.new(0, 110, 0, 22), refreshHooks)
			makeButton(tab, "Disable All", UDim2.new(0, 120, 0, 26), UDim2.new(0, 100, 0, 22), function()
				for _, h in ipairs(hooksRegistry()) do
					if h.enabled and h.disable then pcall(h.disable) h.enabled = false end
				end
				refreshHooks()
			end)
		end

		-- Players / World tab
		do
			local tab = tabFrames.Players
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 54), UDim2.new(1, -8, 1, -58))
			makeLabel(tab, "Players, remotes, hidden object scanner, plugin list", UDim2.new(0, 4, 0, 4), UDim2.new(1, -8, 0, 20))
			makeButton(tab, "Refresh Players", UDim2.new(0, 4, 0, 26), UDim2.new(0, 105, 0, 22), function()
				clearScroll(results)
				local lp = plr_ref or service_ref.Players.LocalPlayer
				local players = service_ref.Players:GetPlayers()
				for _, p in ipairs(players) do
					local char = p.Character
					local hrp = char and char:FindFirstChild("HumanoidRootPart")
					local hum = char and char:FindFirstChildOfClass("Humanoid")
					local row = Instance.new("Frame")
					row.BackgroundColor3 = C.panel
					row.BorderSizePixel = 0
					row.Size = UDim2.new(1, -8, 0, 26)
					row.Parent = results
					local lbl = makeLabel(row, p.Name .. " (id " .. p.UserId .. ")  team=" .. tostring(p.Team and p.Team.Name or "-") .. "  hp=" .. tostring(hum and math.floor(hum.Health) or "?") .. "  pos=" .. tostring(hrp and tostring(hrp.Position) or "?"), UDim2.new(0, 4, 0, 0), UDim2.new(1, -130, 1, 0))
					lbl.TextColor3 = C.text
					makeButton(row, "TP", UDim2.new(1, -122, 0, 3), UDim2.new(0, 50, 0, 20), function()
						local myChar = lp and lp.Character
						local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
						if myHrp and hrp then myHrp.CFrame = hrp.CFrame end
					end)
					makeButton(row, "Copy", UDim2.new(1, -68, 0, 3), UDim2.new(0, 64, 0, 20), function()
						if setclipboard then setclipboard(pathOf(p)) end
					end)
				end
				statusText.Text = "Players: " .. #players
			end)
			makeButton(tab, "Scan World", UDim2.new(0, 112, 0, 26), UDim2.new(0, 100, 0, 22), function()
				clearScroll(results)
				local counts = { RemoteEvent = 0, RemoteFunction = 0, UnreliableRemoteEvent = 0, LuaSourceContainer = 0, Script = 0, LocalScript = 0, ModuleScript = 0 }
				local remotes = {}
				local scripts = collectScripts()
				counts.LuaSourceContainer = #scripts
				for _, s in scripts do counts[s.ClassName] = (counts[s.ClassName] or 0) + 1 end
				local desc = game:GetDescendants()
				local attrCount, tagCount = 0, 0
				local cs = service_ref.CollectionService
				for _, d in ipairs(desc) do
					if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("UnreliableRemoteEvent") or d:IsA("BindableEvent") or d:IsA("BindableFunction") then
						counts[d.ClassName] = (counts[d.ClassName] or 0) + 1
						remotes[#remotes + 1] = d
					end
					local okA, attrs = pcall(function() return d:GetAttributes() end)
					if okA and type(attrs) == "table" and next(attrs) then attrCount += 1 end
					if cs then
						local okT, tags = pcall(cs.GetTags, cs, d)
						if okT and type(tags) == "table" and #tags > 0 then tagCount += 1 end
					end
				end
				local summary = string.format("Scripts=%d (S=%d L=%d M=%d) Remotes=%d Attributes=%d Tagged=%d", counts.LuaSourceContainer, counts.Script or 0, counts.LocalScript or 0, counts.ModuleScript or 0, #remotes, attrCount, tagCount)
				addRow(results, summary, nil, C.good)
				for _, r in ipairs(remotes) do
					addRow(results, "[" .. r.ClassName .. "] " .. pathOf(r), r, C.accent)
				end
				statusText.Text = summary
			end)
			makeButton(tab, "List Plugins", UDim2.new(0, 216, 0, 26), UDim2.new(0, 100, 0, 22), function()
				clearScroll(results)
				if listfiles then
					local files = listfiles("bashdex/plugins") or {}
					for _, f in ipairs(files) do addRow(results, tostring(f), nil, C.text) end
					statusText.Text = "Plugin files: " .. #files
				else
					statusText.Text = "listfiles not supported"
				end
			end)
		end

		showTab("Search")
	end

	return tools
end

return {
	InitDeps = initDeps,
	InitAfterMain = initAfterMain,
	Main = main,
	PluginData = plugin_data,
}
