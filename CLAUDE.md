# Claude Code — Active Storage Validations

This repo's conventions live in `AGENTS.md` and `.cursor/rules/`, shared with Cursor. This file does one thing: **make those rules reachable from Claude Code**, which has no `alwaysApply` / `globs` auto-attach.

Nothing here restates architecture, commands or pitfalls. `AGENTS.md` is canonical for the gem, and each `.cursor/rules/*.mdc` is canonical for its area — **if this file ever disagrees with them, they win.**

## Read first, every coding turn

`AGENTS.md` is the project guide (architecture, supported versions, test commands, conventions, gem-wide pitfalls). If it is not already in your context, read it before the first edit:

```bash
cat AGENTS.md
```

`.cursor/rules/git.mdc` is the commit message format. The commit skill reads it (see `/commit` below); read it yourself before drafting a PR title.

## Read before touching a path

Claude Code does not auto-attach by glob. Read the matching rule **before** editing that path — this table is the `globs:` frontmatter, inverted:

| Path you're about to edit | `cat .cursor/rules/…` |
|---|---|
| `lib/active_storage_validations/*_validator.rb`, `lib/active_storage_validations/shared/asv_{active_storageable,attachable,errorable,optionable,short_circuitable,spoofing_protectable,symbolizable}.rb`, `lib/active_storage_validations/extensors/asv_marcelable.rb`, `lib/active_storage_validations/form_builder.rb`, `config/locales/**` | `validators.mdc` |
| `lib/active_storage_validations/analyzer.rb`, `lib/active_storage_validations/analyzer/**`, `lib/active_storage_validations/asv_{attachable_adapter,tool_check}.rb`, `lib/active_storage_validations/shared/asv_{analyzable,commandable,loggable}.rb`, `lib/active_storage_validations/extensors/asv_blob_metadatable.rb`, `lib/tasks/**` | `analyzers.mdc` |
| `lib/active_storage_validations/matchers.rb`, `lib/active_storage_validations/matchers/**` | `matchers.mdc` |
| `spec/**/*.rb` | `spec.mdc` |
| `spec/validators/**/*.rb` | `spec.mdc` + `spec-validators.mdc` |
| `spec/matchers/**/*.rb` | `spec.mdc` + `spec-matchers.mdc` |
| `spec/analyzers/**/*.rb` | `spec.mdc` + `spec-analyzers.mdc` |
| `spec/**/integration/**/*.rb` | `spec.mdc` + `spec-integration.mdc` |
| drafting a commit message or PR title | `git.mdc` |

Several rows can match at once (`spec/validators/integration/…` reads `spec.mdc`, `spec-validators.mdc` and `spec-integration.mdc`) — read all of them. A validator change usually reaches its matcher: read `matchers.mdc` too.

## Cursor mechanics → Claude Code equivalents

| `.cursor/…` says | Here it means |
|---|---|
| `@`-mention a rule | `cat` that file before writing code |
| "Slash `/commit` in Agent chat" / webview and keybinding notes | `/commit` works natively here (`.claude/skills/commit/`) |
| `.cursor/skills/<name>/SKILL.md` | `.claude/skills/<name>/SKILL.md` wraps it and delegates to the Cursor file |

## Non-negotiables

Shortlist only — each is spelled out in the file named, which is the authority.

1. **RuboCop and the suite pass before reporting done**, whenever this turn changed Ruby files or `config/locales/`. (`AGENTS.md` § Verification)
2. **Never `git commit` unless the user's own message asks for it**, and never push without an explicit request. (`AGENTS.md` § Git / commit messages, `git.mdc`)
3. **Never create or switch a branch unless the user asks** — commit on the checked-out branch, `master` included. This overrides Claude Code's "if on the default branch, branch first" default.
4. **This repository is public**: nothing personal, no client or private project name, no local path in a file, commit, issue or pull request. (`AGENTS.md` § Git / commit messages)
5. **`.rubocop_todo.yml` stays empty** — fix the offense. (`AGENTS.md` § Code Conventions)
6. **A user-facing change updates `README.md` and `CHANGES.md`**, and every locale file when a key changes. (`AGENTS.md` § Code Conventions)
7. **Never commit secrets** — `.env`, credentials, RubyGems keys.

## Slash commands

`/commit` → `.claude/skills/commit/` delegates to `.cursor/skills/commit/SKILL.md` + `.cursor/rules/git.mdc`. Same behaviour as Cursor, same gate. Its last step runs the upstream check below.

**Every commit goes through that skill.** When the user answers "Commit" to a commit question (a `wrap_up` reply button, or typed), or otherwise asks to commit, the first tool call is `Skill` with `commit` — never `git add` / `git commit` by hand. To offer a commit, `wrap_up` asks one question with a reply button labelled `Commit`.

`/update-rails-matrix` → `.claude/skills/update-rails-matrix` is a symlink to the Cursor skill: Ruby / Rails versions, gemfiles and the CI matrix.

`/upstream-watch` → `.claude/skills/upstream-watch/` delegates to `.cursor/skills/upstream-watch/SKILL.md`: new releases and advisories of image_processing, Active Storage, Marcel, ruby-vips and mini_magick since the last review (`reviewed.yml`), and what this gem should copy.

## Keeping both tools in sync

- Change a convention in `.cursor/rules/` or `AGENTS.md`, never only here.
- Adding a rule with `globs:` → add its row to the table above.
- A new rule goes in `AGENTS.md` or the matching `.cursor/rules/*.mdc`, never in Claude's memory.
- Adding a Cursor skill → add a thin wrapper under `.claude/skills/` that `cat`s it, like `commit`.
