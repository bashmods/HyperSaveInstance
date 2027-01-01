# UltimateSaveInstance
- The ultimate **SaveInstance** that correctly saves any games **the way they look**, including colors, decals, unions and terrain.
- **10x Enhanced**: 1:1 exhaustive mode, AI Mode, asset downloading, standalone bytecode dumps, runtime state capture, best-effort server recovery, free-model lookup, verification report, and checkpoint/resume.

## 10x Enhanced Usage

### 1:1 Exhaustive Mode
```lua
local usi = loadstring(game:HttpGet("https://raw.githubusercontent.com/RiseBlox/UltimateSaveInstance/main/saveinstance.luau", true))()
usi({
    mode = "1:1", -- or OneToOne = true
    -- everything below is enabled automatically unless you override it:
    -- Decompile, SaveBytecode, SaveBytecodeFiles, NilInstances, SaveAssets,
    -- RuntimeCapture, ServerRecovery, FreeModelLookup, Verify, Checkpoint,
    -- RemoteDecompile, RecoverScriptsFromAssets, ReadMe
})
```

### AI Mode
```lua
usi({
    mode = "1:1",
    AIMode = {
        Provider = "openai", -- "openai" (OpenAI-compatible) or "gemini"
        Endpoint = "https://api.openai.com/v1/chat/completions", -- optional
        Model = "gpt-4o-mini", -- optional
        ApiKey = "YOUR_KEY", -- never hardcoded; pass via Options
    },
    AIMaxRequests = 50,
    AISummary = true,
})
```
AI Mode repairs failed decompilations from bytecode and writes `ai_summary.md`.

### Individual Features
```lua
usi({
    SaveAssets = true,          -- downloads rbxassetid assets -> assets/ + assets_manifest.json
    AssetFolder = "assets",
    SaveBytecodeFiles = true,   -- raw .luac per script -> bytecode/ + bytecode_manifest.json
    RuntimeCapture = true,      -- runtime_capture.json (attributes, tags, remotes, modules, players)
    ServerRecovery = true,      -- best-effort server script recovery (asset source / bytecode / free models)
    FreeModelLookup = true,     -- search Roblox catalog models by script name
    Verify = true,              -- save_verification.json report
    Checkpoint = true,
    Resume = true,              -- resume previous checkpoint for this place
    RemoteDecompile = true,     -- lua.expert v2 fallback for failed local decompiles
    Debug = true,               -- saveinstance-debug.txt
})
```

### Extra Output Files (when enabled)
- `assets/<id>.<ext>` + `assets_manifest.json`
- `bytecode/<name>_<hash>.luac` + `bytecode_manifest.json`
- `runtime_capture.json`
- `save_verification.json`
- `ai_summary.md`
- `ussi_checkpoint.json`

## Usage
```lua
local usiprepass = loadstring(game:HttpGet("https://raw.githubusercontent.com/RiseBlox/UltimateSaveInstance/main/prepass.luau", true))()

local Options = {} -- USI options, docs: https://github.com/RiseBlox/UltimateSaveInstance/wiki/Options-reference

local PrepassOptions = {
    RequestsPerMinute  = 480, -- lua.expert v2 limit is 500 requests per minute
    MaxInFlight        = 30,
    ApiUrl             = "https://api.lua.expert/v1/decompile",
    DecompilerOptions  = nil, -- lua.expert v2 options, see https://blog.lua.expert/posts/v2/
    IgnoreCache        = false, -- ignore saved results, but still save new ones
    CacheFolder        = "usiprepass_cache",
    CacheExpirySeconds = 7 * 24 * 60 * 60,
    Verbose            = true,
    SkipPrepass        = false, -- skip cache warm-up, go straight to USI
    SkipSaveInstance   = false, -- run only the prepass, don't call USI
}

usiprepass(Options, PrepassOptions)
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
- [phoriah](https://codeberg.org/phoriah/UniversalSynSaveInstance) - UniversalSynSaveInstance
- [RealSlimShady2000](https://sirmemegithub.com/RealSlimShady2000/SaveInstance420Edition) - SaveInstance420Edition
- [centerepic](https://gitlab.com/centerepic/ussiprepass) - SaveInstance Prepass
- [lua.expert](https://lua.expert) - Lua(u) Decompiler