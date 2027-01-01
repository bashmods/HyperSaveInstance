# HyperSaveInstance
- The ultimate **SaveInstance** that correctly saves any games **the way they look**, including colors, decals, unions and terrain.
- **10x Enhanced**: All-In-One mode, 1:1 exhaustive mode, opt-in AI Fix Mode, asset downloading, standalone bytecode dumps, runtime state capture, best-effort server recovery, free-model lookup, script graph, verification report, and checkpoint/resume.

## 10x Enhanced Usage

### All-In-One Mode
```lua
local hsi = loadstring(game:HttpGet("https://raw.githubusercontent.com/bashmods/HyperSaveInstance/main/saveinstance.luau", true))()
hsi({
    mode = "all", -- or AllInOne = true
    -- enables every recovery/save feature at once:
    -- Decompile, SaveBytecode, SaveBytecodeFiles, NilInstances, SaveAssets,
    -- RuntimeCapture, ServerRecovery, FreeModelLookup, Verify, Checkpoint,
    -- RemoteDecompile, ScriptGraph, SaveLoadedModules, RecoverScriptsFromAssets, ReadMe
    -- AI Fix Mode stays OFF unless you set AIFixMode = true explicitly.
})
```

### 1:1 Exhaustive Mode
```lua
hsi({
    mode = "1:1", -- or OneToOne = true
    -- same exhaustive recovery features; AI Fix Mode is OFF by default
})
```

### AI Fix Mode (built-in local engine)
`AIFixMode = true` (old `AIMode` alias still works) is **off by default** and is **not** turned on by AllInOne/1:1 unless you explicitly set it. It needs no API key, no network, and no external AI. The local heuristic engine:
- classifies failed scripts and appends a useful analysis block (inferred purpose, obfuscation hints, bytecode string constants, recovery suggestion)
- builds `ai_summary.md` with recovery stats, inferred script purposes, and scripts that need attention
- flags obfuscated scripts and groups scripts by likely purpose

```lua
hsi({
    mode = "all",
    AIFixMode = true, -- opt-in local heuristic AI Fix Mode; no key needed
    AISummary = true,
})
```

Optional external AI (off by default) can also repair failed decompiles and add analysis to the summary:
```lua
hsi({
    mode = "all",
    AIFixMode = {
        Provider = "openai", -- "openai" (OpenAI-compatible) or "gemini"
        Endpoint = "https://api.openai.com/v1/chat/completions", -- optional
        Model = "gpt-4o-mini", -- optional
        ApiKey = "YOUR_KEY", -- never hardcoded; pass via Options
        UseExternal = true, -- must be true to call an external provider
    },
    AIMaxRequests = 50,
})
```

### Individual Features
```lua
hsi({
    SaveAssets = true,          -- downloads rbxassetid assets -> assets/ + assets_manifest.json
    AssetFolder = "assets",
    SaveBytecodeFiles = true,   -- raw .luac per script -> bytecode/ + bytecode_manifest.json
    RuntimeCapture = true,      -- runtime_capture.json (attributes, tags, remotes, modules, players, environment)
    ServerRecovery = true,      -- best-effort server script recovery (asset source / bytecode / free models)
    FreeModelLookup = true,     -- search Roblox catalog models by script name
    SaveLoadedModules = true,   -- save getloadedmodules() scripts into the place file
    ScriptGraph = true,         -- script_graph.json (requires, services, remotes, children, assets per script)
    Verify = true,              -- save_verification.json report
    Checkpoint = true,
    Resume = true,              -- resume previous checkpoint for this place
    RemoteDecompile = true,     -- lua.expert v2 fallback for failed local decompiles
    Debug = true,               -- saveinstance-debug.txt
})
```

### Extra Output Files (when enabled)
- `assets/<id>.<ext>` + `assets_manifest.json` + `asset_localizer.json`
- `bytecode/<name>_<hash>.luac` + `bytecode_manifest.json`
- `runtime_capture.json` (attributes, tags, remotes, modules, players, environment, property diffs)
- `remote_schema.json` (remote call argument types/samples captured at runtime)
- `closures.json` (GC functions/upvalues snapshot)
- `save_verification.json`
- `script_graph.json`
- `export_project/` + `project_manifest.json` (Rojo-friendly script export)
- `ai_summary.md` (AI Fix Mode only)
- `hyper_checkpoint.json`

### Auto-recovery for hidden areas / loading systems
All-In-One / 1:1 automatically enable:
- `SaveHiddenServices` — creates placeholder folders for hidden `ServerStorage` / `ServerScriptService` with a note
- `SaveLoadedModules` — saves `getloadedmodules()` scripts into the place
- `RequestStreamingRegions` — requests streaming regions around camera/player/parts before collecting
- `ServerRecovery` + `FreeModelLookup` — best-effort server script recovery via SourceAssetId, bytecode, catalog/free-model matching and bytecode-string fingerprinting
- `RemoteSchemaCapture`, `RuntimePropertyDiff`, `InspectClosures`, `ExportProject`, `ScriptGraph`, `Verify`

## BashDex (HyperSaveInstance Decompiler/Explorer)
`BashDex.lua` is the red/black themed Dex-based explorer/decompiler bundled with HyperSaveInstance.
- Load it with `loadstring(game:HttpGet("https://raw.githubusercontent.com/bashmods/HyperSaveInstance/main/BashDex.lua", true))()`
- Its Save Instance tool now uses **HyperSaveInstance** from this repo (no SynSaveInstance).
- Save Instance UI includes the same modes as HyperSaveInstance: All-In-One, 1:1 Exhaustive, opt-in AI Fix Mode, Save Assets, Runtime Capture, Server Recovery, Free Model Lookup, Verify, Script Graph, Save Bytecode Files.
- Decompiler prefers the executor's built-in decompiler, then falls back to ByteFall, and allows viewing/recovering server scripts where the executor supports it.
- Settings/plugins/cache live in `bashdex/` (`BashDexSettings.json`, `bashdex/plugins/`).

### BashDex Pentesting Tools (bundled plugins)
Sources live in `src/RemoteSpy.lua` and `src/BashTools.lua` and are embedded into `BashDex.lua` so they auto-write to `bashdex/plugins/` on launch.
- **Remote Spy** (`bashdex/plugins/RemoteSpy.lua`) — intercepts outgoing/incoming RemoteEvent/RemoteFunction/BindableEvent/BindableFunction calls, filterable log, copy all, pause/stop, restores namecall hook on stop.
  - **Schema** — per-remote/method call counts, argument type signatures, samples, saves `bashdex/remote_spy_schema.json`
  - **Save** — dumps full log to `bashdex/remote_spy_log.json` plus schema
  - **Replay** — re-fires the last outgoing remote call from the log
  - Registers itself in the BashDex Hook Manager
- **Bash Tools** (`bashdex/plugins/BashTools.lua`) — 10-tab red/black toolkit:
  - **Search** — global script search across game/nil/loaded-module scripts with presets (Remotes, DataStore, Http, Exec, Obf, Admin, Assets, Prompts), click opens Notepad, right-click copies path
  - **Decompile** — batch decompiles every script with local + lua.expert remote fallback, persistent cache at `hyper_cache/bashdex_script_cache.json`, writes `bashdex/dumps/*.txt` and `_index.json`
  - **AI Fix** — scans failed/server scripts, infers purpose, extracts bytecode string clues, one-click All-In-One + AI Fix save
  - **Graph** — filterable viewer for HyperSaveInstance `script_graph.json` (requires/services/remotes/children/status)
  - **Results** — built-in viewer for `save_verification.json`, `ai_summary.md`, `runtime_capture.json`, `script_graph.json`, `remote_schema.json`, `remote_spy_log.json`, `closures.json`, `assets_manifest.json`, `project_manifest.json`, `investigation_report.json`
  - **Diff** — recursive JSON diff between two saved result files (added/removed/changed keys)
  - **Memory** — GC function/table/thread scanner with source/lines/upvalue types, copy report
  - **Caps** — executor API capability panel (available vs missing globals)
  - **Hooks** — hook manager UI reading `getgenv().BashDexHooks` / `BashDexRegisterHook`, enable/disable/remove hooks
  - **Players** — player list with teleport/copy, remote and attributes/tags world scan, plugin file list
    - Toolbar **Save All (All-In-One)**, **Full 1:1 Investigation** (save + categorized security scan -> `bashdex/investigation_report.json`), and **Load Results**
- **Bash Pentest** (`src/BashPentest.lua` -> `bashdex/plugins/BashPentest.lua`) — advanced pentesting + workspace QoL plugin:
  - **Fuzzer** — select/collect remotes and send mutated argument values, logs to `bashdex/fuzzer_log.json`
  - **Replay** — capture outgoing remote calls, save named sequences to `bashdex/replay_library.json`, replay them
  - **Tracer** — hooks `__namecall`, `__index`, `__newindex` call tracer with live log
  - **Watch** — property watcher for chosen instance paths/properties
  - **Creator** — create/clone instances with editable properties
  - **Closures** — GC closure dumper (source/line/upvalues/constants) and call selected closure
  - **Network** — request/http_request traffic monitor (`bashdex/network_log.json`)
  - **Differ** — LCS line diff between two files/dumps (`bashdex/last_diff.txt`)
  - **Security** — security checklist scanner, anti-tamper detector, script hash registry (`bashdex/security_report.json/.md`, `bashdex/script_hash_registry.json`)
  - **Bookmarks** — persistent bookmarks (`bashdex/bookmarks.json`)
  - **Palette** — `Ctrl+P` command palette for scripts, remotes, players, bookmarks, dump files
  - **Plugins** — plugin marketplace installer/updater with `bashdex/plugins/registry.json`
  - **Tools** — dark red/black theme presets (High Contrast, Crimson), Markdown+HTML report export, persistent tab/window state (`bashdex/bash_suite_state.json`), crash-safe autosave (`bashdex/bashdex_autosave.json`)
- **Explorer context tools** — Save to File (HyperSaveInstance), Block/Unblock Remote, Save Script/Bytecode, Dump Functions, Teleport To, View Script, Fire ClickDetector/ProximityPrompt/TouchTransmitter, Refresh/Hide Nil Instances

### HyperSaveInstance 1:1 Recovery Additions
- **Official asset filter** — `SkipOfficialAssets = true` (default) checks Roblox asset metadata and skips Roblox-created assets (Creator Id 1 / name `Roblox`) plus known engine defaults; manifest marks them `skipped_official`, stats report `skipped official`.
- **Deep require graph** — `RequireGraph` resolves `require()` expressions to script paths -> `require_graph.json`
- **Loader discovery** — `LoaderDiscovery` detects Knit/Flamework/Aero/Matter/Fusion/ProfileService/etc and accessible hidden service contents -> `loader_discovery.json`; accessible `ServerStorage`/`ServerScriptService`/etc children are included automatically
- **Server script stubs** — heuristic stub comments with inferred purpose, bytecode string clues, child remotes/modules when server source is unavailable
- **Recovery report** — `RecoveryReport` per-script method/status/confidence -> `recovery_report.json`
- **Runtime timeline & property history** — `RuntimeTimeline` -> `runtime_capture_timeline.json`; `PropertyHistory` -> `property_history.json`
- **Asset lockfile & free-model fingerprint DB** — `AssetLockfile` -> `asset_lockfile.json`; `FreeModelFingerprintDb` persists `hyper_cache/free_model_fingerprints.json`
- **Bytecode archive metadata** — bytecode manifest now records `scriptName`, `runContext`, `sourceAssetId`, `parent`, `archivedAt`
- **Remote protocol reconstruction** — `remote_protocol.md` + per-remote stubs generated with `remote_schema.json`
- **Streaming explorer** — `RequestStreamingRegions` records points/counts -> `streaming_regions.json`
- **Hidden/nil archive** — `HiddenServicesArchive` -> `hidden_services_archive.json`
- **Re-import verifier** — `ReimportVerify` -> `reimport_report.json` (also embedded in verification)
- **Portable bundle** — `PortableBundle` -> `export_project/hyper_project_bundle.json`
- **Checkpoint stages** — checkpoint records collect/runtime/assets/post_save stages for resume/diff

## Usage
```lua
local hsiPrepass = loadstring(game:HttpGet("https://raw.githubusercontent.com/bashmods/HyperSaveInstance/main/prepass.luau", true))()

local Options = {} -- HyperSaveInstance options, see the section above

local PrepassOptions = {
    RequestsPerMinute  = 480, -- lua.expert v2 limit is 500 requests per minute
    MaxInFlight        = 30,
    ApiUrl             = "https://api.lua.expert/v1/decompile",
    DecompilerOptions  = nil, -- lua.expert v2 options, see https://blog.lua.expert/posts/v2/
    IgnoreCache        = false, -- ignore saved results, but still save new ones
    CacheFolder        = "usiprepass_cache",
    CacheExpirySeconds = 7 * 24 * 60 * 60,
    Verbose            = true,
    SkipPrepass        = false, -- skip cache warm-up, go straight to HyperSaveInstance
    SkipSaveInstance   = false, -- run only the prepass, don't call HyperSaveInstance
}

hsiPrepass(Options, PrepassOptions)
```

<details>
<summary><h3>What are different from the others / Why use this version</h3></summary>

- **Correct colors & sizes** — preserves object colors, materials, properties, and dimensions instead of letting everything load grey or revert to default sizes.
- **Decals, images & sounds save** — captures visual and audio assets that modern savers can silently miss.
- **Unions render correctly** — re-enables `gethiddenproperty` during saving so union `MeshData2` is actually read, and prevents `IgnoreSharedStrings` from discarding `MeshData2` and `ChildData2` SharedStrings. Utilities that cannot read union mesh data fall back to a visible bounding-box Part instead of producing invisible unions.
- **Terrain saves correctly** — serializes both `SmoothGrid` and `PhysicsGrid` terrain data.
- **Faster, memory-efficient saves** — assembles output using a table buffer instead of repeated string concatenation, eliminating the previous `O(n²)` growth that could cause out-of-memory errors on large games.
- **Save progress & ETA** — displays an on-screen progress bar with an estimated time remaining during saving.
- **Utility compatibility checks** — checks for required utility APIs on each save and reports missing capabilities, including `gethiddenproperty`, `decompile`, `request`, and `sethiddenproperty`, along with their potential impact on save completeness.
- **Configurable UGC validation fallback** — `UseUGCValidationService` (default: `true`) controls whether `UGCValidationService` can be used as a hidden-property fallback. Set it to `false` to avoid using the service on utilities that flag or lack it; `gethiddenproperty` remains available independently.
- **Detailed debug logging** — `Debug = true` generates `saveinstance-debug.txt` in the utility workspace, recording utility information, detected capabilities, configuration options, streaming and prepass statistics, decompilation results, and save outcomes.
- **Broad utility support** — designed to work across different utilities. Actual functionality still depends on the utility's available APIs and capabilities.

</details>

## Credits
- [bashmods](https://github.com/bashmods/HyperSaveInstance) - HyperSaveInstance
- [phoriah](https://codeberg.org/phoriah/UniversalSynSaveInstance) - UniversalSynSaveInstance
- [RealSlimShady2000](https://sirmemegithub.com/RealSlimShady2000/SaveInstance420Edition) - SaveInstance420Edition
- [centerepic](https://gitlab.com/centerepic/ussiprepass) - SaveInstance Prepass
- [lua.expert](https://lua.expert) - Lua(u) Decompiler