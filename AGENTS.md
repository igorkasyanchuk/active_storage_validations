# Active Storage Validations — Guide for AI Coding Agents

This is the codebase of the [active_storage_validations](https://github.com/igorkasyanchuk/active_storage_validations) gem: Active Model validators for Rails Active Storage attachments (presence, content type, size, dimensions, duration, aspect ratio, PDF pages, etc.).

It is a **gem**, not a Rails application. Specs boot a Combustion dummy app under `test/dummy/`.

## Architecture Overview

```
lib/active_storage_validations.rb          # Entry point + infer_file_field_accept / command_timeout / short_circuit config
lib/active_storage_validations/
  *_validator.rb                           # Validators (ActiveModel::EachValidator)
  base_comparison_validator.rb             # Shared comparison options (<, <=, >, >=, between, equal_to)
  asv_tool_check.rb                        # Tools the app's validators need (rake active_storage_validations:check)
  asv_attachable_adapter.rb                # Per-type wrappers for Blob / UploadedFile / Hash / File / Pathname / signed id
  shared/asv_*.rb                          # Shared concerns used by validators
  analyzer/                                # Media metadata extractors (image/video/audio/pdf)
  analyzer/content_type_analyzer/          # Spoofing sniffers: File + Magika backends
  extensors/                               # Blob metadata + Marcel helpers
  matchers/                                # Opt-in RSpec/Minitest matchers (consumer-facing)
  form_builder.rb                          # Infers HTML accept from content_type validators
  railtie.rb / engine.rb                   # Rails integration + locale loading
config/locales/*.yml                       # I18n error messages (all locales must stay in sync)
spec/                                      # RSpec suite (validators, matchers, analyzers, form_builder, integration)
test/dummy/                                # Combustion Rails app + per-validator models
gemfiles/                                  # Per-Rails-version Bundler Gemfiles (not Appraisal)
benchmark/                                 # Optional ips / require suite (not shipped in the gem)
docs/upgrade_to_*.md                       # Upgrade guides
```

**Key integration points** (`railtie.rb` / `engine.rb`):

- `Engine` registers the gem so `config/locales/*.yml` is on the I18n load path
- `Railtie` holds the initializers:
  - Includes `ActiveStorageValidations` into Active Record (so `validates :avatar, attached: true` resolves `AttachedValidator`), and extends it with `ASVShortCircuitable::ValidationOrder`
  - Prepends `FormBuilder` onto `ActionView::Helpers::FormBuilder`
  - Includes `ASVBlobMetadatable` on `ActiveStorage::Blob`

**Shared concerns** (`lib/active_storage_validations/shared/`):

| Module | Role |
|--------|------|
| `ASVActiveStorageable` | Attachment presence / attached files |
| `ASVAttachable` | Loop attachables/blobs; metadata validation path |
| `ASVAnalyzable` | Pick analyzer; cache results on blob custom metadata (`asv_*`) |
| `ASVCommandable` | Timed external commands with process-group kill (`command_timeout`) |
| `ASVErrorable` | `add_error` with `validator_type`, `filename`, resolved bounds; check / configuration options are not forwarded |
| `ASVOptionable` | Keep the validator check options (`AVAILABLE_CHECKS`) and evaluate their Procs |
| `ASVShortCircuitable` | Cheap validators first; the costly ones skip the files already refused (`short_circuit`) |
| `ASVSpoofingProtectable` | `spoofing_protection:` of `content_type`: sniff the file, compare declared and detected types |
| `ASVSymbolizable` | Map validator class → error symbol (`:content_type`, …) |
| `ASVLoggable` | `Rails.logger` helper used by analyzers |

**Analyzers** depend on optional system tools: ImageMagick or libvips, ffmpeg, poppler, the UNIX `file` command, and/or the [Google Magika](https://github.com/google/magika) CLI (content-type spoofing backends).

**Matchers** are not auto-loaded. Require them explicitly:

```ruby
require "active_storage_validations/matchers"
```

## Supported Versions (v4+)

- Ruby `>= 3.3` (CI also covers 3.4 and 4.0)
- Rails `>= 7.2` (7.0 and 7.1 dropped in v5)
- See `docs/upgrade_to_4.md`, `docs/upgrade_to_5.md` and the 5.0.0 section of `CHANGES.md`

### Behavior changes (v5)

Same Ruby support as v4, Rails 7.2+. The saved files of a `has_many_attached` are validated on every save, `errors.add` receives only the documented values (`ASVErrorable`; custom messages interpolating raw options raise), unbounded static `between:` / `dimension` `in:` ranges and non-exact `aspect_ratio` values raise at boot, empty `content_type` / `aspect_ratio` lists fail closed, `with_audio` fails closed on empty analyzer metadata, a failed spoofing analysis adds `content_type_analysis_failed`, invalid comparison / `limit` bounds, `with_audio` `with:` and `timeout:` values raise at boot (Proc results when evaluated), and a comparison Proc returning `nil` sets no bound. Migration steps: `docs/upgrade_to_5.md`. Do not soften these back to the 4.x behavior without a project decision.

### Short-circuit (v5)

`limit`, `size`, `total_size` and `content_type` run before the validators that read the file, which skip a file already refused. On by default, `ActiveStorageValidations.short_circuit = false` turns it off. The design rules are in `validators.mdc` § Short-circuit.

### FormBuilder `accept` inference (v4)

By default, `f.file_field :avatar` may render an HTML `accept` attribute derived from `content_type` validators.

- Disable globally: `ActiveStorageValidations.infer_file_field_accept = false`
- Disable per field: `f.file_field :avatar, infer_accept: false`
- Explicit `accept:` is never overridden

### Analyzer `command_timeout` (v4)

External analyzer commands (`ffprobe`, `pdfinfo`, `file`, `magika`, ImageMagick `identify`, libvips) default to a 10s deadline (`ActiveStorageValidations.command_timeout`). Override globally, via `configure`, or per validator with `timeout:`. Timeouts fail closed (existing validation errors) and emit `timeout.active_storage_validations`. Matcher: `#timeout`.

### Content-type spoofing backends (v4)

`content_type` `spoofing_protection` accepts `true` / `:file` (UNIX `file` CLI) or `:magika` (Google Magika CLI). Detected types are cached as `asv_content_type` plus `asv_content_type_backend`; switching backend re-analyzes. Legacy blobs with only `asv_content_type` are treated as the `:file` backend. Matcher: `#spoofing_protection` / `#spoofing_protection(:magika)`. Install Magika in any environment that uses `:magika` (CI installs the checksummed `cli/v1.1.0` linux tarball in `.github/workflows/main.yml`).

A missing `file` or `magika` binary raises `ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::CommandLineToolNotInstalledError` (shared ancestor; both backends resolve that constant).

### Matcher `#except_on` (v4)

Matchers support `#except_on` for Rails `:except_on` (available since Rails 8.0), e.g. `validate_attached_of(:avatar).except_on(:update)`. Specs that exercise it should guard for Rails < 8.0.

## Testing Commands

Default task is `rake spec` (RSpec, pattern `spec/**/*_spec.rb`).

### Local default Gemfile

The root `Gemfile` pins Rails for `bundle exec rake spec` without `BUNDLE_GEMFILE` (currently 8.1.x). Matrix pins live under `gemfiles/`.

```bash
bundle install
bundle exec rake spec
bundle exec rspec spec/validators/size_validator_spec.rb
bundle exec rubocop --parallel
```

Focus examples with `:focus` / `fit` / `fdescribe` (`filter_run_when_matching :focus` is enabled).

SimpleCov runs unless `NO_COVERAGE=1`. `minimum_coverage` is 50 locally so a targeted file still finishes; CI (`CI=true`) requires 90. The full suite is ~97%. CI uploads the coverage artifact from the Ruby 3.4 / Rails 8.1 / vips job.

### Multi-Rails testing via `BUNDLE_GEMFILE`

There is **no Appraisal gem**. Pin Rails with Gemfiles under `gemfiles/`:

```bash
BUNDLE_GEMFILE=gemfiles/rails_7_2.gemfile bundle
BUNDLE_GEMFILE=gemfiles/rails_8_0.gemfile bundle
BUNDLE_GEMFILE=gemfiles/rails_8_1.gemfile bundle
BUNDLE_GEMFILE=gemfiles/rails_next.gemfile bundle

BUNDLE_GEMFILE=gemfiles/rails_7_2.gemfile bundle exec rake spec
BUNDLE_GEMFILE=gemfiles/rails_8_0.gemfile bundle exec rake spec
BUNDLE_GEMFILE=gemfiles/rails_8_1.gemfile bundle exec rake spec
BUNDLE_GEMFILE=gemfiles/rails_next.gemfile bundle exec rake spec
```

### Image processors

CI runs both processors. Locally:

```bash
IMAGE_PROCESSOR=vips bundle exec rake spec
IMAGE_PROCESSOR=mini_magick bundle exec rake spec
```

`spec/rails_helper.rb` sets `config.active_storage.variant_processor` from `IMAGE_PROCESSOR` and disables Active Storage previewers (so CI does not need the `image_processing` gem). Unset locally: validators use libvips (ASV default) and both image-analyzer unit specs run. When `IMAGE_PROCESSOR` is set, examples tagged `image_processor: :vips` / `:mini_magick` for the other processor are excluded (not pending).

Live Magika examples are gated with `magika_cli_available?` (`FixtureFiles` in `spec/support/files.rb`); most Magika unit specs stub the CLI. Each Magika run loads its model (~2.5s): a group with many live examples uses `magika_batch(paths)` (`spec/support/magika_batch.rb`), which runs the real CLI once on all its fixtures and answers each analyzer call with that file's entry. Do not add per-example live Magika calls to the spoofing matrix (it took 7 of the suite's 8 minutes). Fixture IOs go through `open_fixture` / `register_fixture_io` and are closed after each example.

### Benchmarks

Optional metadata-validator performance suite under `benchmark/` (`benchmark-ips`, informational CI job). Install the `:benchmark` group, then:

```bash
bundle config set --local with benchmark
bundle install
bundle exec ruby benchmark/require.rb
IMAGE_PROCESSOR=vips bundle exec ruby benchmark/metadata_validators.rb
bundle exec ruby benchmark/image_processors.rb
```

See [`benchmark/README.md`](benchmark/README.md). Update [`benchmark/BASELINE.md`](benchmark/BASELINE.md) (and the libvips recommendation in `README.md` if the ratio changes) when changing analyzer / metadata hot paths.

## Verification

A task that changed Ruby files or `config/locales/` is not done until these pass:

```bash
bundle exec rubocop --parallel
bundle exec rake spec                                    # about 1 minute; a single spec file is enough while iterating
IMAGE_PROCESSOR=vips bundle exec rake spec               # with mini_magick too, when image analysis changed
```

- Report what was not run (other Rails gemfiles, the other image processor, live Magika): CI covers those after a push.
- Skip it on read-only turns and on `/commit`.
- One suite at a time: runs share a SQLite file (`.cursor/rules/spec.mdc` § Running the suite).

## Code Conventions

- `# frozen_string_literal: true` at the top of Ruby files
- RuboCop via `rubocop-rails-omakase` + `rubocop-rspec` (see `.rubocop.yml`); method length max 15
- `.rubocop_todo.yml` is empty and stays empty: fix the offense, never add a cop or an `Exclude` entry to it, and no new `# rubocop:disable` unless the user asks for that exact exclusion
- Out-of-scope problems found on the way are reported to the user, not fixed in the same change
- Shared modules are prefixed `ASV*`
- Validators define `ERROR_TYPES` (and often `METADATA_KEYS`); add errors through `ASVErrorable#add_error`
- Comparison validators inherit `BaseComparisonValidator` — prefer extending that over duplicating option parsing
- New / changed I18n keys must be updated in **every** file under `config/locales/` (`spec/global/locales_spec.rb` asserts keys and English interpolation placeholders)
- User-facing changes: update `README.md` and add an entry under Unreleased in `CHANGES.md`
- Breaking changes: also add/update `docs/upgrade_to_X.md`
- Spec conventions: see `.cursor/rules/spec-*.mdc` (validators, matchers, analyzers, integration)

## Common Contribution Workflows

### Changing a validator

1. Implement in `lib/active_storage_validations/<name>_validator.rb`
2. Reuse `shared/asv_*.rb` and/or `BaseComparisonValidator` when possible
3. Update specs under `spec/validators/` (prefer existing `shared_examples/` via `it_behaves_like`)
4. Update or add dummy models under `test/dummy/app/models/<validator>/`
5. If error types change, sync all locale files
6. If the public API changes, update README + CHANGES
7. Behavior or API changes almost always require updating the related matcher under `lib/active_storage_validations/matchers/` and its specs under `spec/matchers/`

### Changing a matcher

1. Implement under `lib/active_storage_validations/matchers/`
2. Inherit `BaseValidatorMatcher` (or `BaseComparisonValidatorMatcher`) and compose option concerns from `matchers/shared/` (e.g. `ASVAllowBlankable`, `ASVTimeoutable`, `ASVSpoofingProtectable`)
3. Add/update specs under `spec/matchers/`
4. Matchers filter errors using `validator_type` — keep that aligned with the validator
5. Comparison matchers must keep rejecting exclusive validators from inclusive chains (`matchers.mdc` § Comparison bounds)

### Changing analyzers / metadata

1. Analyzers live under `lib/active_storage_validations/analyzer/` (content-type sniffers under `analyzer/content_type_analyzer/`)
2. Results are cached on the blob via `ASVBlobMetadatable` as string keys `asv_*` (S3 metadata constraints). `blob.save!` runs only when the blob is already persisted; new blobs keep `asv_*` in memory until the record is saved
3. Blobs are treated as immutable: once metadata keys exist, re-analysis is skipped — except content-type spoofing, which also keys the cache on `asv_content_type_backend` (`file` vs `magika`)
4. Run specs with both `IMAGE_PROCESSOR=vips` and `IMAGE_PROCESSOR=mini_magick` when touching image analysis
5. Content-type sniffer changes usually need both `File` and `Magika` coverage under `spec/analyzers/content_type_analyzers/`
6. Missing-CLI errors must keep raising the shared `ContentTypeAnalyzer::CommandLineToolNotInstalledError`

### Finding related code

| Looking for… | Start here |
|--------------|------------|
| Validator behavior | `lib/active_storage_validations/<name>_validator.rb` |
| Shared attachable/blob loop | `shared/asv_attachable.rb` |
| Attachable type dispatch | `asv_attachable_adapter.rb` (`ASVAttachableAdapter`) |
| Analysis + caching | `shared/asv_analyzable.rb`, `extensors/asv_blob_metadatable.rb` |
| Content-type sniffers | `analyzer/content_type_analyzer/{file,magika}.rb` (`CommandLineToolNotInstalledError` on the parent) |
| Error / I18n options | `shared/asv_errorable.rb`, `config/locales/en.yml` |
| Form `accept` inference | `form_builder.rb` |
| Matcher API | `matchers.rb` + `matchers/<name>_validator_matcher.rb` |
| CI matrix truth | `.github/workflows/main.yml` |
| Dependabot | `.github/dependabot.yml` (root Gemfile + Actions; not `gemfiles/*.gemfile`) |
| Version constraints | `active_storage_validations.gemspec` |

## File Organization Principles

- `lib/` — production code only
- `spec/` — RSpec suite for the gem (validators, matchers, analyzers, form_builder, integration)
- `test/dummy/` — Combustion Rails app used by specs
- `benchmark/` — optional ips / require suite for metadata validators (not shipped in the gem)
- `gemfiles/` — Rails version matrix for local/CI runs
- `docs/` — upgrade guides for humans consuming the gem
- `AGENTS.md` — this file; agent-oriented contributor guidance (humans can use it too)
- `.cursor/rules/` — Cursor project rules (commit messages, pitfalls per layer, spec conventions); referenced from this file
- `.cursor/skills/` — Agent skills (e.g. `/commit`, `update-rails-matrix`); not shipped in the gem
- `CLAUDE.md` + `.claude/` — Claude Code bridge: glob table for `.cursor/rules/`, `/commit` wrapper delegating to `.cursor/skills/commit/`, `update-rails-matrix` symlinked from `.cursor/skills/`, shared permissions; conventions stay in `.cursor/rules/` and this file
- Do not invent an Appraisal setup; keep using `BUNDLE_GEMFILE=`
- `gemfiles/rails_X_Y.gemfile` floor Rails at the latest patch (`'~> 7.2.0', '>= 7.2.4'`) so a lock refresh cannot fall back to an older release; raise the floor when bumping a lock to a new patch
- Do not reintroduce a Minitest suite for the gem itself (consumer matchers may still support Minitest)

## Documentation

| Doc | Path |
|-----|------|
| User guide | `README.md` |
| Changelog | `CHANGES.md` |
| Upgrade to 2.x / 3.x / 4.x / 5.x | `docs/upgrade_to_2.md`, `docs/upgrade_to_3.md`, `docs/upgrade_to_4.md`, `docs/upgrade_to_5.md` |
| Commit messages | [`.cursor/rules/git.mdc`](.cursor/rules/git.mdc) (Conventional Commits; read when committing) |
| `/commit` skill | [`.cursor/skills/commit/SKILL.md`](.cursor/skills/commit/SKILL.md) (Claude Code wrapper: [`.claude/skills/commit/SKILL.md`](.claude/skills/commit/SKILL.md)) |
| Rails / Ruby test matrix updates | [`.cursor/skills/update-rails-matrix/SKILL.md`](.cursor/skills/update-rails-matrix/SKILL.md) (assess versions, bump gemfiles + CI) |
| Upstream releases to copy from | [`.cursor/skills/upstream-watch/SKILL.md`](.cursor/skills/upstream-watch/SKILL.md) (image_processing, Active Storage, Marcel, ruby-vips, mini_magick; state in `reviewed.yml`, checked after every `/commit`) |
| Claude Code bridge | [`CLAUDE.md`](CLAUDE.md) (which `.cursor/rules/` file to read per path) |
| Pitfalls per layer | [`validators.mdc`](.cursor/rules/validators.mdc), [`analyzers.mdc`](.cursor/rules/analyzers.mdc), [`matchers.mdc`](.cursor/rules/matchers.mdc) (see [Pitfalls](#pitfalls)) |
| Spec conventions | [`.cursor/rules/spec.mdc`](.cursor/rules/spec.mdc) (shared; named `subject`), plus [`spec-validators.mdc`](.cursor/rules/spec-validators.mdc), [`spec-matchers.mdc`](.cursor/rules/spec-matchers.mdc), [`spec-analyzers.mdc`](.cursor/rules/spec-analyzers.mdc), [`spec-integration.mdc`](.cursor/rules/spec-integration.mdc) |

## Git / commit messages

Use [`.cursor/rules/git.mdc`](.cursor/rules/git.mdc) for commit and PR title format. Do not infer style from `git log`. Slash `/commit` runs [`.cursor/skills/commit/SKILL.md`](.cursor/skills/commit/SKILL.md), which counts the subject's length instead of estimating it (72 characters, prefix included).

- **Never commit unless the user's own message asks for it** (`/commit`, "commit this"). Finishing the task, a branch or a PR is not approval. Never push without an explicit request.
- **Never create or switch a branch** unless the user asks: commit on the branch that is checked out.
- **This repository is public.** Nothing personal, no client or private project name, and no local path goes into a committed file, a commit message, an issue or a pull request.

## Pitfalls

Each layer's pitfalls are in its own rule. Read the matching file before editing these paths:

| Path | Rule |
|------|------|
| Validators, `shared/asv_{active_storageable,attachable,errorable,optionable,symbolizable}.rb`, `extensors/asv_marcelable.rb`, `form_builder.rb`, `config/locales/` | [`validators.mdc`](.cursor/rules/validators.mdc) |
| `analyzer.rb`, `analyzer/`, `asv_attachable_adapter.rb`, `asv_tool_check.rb`, `shared/asv_{analyzable,commandable,loggable}.rb`, `extensors/asv_blob_metadatable.rb`, `lib/tasks/` | [`analyzers.mdc`](.cursor/rules/analyzers.mdc) |
| `matchers.rb`, `matchers/` | [`matchers.mdc`](.cursor/rules/matchers.mdc) |
| `spec/` | [`spec.mdc`](.cursor/rules/spec.mdc) and the `spec-*.mdc` of the area |

A new pitfall goes in the rule of its layer, one bullet: what must hold, and what broke without it. Only those that hold for the whole gem stay here:

- Do not reintroduce Rails `< 7.2` or Ruby `< 3.3` support without an explicit project decision
- Do not auto-require matchers from the main gem entrypoint
- Do not re-enable Active Storage previewers in the dummy app without adding `image_processing`
- Railtie must not use `after: :load_config_initializers` (stack overflow; see comment in `railtie.rb`)
- Do not reintroduce a Minitest suite for the gem; keep consumer matcher docs for both RSpec and Minitest/shoulda
- Do not add `ActiveStorageValidations::Attachable` (or other short names that apps use as concerns). The gem module is included into Active Record, so `include Attachable` in an app model under this namespace would resolve to the gem constant. Use the `ASV*` prefix (`spec/global/active_storage_validations_spec.rb`)

## Read First When Contributing

1. `README.md` (Contributing section), `docs/upgrade_to_4.md` and `docs/upgrade_to_5.md`
2. `.cursor/rules/git.mdc` (commit / PR title format) and the rule of the layer you change (§ Pitfalls)
3. `lib/active_storage_validations.rb` + `railtie.rb`
4. A simple validator: `attached_validator.rb`
5. Comparison path: `base_comparison_validator.rb` + `size_validator.rb`
6. Shared core: `asv_attachable_adapter.rb`, `shared/asv_attachable.rb`, `shared/asv_analyzable.rb`, `shared/asv_errorable.rb`
7. Spoofing / sniffers: `content_type_validator.rb` + `analyzer/content_type_analyzer/`
8. `spec/rails_helper.rb` + one validator spec and its `shared_examples/`
9. `.github/workflows/main.yml`
