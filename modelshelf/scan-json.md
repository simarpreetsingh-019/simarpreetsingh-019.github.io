# `msh scan --json`: what models are on this Mac

For agent harnesses and model apps that want to use models the user already has instead of
downloading them again. Read-only; nothing leaves the Mac. Run `msh scan --json` and parse stdout.

```json
{
  "disk_used": 24069957926,        // bytes on disk for all models, shared copies counted once
  "saved": 28319852096,            // bytes msh saved by sharing copies
  "reclaimable": 0,                // bytes `msh dedupe` could still free
  "broken": [],                    // app entries whose model file is missing
  "models": [
    {
      "sha256": "00fe79…",         // file SHA-256; MLX folders use "mlx:<repo>" and "kind": "mlx"
      "size": 2740937888,
      "physical_copies": 1,        // 1 = every app shares one copy
      "last_used": 1795599372,     // Unix seconds (file access date), null if unknown
      "kept_for": null,            // set by `msh keep <model> --for "<app>"`
      "files": [
        { "app": "Ollama", "label": "hf.co/unsloth/Qwen3.5-4B-GGUF:Q4_K_M",
          "path": "/Users/…/.ollama/models/blobs/sha256-…", "shared": "Hardlink" }
      ]
    }
  ]
}
```

`app` is one of: Ollama, LM Studio, Hugging Face, Jan, GPT4All, Msty, AnythingLLM, oMLX, Your folder.
`shared` is `Hardlink`, `Clone`, `Symlink` or null (a separate copy).

**To use a model:** open any `path` read-only (GGUF file, or an MLX folder with `config.json` and
`*.safetensors`). To share it into your app's own folder without a second copy, hardlink it
(same APFS volume) or ask the user to run `msh link`.

**Or don't load it yourself:** point your OpenAI or Anthropic client at the msh router,
`http://127.0.0.1:11810/v1` (`/v1/models` lists what it can serve), and msh picks the engine.
