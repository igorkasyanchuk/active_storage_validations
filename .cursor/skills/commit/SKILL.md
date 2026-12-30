---
name: commit
description: >-
  Create a git commit for the current worktree changes using Conventional
  Commits and this repo's git rules. Use only when the user runs /commit or
  asks to commit. Do not use it because a task mentions a branch or a PR.
disable-model-invocation: true
---

# Commit

## Gate

Commit only when the user's own message asks for a commit (`/commit`, or a direct request such as "commit this").

This skill being attached is not approval. If the message also asks to implement, fix, add, or change something, ignore this skill. Do the work. Do not commit.

When the gate passes: create a git commit now. Do not ask for confirmation unless there is nothing to commit or secrets are involved.

## How the user invokes this

- Slash: `/commit` in Agent chat
- Invoke with slash **`/commit`** in the **current** Agent chat (do not start a new chat).
  - Cursor’s Agent input is a webview: keybindings cannot reliably type/submit into it (`type` goes to the editor instead). No Mac shortcut for auto-send `/commit` until Cursor exposes a prompt API that works from keybindings.

## Steps

1. Read `.cursor/rules/git.mdc`. It is not always applied. In parallel: `git status`, `git diff` (staged + unstaged). Do **not** run `git log` or infer message style from history.
2. Decide what belongs in **this** commit from the conversation / current task. Exclude unrelated dirty files (e.g. leftover docs, or files another session edited or staged). Never stage secrets (`.env`, `credentials.json`, `config/master.key`). This repository is public: nothing personal, no client name and no local path goes into a file or a message.
3. Stage the chosen paths with `git add`.
4. Draft the subject from `.cursor/rules/git.mdc` (including the scope glossary):
   - `type(scope): imperative description`
   - Types: `feat|fix|docs|style|refactor|test|chore|perf|build|ci`
   - Imperative, lowercase start, ≤ 72 chars, no trailing punctuation
   - The prefix counts: `fix(processable_file): ` alone is 23 characters, leaving 49 for the description. Detail goes in the body, not the subject.
5. **Count, do not estimate.** GitHub cuts a longer subject with "…". Check the subject with this command, on its own, before committing or amending. Never chain it with `git commit`:

```bash
subject='type(scope): description'; [ ${#subject} -le 72 ] && printf '%s' "$subject" | grep -Eq '^(feat|fix|docs|style|refactor|test|chore|perf|build|ci)(\([a-z_-]+\))?!?: [a-z].*[^.!?]$' && echo "OK (${#subject})" || echo "REWRITE (${#subject})"
```

   On `REWRITE`, shorten (drop words, or the scope) and run it again until it prints `OK`.
6. Commit on the checked-out branch, `master` included — never create or switch a branch unless the user asks. Commit with HEREDOC, using exactly the subject that printed `OK` (no `--no-verify`, no amend, no push, no git config):

```bash
git commit -m "$(cat <<'EOF'
type(scope): description

Optional body when the why is not obvious.

EOF
)"
```

7. If a hook fails, fix and create a **new** commit (do not amend).
8. Run `git status` and reply with the short hash + subject only.
9. Check the upstreams the gem copies from (it takes a few seconds and never fails the commit):

```bash
ruby .cursor/skills/upstream-watch/scripts/check_upstreams.rb --quiet
```

   It prints nothing when every upstream is up to date. Otherwise add its lines after the hash + subject and suggest `/upstream-watch`; do not start the review unasked.

## Out of scope

- Do not run the test suite or RuboCop: `/commit` is commit-only, verification belongs to the turn that made the change (`AGENTS.md` § Verification).
- Do not push unless the user explicitly asks in the same turn.
- Do not commit when the worktree has no relevant changes — say so briefly.
