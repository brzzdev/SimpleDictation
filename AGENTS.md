# SimpleDictation

- Build and test through the `just` recipes (`just --list`)
- Add modules and dependencies in `Package.swift`, and change the app target in `Project.swift`; Tuist generates the Xcode project
- Run `just tools` in a new clone, and again when `lefthook.yml` changes its list of hooks

## Agent skills

### Issue tracker

Issues live in this repo's GitHub Issues, driven by `gh`. See `docs/agents/issue-tracker.md`.

### Triage labels

The five canonical roles, each label string equal to its name. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
