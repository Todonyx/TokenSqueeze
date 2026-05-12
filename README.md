# Token-Squeeze

Five VS Code Copilot agents designed to minimize token usage through shared research caching, model-right-sizing, slim prompts, compressed handoffs, and a decisions log.

## Agents

| Agent | Model | Role |
|---|---|---|
| 🗂 Orchestrator | Claude Haiku 4.5 | Route, phase, spawn — never implement |
| 📋 Planner | Claude Sonnet 4.6 | Research → plan → write decisions |
| 🔍 Researcher | Claude Haiku 4.5 | External lookups → cache writer (≤400 tokens) |
| 🎨 Designer | Claude Sonnet 4.6 | UI/UX scoped to design files only |
| 💻 Coder | GPT-5.3-Codex | Code only — reads cache, never fetches |

## Setup

1. Open this folder in VS Code
2. Agents are automatically available in Copilot Chat (`@Orchestrator`, `@Planner`, etc.)
3. `.research/` is created at runtime and gitignored

## NuGet Type Extractor (CLI Skill)

Pre-populate the cache with type info for all installed NuGet packages:

```
# In Copilot CLI
extract nuget types
```

Or ask the Researcher agent about a specific package — it will run the extractor automatically on a cache miss.

## .research/ Structure

```
.research/
  libs/       ← web-fetched library doc summaries
  codebase/   ← codebase analysis snapshots
  nuget/      ← locally extracted NuGet type info
  decisions.md
  context.md
```

Each file uses standard frontmatter: `topic`, `type`, `fetched`, `source`, `token-count`.
