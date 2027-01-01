local main_ref, lib_ref, apps_ref, settings_ref, env_ref, service_ref, plr_ref

local plugin_data = {
	name = "BashSuite",
	FriendlyName = "Bash Suite",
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

local function initAfterMain(t) end

local THEMES = {
	{
		name = "Dark Red/Black",
		bg = Color3.fromRGB(12, 8, 8),
		panel = Color3.fromRGB(20, 10, 10),
		panel2 = Color3.fromRGB(30, 12, 12),
		accent = Color3.fromRGB(190, 25, 25),
		accent2 = Color3.fromRGB(120, 18, 18),
		text = Color3.fromRGB(255, 235, 235),
		muted = Color3.fromRGB(185, 125, 125),
		good = Color3.fromRGB(255, 160, 120),
		bad = Color3.fromRGB(255, 70, 70),
	},
	{
		name = "High Contrast",
		bg = Color3.fromRGB(0, 0, 0),
		panel = Color3.fromRGB(10, 10, 10),
		panel2 = Color3.fromRGB(28, 0, 0),
		accent = Color3.fromRGB(255, 45, 45),
		accent2 = Color3.fromRGB(95, 0, 0),
		text = Color3.fromRGB(255, 255, 255),
		muted = Color3.fromRGB(255, 175, 175),
		good = Color3.fromRGB(130, 255, 150),
		bad = Color3.fromRGB(255, 80, 80),
	},
	{
		name = "Crimson",
		bg = Color3.fromRGB(20, 6, 10),
		panel = Color3.fromRGB(36, 10, 16),
		panel2 = Color3.fromRGB(54, 14, 24),
		accent = Color3.fromRGB(225, 35, 75),
		accent2 = Color3.fromRGB(135, 20, 48),
		text = Color3.fromRGB(255, 238, 242),
		muted = Color3.fromRGB(205, 135, 155),
		good = Color3.fromRGB(255, 175, 150),
		bad = Color3.fromRGB(255, 85, 95),
	},
}

local C = {}
for k, v in pairs(THEMES[1]) do
	C[k] = v
end
C.themeIndex = 1

local function pathOf(obj)
	if not obj then return "?" end
	local ok, full = pcall(function() return obj:GetFullName() end)
	return ok and full or tostring(obj)
end

local function sanitize(name)
	return (tostring(name):gsub("[^%w_%-%.]", "_"):sub(1, 110))
end

local function jsonEncode(tbl)
	local ok, res = pcall(function()
		return service_ref.HttpService:JSONEncode(tbl)
	end)
	return ok and res or nil
end

local function jsonDecode(raw)
	if type(raw) ~= "string" or raw == "" then return nil end
	local ok, res = pcall(function()
		return service_ref.HttpService:JSONDecode(raw)
	end)
	return ok and res or nil
end

local function readJsonFile(path, fallback)
	if not (readfile and isfile) then return fallback end
	local okF, exists = pcall(isfile, path)
	if not okF or not exists then return fallback end
	local ok, raw = pcall(readfile, path)
	if not ok or type(raw) ~= "string" then return fallback end
	local data = jsonDecode(raw)
	return data or fallback
end

local function writeJsonFile(path, tbl)
	if not writefile then return false end
	local raw = jsonEncode(tbl)
	if not raw then return false end
	pcall(function()
		if makefolder and isfolder and not isfolder("bashdex") then makefolder("bashdex") end
		writefile(path, raw)
	end)
	return true
end

local function readTextFile(path)
	if not readfile then return nil end
	local ok, raw = pcall(readfile, path)
	if ok and type(raw) == "string" then return raw end
	return nil
end

local function hashString(s)
	if type(s) ~= "string" then return "0" end
	local h = 2166136261
	for i = 1, #s do
		h = (bit32 and bit32.bxor(h, string.byte(s, i)) or (h + string.byte(s, i)) % 4294967296)
		h = (h * 16777619) % 4294967296
	end
	return string.format("%08x", h)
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

local function collectRemotes()
	local seen, out = {}, {}
	local function add(inst)
		if typeof(inst) == "Instance" and not seen[inst] then
			if inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") or inst:IsA("UnreliableRemoteEvent") or inst:IsA("BindableEvent") or inst:IsA("BindableFunction") then
				seen[inst] = true
				out[#out + 1] = inst
			end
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
	return out
end

local function remoteMethod(inst)
	if not inst then return nil end
	local cls = inst.ClassName
	if cls == "RemoteEvent" or cls == "UnreliableRemoteEvent" then return "FireServer" end
	if cls == "RemoteFunction" then return "InvokeServer" end
	if cls == "BindableEvent" then return "Fire" end
	if cls == "BindableFunction" then return "Invoke" end
	return nil
end

local function decompileSafe(scr)
	if not scr then return nil end
	if env_ref and env_ref.decompile then
		local ok, src = pcall(env_ref.decompile, scr)
		if ok and type(src) == "string" and src ~= "" then return src end
	end
	local okS, src = pcall(function() return scr.Source end)
	if okS and type(src) == "string" and src ~= "" then return src end
	if env_ref and env_ref.getscriptbytecode then
		local okB, bc = pcall(env_ref.getscriptbytecode, scr)
		if okB and type(bc) == "string" then
			local out, buf = {}, {}
			for i = 1, #bc do
				local b = string.byte(bc, i)
				if b >= 32 and b <= 126 then
					buf[#buf + 1] = string.char(b)
				else
					if #buf >= 5 then out[#out + 1] = table.concat(buf) end
					buf = {}
					if #out >= 80 then break end
				end
			end
			return "-- bytecode strings --\n" .. table.concat(out, "\n")
		end
	end
	return nil
end

local function resolvePath(path)
	if type(path) ~= "string" or path == "" then return nil end
	local parts = {}
	for part in string.gmatch(path, "[^%.]+") do parts[#parts + 1] = part end
	if #parts == 0 then return nil end
	local cur = game
	if parts[1] == "game" then table.remove(parts, 1) end
	if #parts == 0 then return game end
	local first = parts[1]
	local okS, svc = pcall(function() return game:GetService(first) end)
	if okS and svc then
		cur = svc
		table.remove(parts, 1)
	end
	for _, part in ipairs(parts) do
		local ok, child = pcall(function() return cur:FindFirstChild(part) end)
		if ok and child then
			cur = child
		else
			local okW, child2 = pcall(function() return cur:WaitForChild(part, 1) end)
			if okW and child2 then
				cur = child2
			else
				return nil
			end
		end
	end
	return cur
end

local function registerHook(name, desc, enableFn, disableFn)
	if getgenv and type(getgenv().BashDexRegisterHook) == "function" then
		pcall(getgenv().BashDexRegisterHook, name, desc, enableFn, disableFn)
	end
end

local function main()
	local suite = {}
	suite.PluginData = plugin_data

	local window, content, statusText
	local tabFrames = {}
	local activeTab = "Fuzzer"
	local statePath = "bashdex/bash_suite_state.json"
	local state = { tab = "Fuzzer", themeIndex = 1, windowWidth = 900, windowHeight = 560 }

	local function loadState()
		local data = readJsonFile(statePath, nil)
		if type(data) == "table" then
			if type(data.tab) == "string" then state.tab = data.tab end
			if type(data.themeIndex) == "number" then state.themeIndex = data.themeIndex end
			if type(data.windowWidth) == "number" then state.windowWidth = data.windowWidth end
			if type(data.windowHeight) == "number" then state.windowHeight = data.windowHeight end
		end
		C.themeIndex = ((state.themeIndex - 1) % #THEMES) + 1
		for k, v in pairs(THEMES[C.themeIndex]) do C[k] = v end
	end

	local function saveState()
		state.tab = activeTab
		state.themeIndex = C.themeIndex
		state.windowWidth = state.windowWidth or 900
		state.windowHeight = state.windowHeight or 560
		writeJsonFile(statePath, state)
	end

	local savedBookmarks = {}
	local savedSecurityFindings = {}
	local lastNetworkLog = {}
	local lastTracerLog = {}
	local lastFuzzerLog = {}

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
			if not ok then warn("BashSuite: " .. tostring(err)) end
		end)
		return btn
	end

	local function makeLabel(parent, text, pos, size)
		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.TextColor3 = C.muted
		lbl.Font = Enum.Font.SourceSans
		lbl.TextSize = 12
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
		box.TextSize = 12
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

	local function addRow(parent, text, color)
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
		row.Size = UDim2.new(1, -8, 0, 22)
		row.Parent = parent
		row.MouseEnter:Connect(function() row.BackgroundColor3 = C.panel2 end)
		row.MouseLeave:Connect(function() row.BackgroundColor3 = C.panel end)
		row.MouseButton2Click:Connect(function()
			if setclipboard then pcall(setclipboard, row.Text:sub(2)) end
		end)
		return row
	end

	local function showTab(name)
		if not tabFrames[name] then name = "Fuzzer" end
		activeTab = name
		for key, frame in pairs(tabFrames) do
			frame.Visible = (key == name)
		end
		saveState()
	end

	local function applyTheme(index)
		local newTheme = THEMES[((index - 1) % #THEMES) + 1]
		local old = {}
		for k, v in pairs(C) do
			if typeof(v) == "Color3" then old[k] = v end
		end
		for k, v in pairs(newTheme) do C[k] = v end
		C.themeIndex = ((index - 1) % #THEMES) + 1
		local map = {}
		for k, v in pairs(old) do
			if newTheme[k] then map[v] = newTheme[k] end
		end
		if content then
			for _, d in ipairs(content:GetDescendants()) do
				for _, prop in ipairs({ "BackgroundColor3", "TextColor3", "BorderColor3" }) do
					local ok, v = pcall(function() return d[prop] end)
					if ok and typeof(v) == "Color3" and map[v] then
						pcall(function() d[prop] = map[v] end)
					end
				end
			end
		end
		saveState()
		if statusText then statusText.Text = "Theme: " .. newTheme.name end
	end

	suite.Init = function()
		loadState()
		savedBookmarks = readJsonFile("bashdex/bookmarks.json", {}) or {}
		if type(savedBookmarks) ~= "table" then savedBookmarks = {} end

		window = lib_ref.Window.new()
		window:SetTitle("Bash Suite")
		window:Resize(state.windowWidth, state.windowHeight)
		suite.Window = window
		content = window.GuiElems.Content

		local toolbar = Instance.new("Frame")
		toolbar.BackgroundColor3 = Color3.fromRGB(24, 10, 10)
		toolbar.BorderSizePixel = 0
		toolbar.Size = UDim2.new(1, 0, 0, 26)
		toolbar.Parent = content

		local tabNames = { "Fuzzer", "Replay", "Tracer", "Watch", "Creator", "Closures", "Network", "Differ", "Security", "Bookmarks", "Palette", "Plugins", "Tools" }
		for i, name in ipairs(tabNames) do
			tabFrames[name] = Instance.new("Frame")
			tabFrames[name].BackgroundTransparency = 1
			tabFrames[name].Size = UDim2.new(1, 0, 1, -26)
			tabFrames[name].Position = UDim2.new(0, 0, 0, 26)
			tabFrames[name].Visible = false
			tabFrames[name].Parent = content
			makeButton(toolbar, name, UDim2.new(0, 2 + (i - 1) * 68, 0, 3), UDim2.new(0, 66, 0, 20), function()
				showTab(name)
			end)
		end

		statusText = Instance.new("TextLabel")
		statusText.BackgroundTransparency = 1
		statusText.TextColor3 = C.muted
		statusText.Font = Enum.Font.Code
		statusText.TextSize = 12
		statusText.TextXAlignment = Enum.TextXAlignment.Left
		statusText.Position = UDim2.new(0, 0, 1, -18)
		statusText.Size = UDim2.new(1, -8, 0, 18)
		statusText.Text = "Bash Suite ready — theme: " .. THEMES[C.themeIndex].name
		statusText.Parent = content

		-- Fuzzer tab
		do
			local tab = tabFrames.Fuzzer
			makeLabel(tab, "Remote fuzzer — select a remote, then send mutated arguments", UDim2.new(0, 4, 0, 4), UDim2.new(1, -8, 0, 18))
			local filter = makeInput(tab, "Filter remotes by path/class", UDim2.new(0, 4, 0, 24), UDim2.new(1, -8, 0, 22))
			local results = makeScroll(tab, UDim2.new(0, 0.42, 0, 84), UDim2.new(0.58, -4, 1, -88))
			local logBox = makeScroll(tab, UDim2.new(0.58, 0, 0, 84), UDim2.new(0.42, -4, 1, -88))
			local selectedRemote = nil
			local remoteRows = {}
			local function refreshRemotes()
				for _, row in pairs(remoteRows) do row:Destroy() end
				remoteRows = {}
				local kw = string.lower(filter.Text)
				local remotes = collectRemotes()
				local shown = 0
				for _, rem in ipairs(remotes) do
					local text = rem.ClassName .. "  " .. pathOf(rem)
					if kw == "" or string.find(string.lower(text), kw, 1, true) then
						shown += 1
						if shown <= 300 then
							local row = addRow(results, text, C.accent)
							row.MouseButton1Click:Connect(function()
								selectedRemote = rem
								statusText.Text = "Selected remote: " .. pathOf(rem) .. " (" .. rem.ClassName .. ")"
							end)
							remoteRows[#remoteRows + 1] = row
						end
					end
				end
				statusText.Text = "Remotes: " .. #remotes .. " (shown " .. shown .. ")"
			end
			filter:GetPropertyChangedSignal("Text"):Connect(refreshRemotes)
			makeButton(tab, "Refresh Remotes", UDim2.new(0, 4, 0, 52), UDim2.new(0, 120, 0, 22), refreshRemotes)
			makeButton(tab, "Fire No-Args", UDim2.new(0, 128, 0, 52), UDim2.new(0, 110, 0, 22), function()
				if not selectedRemote then statusText.Text = "Select a remote first" return end
				local method = remoteMethod(selectedRemote)
				if not method then statusText.Text = "Unsupported remote class" return end
				local ok, err = pcall(function() return selectedRemote[method](selectedRemote) end)
				addRow(logBox, (ok and "[OK] " or "[ERR] ") .. method .. "() " .. (ok and "" or tostring(err)), ok and C.good or C.bad)
				statusText.Text = "Fired " .. method .. " on " .. pathOf(selectedRemote)
			end)
			makeButton(tab, "Fuzz Selected", UDim2.new(0, 242, 0, 52), UDim2.new(0, 120, 0, 22), function()
				if not selectedRemote then statusText.Text = "Select a remote first" return end
				local method = remoteMethod(selectedRemote)
				if not method then statusText.Text = "Unsupported remote class" return end
				local probes = { "__fuzz", "", 0, -1, 999999999, true, false, {}, { 1, 2, 3 }, "nil", "NaN", "Infinity" }
				local resultsLog = {}
				task.spawn(function()
					do
						local ok, err = pcall(function() return selectedRemote[method](selectedRemote, nil) end)
						local line = (ok and "[OK] " or "[ERR] ") .. method .. "(nil)"
						if not ok then line = line .. " -> " .. tostring(err):sub(1, 80) end
						addRow(logBox, line, ok and C.good or C.bad)
						resultsLog[#resultsLog + 1] = line
						lastFuzzerLog[#lastFuzzerLog + 1] = { time = os.time(), remote = pathOf(selectedRemote), method = method, line = line }
						task.wait(0.05)
					end
					for i, value in ipairs(probes) do
						local ok, err = pcall(function() return selectedRemote[method](selectedRemote, value) end)
						local line = (ok and "[OK] " or "[ERR] ") .. method .. "(" .. typeof(value) .. ":" .. tostring(value):sub(1, 40) .. ")"
						if not ok then line = line .. " -> " .. tostring(err):sub(1, 80) end
						addRow(logBox, line, ok and C.good or C.bad)
						resultsLog[#resultsLog + 1] = line
						lastFuzzerLog[#lastFuzzerLog + 1] = { time = os.time(), remote = pathOf(selectedRemote), method = method, line = line }
						statusText.Text = "Fuzzing " .. i .. "/" .. #probes
						task.wait(0.05)
					end
					writeJsonFile("bashdex/fuzzer_log.json", { generatedAt = os.time(), entries = lastFuzzerLog })
				end)
			end)
			makeButton(tab, "Fuzz All (max 12)", UDim2.new(0, 366, 0, 52), UDim2.new(0, 130, 0, 22), function()
				local remotes = collectRemotes()
				task.spawn(function()
					local tested = 0
					for _, rem in ipairs(remotes) do
						if tested >= 12 then break end
						local method = remoteMethod(rem)
						if method then
							tested += 1
							local probes = { "__fuzz", 0, -1, true, {}, "test" }
							for _, value in ipairs(probes) do
								local ok, err = pcall(function() return rem[method](rem, value) end)
								local line = (ok and "[OK] " or "[ERR] ") .. pathOf(rem) .. "." .. method .. "(" .. typeof(value) .. ")"
								if not ok then line = line .. " -> " .. tostring(err):sub(1, 70) end
								addRow(logBox, line, ok and C.good or C.bad)
								lastFuzzerLog[#lastFuzzerLog + 1] = { time = os.time(), remote = pathOf(rem), method = method, line = line }
								task.wait(0.03)
							end
						end
					end
					writeJsonFile("bashdex/fuzzer_log.json", { generatedAt = os.time(), entries = lastFuzzerLog })
					statusText.Text = "Fuzz all complete: " .. tested .. " remote(s) tested"
				end)
			end)
			refreshRemotes()
		end

		-- Replay tab (packet/schema replay library)
		do
			local tab = tabFrames.Replay
			local captureOn = false
			local captured = {}
			local sequences = {}
			local seqRows = makeScroll(tab, UDim2.new(0, 4, 0, 54), UDim2.new(0.58, -4, 1, -58))
			local logBox = makeScroll(tab, UDim2.new(0.58, 0, 0, 54), UDim2.new(0.42, -4, 1, -58))
			makeLabel(tab, "Packet/schema replay library — capture outgoing remote calls, save named sequences, replay", UDim2.new(0, 4, 0, 4), UDim2.new(1, -8, 0, 18))
			local origNamecall
			local namecallHooked = false
			local function captureHook()
				if captureOn then return end
				if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
					statusText.Text = "hookmetamethod/getnamecallmethod unavailable"
					return
				end
				captureOn = true
				local ok, old = pcall(function()
					local original
					original = hookmetamethod(game, "__namecall", function(self, ...)
						local args = table.pack(...)
						local method = getnamecallmethod()
						if method == "FireServer" or method == "InvokeServer" then
							if not (checkcaller and checkcaller()) then
								if #captured < 500 then
									captured[#captured + 1] = {
										inst = self,
										path = pathOf(self),
										className = self.ClassName,
										method = method,
										args = args,
										time = os.time(),
									}
								end
							end
						end
						return original(self, ...)
					end)
					return original
				end)
				if ok then
					origNamecall = old
					namecallHooked = true
					statusText.Text = "Capture started"
				else
					captureOn = false
					statusText.Text = "Capture hook failed: " .. tostring(old)
				end
			end
			local function stopCaptureHook()
				if namecallHooked and origNamecall and type(hookmetamethod) == "function" then
					pcall(hookmetamethod, game, "__namecall", origNamecall)
				end
				namecallHooked = false
				captureOn = false
				statusText.Text = "Capture stopped"
			end
			registerHook("BashSuiteReplayCapture", "Remote call capture for replay library", captureHook, stopCaptureHook)
			makeButton(tab, "Start Capture", UDim2.new(0, 4, 0, 26), UDim2.new(0, 105, 0, 22), captureHook)
			makeButton(tab, "Stop Capture", UDim2.new(0, 112, 0, 26), UDim2.new(0, 100, 0, 22), stopCaptureHook)
			local seqName = makeInput(tab, "Sequence name", UDim2.new(0, 216, 0, 26), UDim2.new(0, 160, 0, 22))
			local seqList = makeScroll(tab, UDim2.new(0, 4, 0, 84), UDim2.new(0.58, -4, 1, -88))
			seqRows = seqList
			makeButton(tab, "Save Sequence", UDim2.new(0, 380, 0, 26), UDim2.new(0, 110, 0, 22), function()
				local name = seqName.Text
				if name == "" then name = "seq_" .. tostring(os.time()) end
				local clone = {}
				for i, e in ipairs(captured) do clone[i] = e end
				sequences[name] = clone
				local meta = {}
				for n, list in pairs(sequences) do
					local items = {}
					for i, e in ipairs(list) do
						items[i] = { path = e.path, className = e.className, method = e.method, argCount = e.args and e.args.n or 0, time = e.time }
					end
					meta[n] = items
				end
				writeJsonFile("bashdex/replay_library.json", { generatedAt = os.time(), sequences = meta })
				clearScroll(seqList)
				for n, list in pairs(sequences) do
					local row = addRow(seqList, n .. " (" .. #list .. " calls)", C.accent)
					row.MouseButton1Click:Connect(function()
						task.spawn(function()
							for i, e in ipairs(list) do
								if e.inst and e.method then
									local fn = e.inst[e.method]
									if type(fn) == "function" then
										local ok, err = pcall(fn, e.inst, table.unpack(e.args, 1, e.args.n or #e.args))
										addRow(logBox, (ok and "[OK] " or "[ERR] ") .. e.method .. " " .. e.path .. (ok and "" or (" -> " .. tostring(err):sub(1, 70))), ok and C.good or C.bad)
									end
								end
								task.wait(0.05)
							end
							statusText.Text = "Replayed sequence " .. n
						end)
					end)
				end
				statusText.Text = "Saved sequence " .. name .. " (" .. #captured .. " calls)"
			end)
			makeButton(tab, "Clear Captured", UDim2.new(0, 380, 0, 52), UDim2.new(0, 110, 0, 20), function()
				captured = {}
				statusText.Text = "Captured buffer cleared"
			end)
		end

		-- Tracer tab (hook call tracer)
		do
			local tab = tabFrames.Tracer
			local tracing = false
			local tracerLogs = {}
			local origNC, origIdx, origNewIdx
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 54), UDim2.new(1, -8, 1, -58))
			makeLabel(tab, "Hook call tracer — logs namecall, __index, __newindex accesses", UDim2.new(0, 4, 0, 4), UDim2.new(1, -8, 0, 18))
			local function refreshTracer()
				clearScroll(results)
				for i = math.max(1, #tracerLogs - 300), #tracerLogs do
					local e = tracerLogs[i]
					if e then addRow(results, e.text, e.color) end
				end
				statusText.Text = "Tracer entries: " .. #tracerLogs
			end
			local function startTracing()
				if tracing then return end
				if type(hookmetamethod) ~= "function" then statusText.Text = "hookmetamethod unavailable" return end
				tracing = true
				if type(getnamecallmethod) == "function" then
					local ok, old = pcall(function()
						local original
						original = hookmetamethod(game, "__namecall", function(self, ...)
							if not (checkcaller and checkcaller()) and #tracerLogs < 2000 then
								local method = getnamecallmethod()
								tracerLogs[#tracerLogs + 1] = { text = "[namecall] " .. pathOf(self) .. " :" .. tostring(method), color = C.accent }
							end
							return original(self, ...)
						end)
						return original
					end)
					if ok then origNC = old end
				end
				local okI, oldI = pcall(function()
					local original
					original = hookmetamethod(game, "__index", function(self, key)
						if not (checkcaller and checkcaller()) and #tracerLogs < 2000 then
							tracerLogs[#tracerLogs + 1] = { text = "[index] " .. pathOf(self) .. " ." .. tostring(key), color = C.muted }
						end
						return original(self, key)
					end)
					return original
				end)
				if okI then origIdx = oldI end
				local okN, oldN = pcall(function()
					local original
					original = hookmetamethod(game, "__newindex", function(self, key, value)
						if not (checkcaller and checkcaller()) and #tracerLogs < 2000 then
							tracerLogs[#tracerLogs + 1] = { text = "[newindex] " .. pathOf(self) .. " ." .. tostring(key) .. " = " .. typeof(value), color = C.accent }
						end
						return original(self, key, value)
					end)
					return original
				end)
				if okN then origNewIdx = oldN end
				statusText.Text = "Tracing started"
			end
			local function stopTracing()
				if not tracing then return end
				if type(hookmetamethod) == "function" then
					if origNC then pcall(hookmetamethod, game, "__namecall", origNC) end
					if origIdx then pcall(hookmetamethod, game, "__index", origIdx) end
					if origNewIdx then pcall(hookmetamethod, game, "__newindex", origNewIdx) end
				end
				tracing = false
				statusText.Text = "Tracing stopped"
			end
			registerHook("BashSuiteTracer", "Hook call tracer (namecall/index/newindex)", startTracing, stopTracing)
			makeButton(tab, "Start Trace", UDim2.new(0, 4, 0, 26), UDim2.new(0, 100, 0, 22), startTracing)
			makeButton(tab, "Stop Trace", UDim2.new(0, 108, 0, 26), UDim2.new(0, 100, 0, 22), stopTracing)
			makeButton(tab, "Refresh", UDim2.new(0, 212, 0, 26), UDim2.new(0, 90, 0, 22), refreshTracer)
			makeButton(tab, "Copy Log", UDim2.new(0, 306, 0, 26), UDim2.new(0, 90, 0, 22), function()
				local lines = {}
				for _, e in ipairs(tracerLogs) do lines[#lines + 1] = e.text end
				if setclipboard then setclipboard(table.concat(lines, "\n")) end
				statusText.Text = "Copied tracer log"
			end)
			makeButton(tab, "Clear", UDim2.new(0, 400, 0, 26), UDim2.new(0, 80, 0, 22), function()
				tracerLogs = {}
				clearScroll(results)
			end)
			task.spawn(function()
				while tabFrames.Tracer do
					task.wait(1)
					if tracing and tabFrames.Tracer.Visible then
						lastTracerLog = tracerLogs
						refreshTracer()
					end
				end
			end)
		end

		-- Watch tab (property watcher)
		do
			local tab = tabFrames.Watch
			local pathInput = makeInput(tab, "Instance path e.g. Workspace.Baseplate", UDim2.new(0, 4, 0, 4), UDim2.new(1, -232, 0, 22))
			local propInput = makeInput(tab, "Properties (comma)", UDim2.new(0, 4, 0, 30), UDim2.new(1, -232, 0, 22))
			propInput.Text = "Value,Name,Parent,Position,Size,Transparency,Anchored,Enabled,Text,Health"
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 58), UDim2.new(1, -8, 1, -62))
			local watched = {}
			local function stopWatch()
				for _, conn in ipairs(watched) do pcall(function() conn:Disconnect() end) end
				watched = {}
				statusText.Text = "Property watcher stopped"
			end
			registerHook("BashSuitePropertyWatch", "Property watcher connections", function() end, stopWatch)
			makeButton(tab, "Watch Path", UDim2.new(1, -224, 0, 4), UDim2.new(0, 104, 0, 22), function()
				stopWatch()
				local inst = resolvePath(pathInput.Text)
				if not inst then statusText.Text = "Instance not found: " .. pathInput.Text return end
				local props = {}
				for p in string.gmatch(propInput.Text, "[^,]+") do
					p = string.gsub(p, "^%s+", "")
					p = string.gsub(p, "%s+$", "")
					if p ~= "" then props[#props + 1] = p end
				end
				local count = 0
				for _, prop in ipairs(props) do
					local ok, conn = pcall(function()
						return inst:GetPropertyChangedSignal(prop):Connect(function()
							local val
							pcall(function() val = inst[prop] end)
							local line = "[" .. os.date("%H:%M:%S") .. "] " .. pathOf(inst) .. "." .. prop .. " = " .. tostring(val):sub(1, 120)
							addRow(results, line, C.accent)
							statusText.Text = line
						end)
					end)
					if ok and conn then
						watched[#watched + 1] = conn
						count += 1
					end
				end
				statusText.Text = "Watching " .. pathOf(inst) .. " (" .. count .. " properties)"
			end)
			makeButton(tab, "Stop", UDim2.new(1, -116, 0, 4), UDim2.new(0, 112, 0, 22), stopWatch)
		end

		-- Creator tab (instance creator)
		do
			local tab = tabFrames.Creator
			local classInput = makeInput(tab, "ClassName (Part, Model, Folder, Script...)", UDim2.new(0, 4, 0, 4), UDim2.new(0, 240, 0, 22))
			local nameInput = makeInput(tab, "Name", UDim2.new(0, 250, 0, 4), UDim2.new(0, 200, 0, 22))
			local parentInput = makeInput(tab, "Parent path (default Workspace)", UDim2.new(0, 456, 0, 4), UDim2.new(1, -460, 0, 22))
			parentInput.Text = "Workspace"
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 86), UDim2.new(1, -8, 1, -90))
			local lastInst = nil
			local function createInst(className)
				local ok, inst = pcall(Instance.new, className)
				if not ok or not inst then statusText.Text = "Invalid class: " .. tostring(className) return end
				if nameInput.Text ~= "" then inst.Name = nameInput.Text end
				local parent = resolvePath(parentInput.Text)
				if not parent then parent = workspace end
				local okP, err = pcall(function() inst.Parent = parent end)
				if not okP then statusText.Text = "Parent failed: " .. tostring(err) end
				lastInst = inst
				addRow(results, "Created " .. inst.ClassName .. " " .. pathOf(inst), C.good)
				statusText.Text = "Created " .. pathOf(inst)
			end
			makeButton(tab, "Create", UDim2.new(0, 4, 0, 30), UDim2.new(0, 90, 0, 22), function()
				createInst(classInput.Text)
			end)
			local quick = { "Part", "Model", "Folder", "RemoteEvent", "RemoteFunction", "StringValue", "IntValue", "BoolValue", "Script", "LocalScript", "ModuleScript", "BillboardGui", "TextLabel" }
			for i, cls in ipairs(quick) do
				makeButton(tab, cls, UDim2.new(0, 100 + (i - 1) * 70, 0, 30), UDim2.new(0, 66, 0, 22), function()
					classInput.Text = cls
					createInst(cls)
				end)
			end
			local propName = makeInput(tab, "Property (Position/Size/Color/Transparency/Value/Text)", UDim2.new(0, 4, 0, 58), UDim2.new(0, 270, 0, 22))
			local propValue = makeInput(tab, "Value (e.g. 0,0,5 or true or 255,0,0)", UDim2.new(0, 280, 0, 58), UDim2.new(1, -430, 0, 22))
			makeButton(tab, "Apply Property", UDim2.new(1, -146, 0, 58), UDim2.new(0, 142, 0, 22), function()
				if not lastInst then statusText.Text = "Create an instance first" return end
				local prop = propName.Text
				local raw = propValue.Text
				local ok, err = pcall(function()
					if prop == "Position" or prop == "Size" then
						local x, y, z = string.match(raw, "(-?[%d%.]+)%s*,%s*(-?[%d%.]+)%s*,%s*(-?[%d%.]+)")
						if not x then error("Expected x,y,z") end
						lastInst[prop] = Vector3.new(tonumber(x), tonumber(y), tonumber(z))
					elseif prop == "Color" or prop == "Color3" then
						local r, g, b = string.match(raw, "(%d+)%s*,%s*(%d+)%s*,%s*(%d+)")
						if not r then error("Expected r,g,b") end
						lastInst.Color = Color3.fromRGB(tonumber(r), tonumber(g), tonumber(b))
					elseif raw == "true" then
						lastInst[prop] = true
					elseif raw == "false" then
						lastInst[prop] = false
					elseif tonumber(raw) then
						lastInst[prop] = tonumber(raw)
					else
						lastInst[prop] = raw
					end
				end)
				if ok then
					addRow(results, "Set " .. pathOf(lastInst) .. "." .. prop .. " = " .. raw, C.accent)
					statusText.Text = "Applied " .. prop
				else
					statusText.Text = "Property error: " .. tostring(err)
				end
			end)
			makeButton(tab, "Destroy Last", UDim2.new(1, -116, 0, 30), UDim2.new(0, 112, 0, 22), function()
				if lastInst then pcall(function() lastInst:Destroy() end) statusText.Text = "Destroyed last instance" end
			end)
		end

		-- Closures tab
		do
			local tab = tabFrames.Closures
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 30), UDim2.new(1, -8, 1, -34))
			local closures = {}
			local selected = nil
			makeLabel(tab, "Closure dumper — functions, source/lines, upvalues, constants, call selected", UDim2.new(0, 4, 0, 4), UDim2.new(1, -8, 0, 18))
			makeButton(tab, "Scan Closures", UDim2.new(0, 4, 0, 26), UDim2.new(0, 110, 0, 20), function()
				clearScroll(results)
				closures = {}
				local gc = getgc or get_gc_objects
				if type(gc) ~= "function" then statusText.Text = "getgc unavailable" return end
				local ok, objs = pcall(gc)
				if not ok or type(objs) ~= "table" then statusText.Text = "getgc failed" return end
				local getuv = getupvalues or (debug and debug.getupvalues)
				local getconst = getconstants or (debug and debug.getconstants)
				for _, f in ipairs(objs) do
					if #closures >= 250 then break end
					if typeof(f) == "function" then
						local src, line
						pcall(function()
							if debug and debug.info then
								local info = table.pack(debug.info(f, "sl"))
								src, line = info[1], info[2]
							elseif getinfo then
								local i = getinfo(f)
								src, line = i.source, i.linedefined
							end
						end)
						if type(src) == "string" and src ~= "" and src ~= "?" then
							local uvs, consts = {}, {}
							if getuv then
								local okU, t = pcall(getuv, f)
								if okU and type(t) == "table" then
									for k, v in pairs(t) do
										uvs[#uvs + 1] = tostring(k) .. ":" .. typeof(v)
										if #uvs >= 10 then break end
									end
								end
							end
							if getconst then
								local okC, t = pcall(getconst, f)
								if okC and type(t) == "table" then
									for i = 1, math.min(#t, 10) do
										local v = t[i]
										if type(v) == "string" or type(v) == "number" or type(v) == "boolean" then
											consts[#consts + 1] = tostring(v):sub(1, 40)
										end
									end
								end
							end
							closures[#closures + 1] = { fn = f, src = src, line = line, uvs = uvs, consts = consts }
							local row = addRow(results, tostring(src) .. ":" .. tostring(line) .. "  uv=[" .. table.concat(uvs, ",") .. "]  const=[" .. table.concat(consts, ",") .. "]", C.accent)
							local idx = #closures
							row.MouseButton1Click:Connect(function()
								selected = idx
								statusText.Text = "Selected closure #" .. idx .. " " .. tostring(src) .. ":" .. tostring(line)
							end)
						end
					end
				end
				statusText.Text = "Closures found: " .. #closures
			end)
			makeButton(tab, "Call Selected", UDim2.new(0, 120, 0, 26), UDim2.new(0, 110, 0, 20), function()
				if not selected or not closures[selected] then statusText.Text = "Select a closure row first" return end
				local ok, err = pcall(closures[selected].fn)
				statusText.Text = ok and ("Called closure #" .. selected) or ("Closure call failed: " .. tostring(err))
			end)
			makeButton(tab, "Copy Selected", UDim2.new(0, 236, 0, 26), UDim2.new(0, 120, 0, 20), function()
				if not selected or not closures[selected] then statusText.Text = "Select a closure row first" return end
				local c = closures[selected]
				local text = tostring(c.src) .. ":" .. tostring(c.line) .. "\nupvalues: " .. table.concat(c.uvs, ", ") .. "\nconstants: " .. table.concat(c.consts, ", ")
				if setclipboard then setclipboard(text) end
				statusText.Text = "Copied closure info"
			end)
		end

		-- Network tab
		do
			local tab = tabFrames.Network
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 54), UDim2.new(1, -8, 1, -58))
			local hooking = false
			local origReq
			local hookedTarget
			makeLabel(tab, "Network traffic monitor — logs request/http_request calls with time and URL", UDim2.new(0, 4, 0, 4), UDim2.new(1, -8, 0, 18))
			local function startNet()
				if hooking then return end
				local target = getgenv and (getgenv().request or getgenv().http_request) or request or http_request
				if type(target) ~= "function" then statusText.Text = "No request function found" return end
				if type(hookfunction) ~= "function" then statusText.Text = "hookfunction unavailable" return end
				hooking = true
				local ok, old = pcall(function()
					local original
					original = hookfunction(target, function(opts)
						if not (checkcaller and checkcaller()) and #lastNetworkLog < 500 then
							local entry = {
								time = os.time(),
								url = opts and (opts.Url or opts.url) or "?",
								method = opts and (opts.Method or opts.method) or "GET",
								bodySize = opts and type(opts.Body or opts.body) == "string" and #(opts.Body or opts.body) or 0,
							}
							lastNetworkLog[#lastNetworkLog + 1] = entry
							local line = "[" .. os.date("%H:%M:%S") .. "] " .. entry.method .. " " .. tostring(entry.url):sub(1, 120) .. " body=" .. entry.bodySize
							addRow(results, line, C.accent)
						end
						return original(opts)
					end)
					return original
				end)
				if ok then
					origReq = old
					hookedTarget = target
					statusText.Text = "Network monitor started"
				else
					hooking = false
					statusText.Text = "Hook failed: " .. tostring(old)
				end
			end
			local function stopNet()
				if hooking and origReq and hookedTarget and type(hookfunction) == "function" then
					pcall(hookfunction, hookedTarget, origReq)
				end
				hooking = false
				statusText.Text = "Network monitor stopped"
			end
			registerHook("BashSuiteNetwork", "Network traffic monitor", startNet, stopNet)
			makeButton(tab, "Start Monitor", UDim2.new(0, 4, 0, 26), UDim2.new(0, 110, 0, 22), startNet)
			makeButton(tab, "Stop Monitor", UDim2.new(0, 118, 0, 26), UDim2.new(0, 110, 0, 22), stopNet)
			makeButton(tab, "Save Log", UDim2.new(0, 232, 0, 26), UDim2.new(0, 100, 0, 22), function()
				writeJsonFile("bashdex/network_log.json", { generatedAt = os.time(), entries = lastNetworkLog })
				statusText.Text = "Saved bashdex/network_log.json (" .. #lastNetworkLog .. " entries)"
			end)
		end

		-- Differ tab
		do
			local tab = tabFrames.Differ
			local a = makeInput(tab, "File A path", UDim2.new(0, 4, 0, 4), UDim2.new(0.5, -8, 0, 22))
			local b = makeInput(tab, "File B path", UDim2.new(0.5, 4, 0, 4), UDim2.new(0.5, -8, 0, 22))
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 54), UDim2.new(1, -8, 1, -58))
			local function splitLines(text)
				local lines = {}
				for line in string.gmatch((text or "") .. "\n", "([^\n]*)\n") do lines[#lines + 1] = line end
				return lines
			end
			makeButton(tab, "Compare Files", UDim2.new(0, 4, 0, 30), UDim2.new(0, 120, 0, 20), function()
				clearScroll(results)
				local ta, tb = readTextFile(a.Text), readTextFile(b.Text)
				if not ta or not tb then statusText.Text = "Could not read both files" return end
				local la, lb = splitLines(ta), splitLines(tb)
				local n, m = #la, #lb
				local diffLines = {}
				if n * m <= 1500000 then
					local dp = {}
					for i = 0, n do dp[i] = {} end
					for i = n - 1, 0, -1 do
						for j = m - 1, 0, -1 do
							if la[i + 1] == lb[j + 1] then
								dp[i][j] = 1 + dp[i + 1][j + 1]
							else
								dp[i][j] = math.max(dp[i + 1][j], dp[i][j + 1])
							end
						end
					end
					local i, j = 0, 0
					while i < n and j < m do
						if la[i + 1] == lb[j + 1] then
							i += 1
							j += 1
						elseif dp[i + 1][j] >= dp[i][j + 1] then
							diffLines[#diffLines + 1] = "- " .. tostring(i + 1) .. ": " .. la[i + 1]
							i += 1
						else
							diffLines[#diffLines + 1] = "+ " .. tostring(j + 1) .. ": " .. lb[j + 1]
							j += 1
						end
					end
					while i < n do diffLines[#diffLines + 1] = "- " .. tostring(i + 1) .. ": " .. la[i + 1]; i += 1 end
					while j < m do diffLines[#diffLines + 1] = "+ " .. tostring(j + 1) .. ": " .. lb[j + 1]; j += 1 end
				else
					for i = 1, math.max(n, m) do
						if la[i] ~= lb[i] then
							if la[i] then diffLines[#diffLines + 1] = "- " .. tostring(i) .. ": " .. la[i] end
							if lb[i] then diffLines[#diffLines + 1] = "+ " .. tostring(i) .. ": " .. lb[i] end
						end
					end
				end
				for _, line in ipairs(diffLines) do
					if #diffLines > 1500 and line == diffLines[1501] then break end
					addRow(results, line, string.sub(line, 1, 1) == "+" and C.good or C.bad)
				end
				if writefile then pcall(writefile, "bashdex/last_diff.txt", table.concat(diffLines, "\n")) end
				statusText.Text = "Diff complete: " .. #diffLines .. " changed line(s)"
			end)
			makeButton(tab, "Swap A/B", UDim2.new(0, 132, 0, 30), UDim2.new(0, 90, 0, 20), function()
				local tmp = a.Text
				a.Text = b.Text
				b.Text = tmp
			end)
			makeButton(tab, "List Dumps", UDim2.new(0, 228, 0, 30), UDim2.new(0, 100, 0, 20), function()
				clearScroll(results)
				if listfiles then
					local files = listfiles("bashdex/dumps") or {}
					for i = 1, math.min(#files, 200) do
						local row = addRow(results, tostring(files[i]), C.text)
						row.MouseButton1Click:Connect(function()
							if a.Text == "" then a.Text = tostring(files[i]) else b.Text = tostring(files[i]) end
							statusText.Text = "Set file path: " .. tostring(files[i])
						end)
					end
					statusText.Text = "Dump files: " .. #files .. " (click to assign A/B)"
				end
			end)
		end

		-- Security tab
		do
			local tab = tabFrames.Security
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 54), UDim2.new(1, -8, 1, -58))
			makeLabel(tab, "Security checklist scanner + anti-tamper detector + script hash registry", UDim2.new(0, 4, 0, 4), UDim2.new(1, -8, 0, 18))
			local function scanSecurity()
				clearScroll(results)
				savedSecurityFindings = {}
				local scripts = collectScripts()
				local findings = {}
				local function addFinding(sev, cat, path, evidence)
					findings[#findings + 1] = { severity = sev, category = cat, path = path, evidence = tostring(evidence):sub(1, 200) }
				end
				for i, scr in ipairs(scripts) do
					local src = decompileSafe(scr)
					if type(src) == "string" then
						local path = pathOf(scr)
						if string.find(src, "FireServer", 1, true) or string.find(src, "InvokeServer", 1, true) then
							addFinding("medium", "client_remote_call", path, "client fires remotes - verify server-side validation")
						end
						if string.find(src, "DataStoreService", 1, true) or string.find(src, "GetAsync", 1, true) or string.find(src, "SetAsync", 1, true) then
							if not string.find(src, "pcall", 1, true) and not string.find(src, "UpdateAsync", 1, true) then
								addFinding("high", "datastore_misuse", path, "DataStore calls without pcall/UpdateAsync")
							end
						end
						if string.find(src, "admin", 1, true) or string.find(src, "give", 1, true) or string.find(src, "setcoins", 1, true) then
							if scr.ClassName == "Script" or string.find(src, "Kick", 1, true) or string.find(src, "Ban", 1, true) then
								addFinding("high", "exposed_admin", path, "admin/ban/kick/give logic")
							end
						end
						if string.find(src, "HttpService", 1, true) then
							addFinding("medium", "http_service", path, "uses HttpService / external requests")
						end
						if string.find(src, "getfenv", 1, true) or string.find(src, "hookfunction", 1, true) or string.find(src, "checkcaller", 1, true) or string.find(src, "debug.", 1, true) or string.find(src, "loadstring", 1, true) then
							addFinding("medium", "anti_tamper", path, "getfenv/hookfunction/checkcaller/debug/loadstring markers")
						end
						if string.find(src, "string.char", 1, true) or string.find(src, "\\x", 1, true) and #src > 2000 then
							addFinding("low", "obfuscation", path, "possible obfuscation markers")
						end
					end
					if i % 10 == 0 then task.wait() end
				end
				savedSecurityFindings = findings
				local counts = {}
				for _, f in ipairs(findings) do counts[f.severity] = (counts[f.severity] or 0) + 1 end
				for _, f in ipairs(findings) do
					local color = f.severity == "high" and C.bad or (f.severity == "medium" and C.accent or C.muted)
					addRow(results, "[" .. string.upper(f.severity) .. "] " .. f.category .. " | " .. f.path .. " | " .. f.evidence, color)
				end
				local report = { generatedAt = os.time(), placeId = game.PlaceId, scriptCount = #scripts, counts = counts, findings = findings }
				writeJsonFile("bashdex/security_report.json", report)
				local md = { "# BashDex Security Report", "", "- Place: " .. tostring(game.PlaceId), "- Scripts scanned: " .. #scripts, "- Findings: " .. #findings, "" }
				for _, f in ipairs(findings) do
					md[#md + 1] = "- [" .. f.severity .. "] " .. f.category .. " `" .. f.path .. "` — " .. f.evidence
				end
				if writefile then pcall(writefile, "bashdex/security_report.md", table.concat(md, "\n")) end
				statusText.Text = "Security scan complete: " .. #findings .. " finding(s) across " .. #scripts .. " scripts"
			end
			makeButton(tab, "Scan Security", UDim2.new(0, 4, 0, 26), UDim2.new(0, 110, 0, 22), scanSecurity)
			makeButton(tab, "Anti-Tamper Only", UDim2.new(0, 118, 0, 26), UDim2.new(0, 120, 0, 22), function()
				clearScroll(results)
				local scripts = collectScripts()
				local hits = 0
				local keys = { "getfenv", "setfenv", "hookfunction", "hookmetamethod", "checkcaller", "debug.", "loadstring", "anti", "detect", "protect", "secure", "guard" }
				for i, scr in ipairs(scripts) do
					local src = decompileSafe(scr)
					if type(src) == "string" then
						local found = {}
						for _, k in ipairs(keys) do
							if string.find(src, k, 1, true) then found[#found + 1] = k end
						end
						if #found > 0 then
							hits += 1
							addRow(results, pathOf(scr) .. " -> " .. table.concat(found, ", "), C.bad)
						end
					end
					if i % 10 == 0 then task.wait() end
				end
				statusText.Text = "Anti-tamper hits: " .. hits
			end)
			makeButton(tab, "Update Hash Registry", UDim2.new(0, 244, 0, 26), UDim2.new(0, 140, 0, 22), function()
				clearScroll(results)
				local reg = readJsonFile("bashdex/script_hash_registry.json", { scripts = {} }) or { scripts = {} }
				if type(reg.scripts) ~= "table" then reg.scripts = {} end
				local newReg = {}
				local newCount, changed, same = 0, 0, 0
				local scripts = collectScripts()
				for i, scr in ipairs(scripts) do
					local path = pathOf(scr)
					local bcHash = nil
					if env_ref and env_ref.getscriptbytecode then
						local okB, bc = pcall(env_ref.getscriptbytecode, scr)
						if okB and type(bc) == "string" and bc ~= "" then bcHash = hashString(bc) end
					end
					if not bcHash then
						local src = decompileSafe(scr)
						if type(src) == "string" then bcHash = hashString(src) end
					end
					if bcHash then
						local old = reg.scripts[path]
						if not old then
							newCount += 1
							addRow(results, "[NEW] " .. path .. " " .. bcHash, C.good)
						elseif old.hash ~= bcHash then
							changed += 1
							addRow(results, "[CHANGED] " .. path .. " " .. tostring(old.hash) .. " -> " .. bcHash, C.accent)
						else
							same += 1
						end
						newReg[path] = { hash = bcHash, updatedAt = os.time(), className = scr.ClassName }
					end
					if i % 10 == 0 then task.wait() end
				end
				writeJsonFile("bashdex/script_hash_registry.json", { generatedAt = os.time(), placeId = game.PlaceId, scripts = newReg })
				statusText.Text = "Hash registry updated: new=" .. newCount .. " changed=" .. changed .. " same=" .. same
			end)
		end

		-- Bookmarks tab
		do
			local tab = tabFrames.Bookmarks
			local pathInput = makeInput(tab, "Instance / file path to bookmark", UDim2.new(0, 4, 0, 4), UDim2.new(0.5, -4, 0, 22))
			local noteInput = makeInput(tab, "Note", UDim2.new(0.5, 0, 0, 4), UDim2.new(0.5, -124, 0, 22))
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 34), UDim2.new(1, -8, 1, -38))
			local function saveBookmarks()
				writeJsonFile("bashdex/bookmarks.json", savedBookmarks)
			end
			local function refreshBookmarks()
				clearScroll(results)
				for i, b in ipairs(savedBookmarks) do
					local row = Instance.new("Frame")
					row.BackgroundColor3 = C.panel
					row.BorderSizePixel = 0
					row.Size = UDim2.new(1, -8, 0, 26)
					row.Parent = results
					local lbl = makeLabel(row, tostring(b.path) .. "  —  " .. tostring(b.note or ""), UDim2.new(0, 4, 0, 0), UDim2.new(1, -140, 1, 0))
					lbl.TextColor3 = C.text
					makeButton(row, "Open", UDim2.new(1, -132, 0, 3), UDim2.new(0, 58, 0, 20), function()
						local inst = resolvePath(b.path)
						if inst and apps_ref and apps_ref.ScriptViewer and inst:IsA("LuaSourceContainer") then
							pcall(function() apps_ref.ScriptViewer.ViewScript(inst) end)
						elseif setclipboard then
							setclipboard(tostring(b.path))
						end
						statusText.Text = "Bookmark opened/copied: " .. tostring(b.path)
					end)
					makeButton(row, "Delete", UDim2.new(1, -70, 0, 3), UDim2.new(0, 64, 0, 20), function()
						table.remove(savedBookmarks, i)
						saveBookmarks()
						refreshBookmarks()
					end)
				end
				statusText.Text = "Bookmarks: " .. #savedBookmarks
			end
			makeButton(tab, "Add Bookmark", UDim2.new(1, -116, 0, 4), UDim2.new(0, 112, 0, 22), function()
				if pathInput.Text == "" then statusText.Text = "Enter a path first" return end
				savedBookmarks[#savedBookmarks + 1] = { path = pathInput.Text, note = noteInput.Text, time = os.time() }
				saveBookmarks()
				refreshBookmarks()
			end)
			refreshBookmarks()
		end

		-- Palette tab
		do
			local tab = tabFrames.Palette
			local box = makeInput(tab, "Command palette — search scripts, remotes, players, files, bookmarks (Ctrl+P)", UDim2.new(0, 4, 0, 4), UDim2.new(1, -8, 0, 24))
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 34), UDim2.new(1, -8, 1, -38))
			local lastItems = {}
			local function runPalette()
				clearScroll(results)
				lastItems = {}
				local kw = string.lower(box.Text)
				local function addItem(label, kind, action, color)
					if kw ~= "" and not string.find(string.lower(label), kw, 1, true) then return end
					if #lastItems >= 150 then return end
					lastItems[#lastItems + 1] = { label = label, kind = kind, action = action }
					local row = addRow(results, "[" .. kind .. "] " .. label, color or C.accent)
					row.MouseButton1Click:Connect(function()
						action()
						statusText.Text = "Opened: " .. label
					end)
				end
				for _, scr in ipairs(collectScripts()) do
					local path = pathOf(scr)
					addItem(path, "script", function()
						if apps_ref and apps_ref.ScriptViewer then pcall(function() apps_ref.ScriptViewer.ViewScript(scr) end) end
					end, C.accent)
				end
				for _, rem in ipairs(collectRemotes()) do
					local path = pathOf(rem)
					addItem(path, "remote", function()
						if setclipboard then setclipboard(path) end
					end, C.good)
				end
				local okP, players = pcall(function() return service_ref.Players:GetPlayers() end)
				if okP and type(players) == "table" then
					for _, plr in ipairs(players) do
						addItem(plr.Name .. " (" .. tostring(plr.UserId) .. ")", "player", function()
							if setclipboard then setclipboard(plr.Name) end
						end, C.text)
					end
				end
				for _, b in ipairs(savedBookmarks) do
					addItem(tostring(b.path) .. " " .. tostring(b.note or ""), "bookmark", function()
						local inst = resolvePath(b.path)
						if inst and apps_ref and apps_ref.ScriptViewer and inst:IsA("LuaSourceContainer") then
							pcall(function() apps_ref.ScriptViewer.ViewScript(inst) end)
						elseif setclipboard then
							setclipboard(tostring(b.path))
						end
					end, C.good)
				end
				if listfiles then
					local files = listfiles("bashdex/dumps") or {}
					for i = 1, math.min(#files, 100) do
						local f = tostring(files[i])
						addItem(f, "file", function()
							if setclipboard then setclipboard(f) end
						end, C.muted)
					end
				end
				statusText.Text = "Palette: " .. #lastItems .. " result(s)"
			end
			box:GetPropertyChangedSignal("Text"):Connect(runPalette)
			makeButton(tab, "Search", UDim2.new(0, 4, 0, 30), UDim2.new(0, 90, 0, 20), runPalette)
			makeButton(tab, "Open First", UDim2.new(0, 98, 0, 30), UDim2.new(0, 90, 0, 20), function()
				if lastItems[1] then lastItems[1].action() end
			end)
			do
				local uis = service_ref.UserInputService
				if uis then
					local conn = uis.InputBegan:Connect(function(input, processed)
						if processed then return end
						if input.KeyCode == Enum.KeyCode.P and (uis:IsKeyDown(Enum.KeyCode.LeftControl) or uis.IsKeyDown and uis:IsKeyDown(Enum.KeyCode.RightControl)) then
							showTab("Palette")
							box:CaptureFocus()
						end
					end)
					suite.PaletteConnection = conn
				end
			end
		end

		-- Plugins tab (marketplace loader)
		do
			local tab = tabFrames.Plugins
			local urlInput = makeInput(tab, "Plugin URL (.lua/.luau raw URL)", UDim2.new(0, 4, 0, 4), UDim2.new(1, -264, 0, 22))
			local nameInput = makeInput(tab, "Optional file name", UDim2.new(1, -256, 0, 4), UDim2.new(0, 128, 0, 22))
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 58), UDim2.new(1, -8, 1, -62))
			local registry = readJsonFile("bashdex/plugins/registry.json", {}) or {}
			local function saveRegistry()
				writeJsonFile("bashdex/plugins/registry.json", registry)
			end
			local function listPlugins()
				clearScroll(results)
				if not listfiles then statusText.Text = "listfiles unavailable" return end
				local files = listfiles("bashdex/plugins") or {}
				for _, file in ipairs(files) do
					local f = tostring(file)
					if not string.find(f, "registry.json", 1, true) then
						local base = string.match(f, "([^/\\]+)$") or f
						local info = registry[base]
						local text = base
						if type(info) == "table" then
							text = text .. "  v" .. tostring(info.version or "?") .. "  " .. tostring(info.url or ""):sub(1, 80)
						end
						local row = Instance.new("Frame")
						row.BackgroundColor3 = C.panel
						row.BorderSizePixel = 0
						row.Size = UDim2.new(1, -8, 0, 26)
						row.Parent = results
						local lbl = makeLabel(row, text, UDim2.new(0, 4, 0, 0), UDim2.new(1, -134, 1, 0))
						lbl.TextColor3 = C.text
						makeButton(row, "Update", UDim2.new(1, -128, 0, 3), UDim2.new(0, 62, 0, 20), function()
							if type(info) ~= "table" or not info.url then statusText.Text = "No URL recorded for " .. base return end
							local req = env_ref.request or request or http_request
							if type(req) ~= "function" then statusText.Text = "No HTTP request function" return end
							local res = req({ Url = info.url, Method = "GET" })
							local body = type(res) == "table" and (res.Body or res.body) or (type(res) == "string" and res or nil)
							if type(body) == "string" and #body > 10 then
								if writefile then writefile("bashdex/plugins/" .. base, body) end
								info.updatedAt = os.time()
								info.version = string.match(body, "version%s*=%s*[\"']([^\"']+)") or info.version
								saveRegistry()
								statusText.Text = "Updated " .. base
							else
								statusText.Text = "Update download failed"
							end
						end)
						makeButton(row, "Delete", UDim2.new(1, -62, 0, 3), UDim2.new(0, 56, 0, 20), function()
							if delfile then pcall(delfile, "bashdex/plugins/" .. base) end
							registry[base] = nil
							saveRegistry()
							listPlugins()
						end)
					end
				end
				statusText.Text = "Installed plugins: " .. #files
			end
			makeButton(tab, "Install From URL", UDim2.new(0, 4, 0, 30), UDim2.new(0, 130, 0, 22), function()
				local url = urlInput.Text
				if url == "" then statusText.Text = "Enter a plugin URL" return end
				local req = env_ref.request or request or http_request
				if type(req) ~= "function" then statusText.Text = "No HTTP request function" return end
				local res = req({ Url = url, Method = "GET" })
				local body = type(res) == "table" and (res.Body or res.body) or (type(res) == "string" and res or nil)
				if type(body) ~= "string" or #body < 10 or string.match(body, "^%s*<") then
					statusText.Text = "Download failed or returned HTML"
					return
				end
				local name = nameInput.Text
				if name == "" then
					name = string.match(url, "([^/]+)%.lua") or string.match(url, "([^/]+)%.luau") or ("plugin_" .. tostring(os.time()))
				end
				name = sanitize(name) .. ".lua"
				if makefolder and isfolder and not isfolder("bashdex/plugins") then makefolder("bashdex/plugins") end
				if writefile then writefile("bashdex/plugins/" .. name, body) end
				registry[name] = {
					url = url,
					version = string.match(body, "version%s*=%s*[\"']([^\"']+)") or "?",
					installedAt = os.time(),
				}
				saveRegistry()
				listPlugins()
				statusText.Text = "Installed " .. name .. " (Reload BashDex to activate)"
			end)
			makeButton(tab, "Refresh List", UDim2.new(0, 142, 0, 30), UDim2.new(0, 100, 0, 22), listPlugins)
			makeButton(tab, "Reload BashDex", UDim2.new(0, 250, 0, 30), UDim2.new(0, 120, 0, 22), function()
				statusText.Text = "Reloading BashDex..."
				task.spawn(function()
					task.wait(0.2)
					if main_ref and main_ref.Reinit then pcall(main_ref.Reinit) end
				end)
			end)
			listPlugins()
		end

		-- Tools tab (theme presets, export report, autosave)
		do
			local tab = tabFrames.Tools
			local results = makeScroll(tab, UDim2.new(0, 4, 0, 54), UDim2.new(1, -8, 1, -58))
			makeLabel(tab, "Theme presets, report export, crash-safe autosave controls", UDim2.new(0, 4, 0, 4), UDim2.new(1, -8, 0, 18))
			makeButton(tab, "Cycle Theme", UDim2.new(0, 4, 0, 26), UDim2.new(0, 110, 0, 22), function()
				applyTheme(C.themeIndex + 1)
				addRow(results, "Theme set to " .. THEMES[C.themeIndex].name, C.accent)
			end)
			makeButton(tab, "Export MD+HTML", UDim2.new(0, 118, 0, 26), UDim2.new(0, 130, 0, 22), function()
				local scripts = collectScripts()
				local remotes = collectRemotes()
				local lines = {
					"# BashDex Report",
					"",
					"- Generated: " .. os.date("%Y-%m-%d %H:%M:%S"),
					"- PlaceId: " .. tostring(game.PlaceId),
					"- PlaceVersion: " .. tostring(game.PlaceVersion),
					"- Scripts: " .. #scripts,
					"- Remotes: " .. #remotes,
					"- Bookmarks: " .. #savedBookmarks,
					"- Theme: " .. THEMES[C.themeIndex].name,
					"",
					"## Security findings",
				}
				for _, f in ipairs(savedSecurityFindings) do
					lines[#lines + 1] = "- [" .. f.severity .. "] " .. f.category .. " `" .. f.path .. "` — " .. f.evidence
				end
				lines[#lines + 1] = ""
				lines[#lines + 1] = "## Bookmarks"
				for _, b in ipairs(savedBookmarks) do
					lines[#lines + 1] = "- `" .. tostring(b.path) .. "` — " .. tostring(b.note or "")
				end
				local md = table.concat(lines, "\n")
				if writefile then pcall(writefile, "bashdex/bashdex_report.md", md) end
				local html = "<html><head><meta charset='utf-8'><style>body{background:#0c0808;color:#ffebeb;font-family:Consolas,monospace;padding:24px}h1,h2{color:#d21f1f}code{color:#ffb0a0;background:#1e0a0a;padding:2px 5px}li{margin:4px 0}</style></head><body><h1>BashDex Report</h1><pre>"
					.. md:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
					.. "</pre></body></html>"
				if writefile then pcall(writefile, "bashdex/bashdex_report.html", html) end
				addRow(results, "Exported bashdex/bashdex_report.md and .html", C.good)
				statusText.Text = "Report exported"
			end)
			makeButton(tab, "Save State Now", UDim2.new(0, 254, 0, 26), UDim2.new(0, 120, 0, 22), function()
				saveState()
				addRow(results, "State saved to " .. statePath, C.accent)
				statusText.Text = "Workspace state saved"
			end)
			makeButton(tab, "Autosave Now", UDim2.new(0, 380, 0, 26), UDim2.new(0, 120, 0, 22), function()
				local data = {
					generatedAt = os.time(),
					placeId = game.PlaceId,
					tab = activeTab,
					theme = THEMES[C.themeIndex].name,
					bookmarks = savedBookmarks,
					hooks = (getgenv and getgenv().BashDexHooks) or {},
					securityFindings = #savedSecurityFindings,
					networkLog = #lastNetworkLog,
					tracerLog = #lastTracerLog,
					fuzzerLog = #lastFuzzerLog,
				}
				writeJsonFile("bashdex/bashdex_autosave.json", data)
				addRow(results, "Autosave written to bashdex/bashdex_autosave.json", C.good)
				statusText.Text = "Autosave complete"
			end)
			makeButton(tab, "Clear Security Report", UDim2.new(0, 4, 0, 52), UDim2.new(0, 150, 0, 20), function()
				savedSecurityFindings = {}
				writeJsonFile("bashdex/security_report.json", { clearedAt = os.time(), findings = {} })
				addRow(results, "Security report cleared", C.muted)
			end)
			makeLabel(tab, "Ctrl+P opens command palette — active tab, theme and bookmarks persist across restarts.", UDim2.new(0, 4, 0, 78), UDim2.new(1, -8, 0, 20))
		end

		showTab(activeTab)

		-- Crash-safe autosave loop (one active generation)
		local gen = {}
		if getgenv then getgenv().BashSuiteAutosaveGen = gen end
		task.spawn(function()
			while true do
				task.wait(15)
				if getgenv and getgenv().BashSuiteAutosaveGen ~= gen then break end
				pcall(function()
					writeJsonFile("bashdex/bashdex_autosave.json", {
						generatedAt = os.time(),
						placeId = game.PlaceId,
						tab = activeTab,
						theme = THEMES[C.themeIndex].name,
						bookmarks = savedBookmarks,
						hooks = (getgenv and getgenv().BashDexHooks) or {},
						securityFindings = #savedSecurityFindings,
						networkLog = #lastNetworkLog,
						tracerLog = #lastTracerLog,
						fuzzerLog = #lastFuzzerLog,
					})
				end)
			end
		end)
	end

	return suite
end

return {
	InitDeps = initDeps,
	InitAfterMain = initAfterMain,
	Main = main,
	PluginData = plugin_data,
}
