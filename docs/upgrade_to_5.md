# Upgrading to 5.x

**TL;DR: most applications bump the gem and keep the same code.**

- Rails 7.2 or later (7.0 and 7.1 are dropped), same Ruby (`>= 3.3`) as 4.x. One new system requirement: `content_type` `spoofing_protection` with the default `:file` backend needs `file` 5.26 (2016) or later, see [below](#file-526-for-spoofing_protection)
- No validator, option, matcher method, or I18n key was renamed or removed. One syntax changed: `dimension` `min:` / `max:` take a width and a height instead of a Range ([how to rewrite it](#dimension-min--max-take-a-width-and-a-height))
- The other breaking changes are edge cases: custom messages interpolating undocumented options, options that already crashed at runtime or were silently ignored, empty authorized lists, and analysis failures that now fail closed
- Most fixes found while preparing 5.0 already shipped in 4.2.0. Coming from 4.2, only the breaking changes below and the few v5-only changes apply; coming from 4.1 or earlier, also read [Fixes that can change validation results](#fixes-that-can-change-validation-results)

## Do I need to change anything?

Go through this table. If no row matches, you are done.

| If your app… | Then… | Details |
| --- | --- | --- |
| Runs Rails 7.0 or 7.1 | Upgrade to Rails 7.2+, or stay on 4.2 | [Rails 7.2 or later](#rails-72-or-later) |
| Uses `dimension: { min: 800..600 }` or `dimension: { max: 1200..900 }` | Write `min: { width: 800, height: 600 }` | [`dimension` `min` / `max`](#dimension-min--max-take-a-width-and-a-height) |
| Validates a `has_many_attached` with `content_type`, `dimension`, `aspect_ratio`, `duration`, `pages`, `processable_file` or `with_audio` | [Look for saved files](#saved-files-of-a-has_many_attached-are-validated) that break a rule before you deploy | [Saved files validated](#saved-files-of-a-has_many_attached-are-validated) |
| Has a custom `message:` (or a gem I18n key overridden in your locales) interpolating a raw option such as `%{less_than}` | Use the documented value (`%{max}`, `%{min}`, `%{exact}`, …) | [Options no longer forwarded](#validator-options-are-no-longer-forwarded-to-errorsadd) |
| Reads raw options (`less_than_or_equal_to`, `width`, …) from `errors.details` | Read the documented value, or the option from the model | [Options no longer forwarded](#validator-options-are-no-longer-forwarded-to-errorsadd) |
| Passes an endless / beginless Range (`between: 1.kilobyte..`, `width: { in: 100.. }`) | Use a single-bound option | [Unbounded ranges](#unbounded-between--dimension-ranges) |
| Passes an empty `content_type` / `aspect_ratio` list (`[]`, or a Proc that can return `[]`) | Remove the validator, or expect every file to be rejected | [Empty lists](#empty-content_type--aspect_ratio-lists-fail-closed) |
| Declares a malformed `dimension` option (`width: { minimum: 1000 }`, `width: 100..200`, `min:` / `max:` together with `width:` / `height:`) | Fix the option | [Malformed `dimension` options](#malformed-dimension-options-raise-at-boot) |
| Uses an `aspect_ratio` value that is not an exact `is_x_y` (`:is_16_9square`) | Fix the typo | [Strict `aspect_ratio`](#aspect_ratio-options-are-validated-strictly) |
| Passes a non-numeric or negative comparison / `limit` bound, a reversed `between:` range, `with_audio: { with: "no" }`, or a `timeout:` of `0` or a Proc (statically or from a Proc) | Fix the option | [Invalid options raise](#invalid-options-raise) |
| Has a `size` / `total_size` / `duration` / `pages` Proc that can return `nil` | Nothing if `nil` means "no bound"; otherwise return a real bound | [Comparison Procs returning `nil`](#comparison-procs-returning-nil-set-no-bound) |
| Runs Rails older than 7.2.3.2 / 8.0.5.1 / 8.1.3.1 with libvips (`variant_processor = :vips`) and validates `dimension` / `aspect_ratio` of SVG, BMP, ICO, PSD, JPEG 2000, JPEG XL, Netpbm or camera RAW files | Upgrade Rails, or block untrusted loaders and re-enable the ones you need | [Untrusted libvips loaders](#untrusted-libvips-loaders-are-skipped) |
| Uses `with_audio: { with: false }` where `ffprobe` may be missing | Install `ffmpeg` wherever validations run | [`with_audio` fails closed](#with_audio--with-false--fails-closed) |
| Uses `spoofing_protection: true` (or `:file`) on a system whose `file` is older than 5.26 (CentOS 7, Amazon Linux 2; check `file --version`) | Upgrade `file`, point `ActiveStorage.paths[:file]` at a newer one, or use `:magika` | [`file` 5.26+](#file-526-for-spoofing_protection) |
| Uses `content_type` `spoofing_protection` | Nothing, unless real uploads start failing as `content_type_spoofed` | [Sibling types rejected](#spoofing_protection-rejects-sibling-types) |
| Matches on `:content_type_spoofed`, or overrides that locale key | Also handle `:content_type_analysis_failed` | [`content_type_analysis_failed`](#content_type_analysis_failed-error) |
| Has specs or code expecting the errors of `dimension`, `duration`, … on a file that `size`, `limit`, `total_size` or `content_type` also refuses | Expect the cheap error only, or set `short_circuit` to `false` | [A refused file is no longer read](#a-refused-file-is-no-longer-read) |
| Has specs asserting the English wording of `duration` errors in a non-English locale | Update the expected strings | [Localized duration values](#localized-duration-values) |
| Uses `duration: { equal_to: … }` on real uploads, or asserts `duration` error strings | Use a `between:` range; expect millisecond values ("5.029 seconds") | [Millisecond durations](#duration-is-compared-to-the-millisecond) |
| Has matcher specs on an attribute without that validator, relying on a matcher's side effects on the subject, or asserting a matcher description / failure message | Fix the spec | [Matchers](#matchers-require-a-validator-and-leave-the-subject-unchanged) |

Optional, ops only: three analyzer fixes change cached metadata, so blobs analyzed under 4.x can be re-analyzed. See [Already-analyzed blobs](#already-analyzed-blobs-optional).

## Breaking changes

### Rails 7.2 or later

**Who is affected?** Applications on Rails 7.0 or 7.1. The Rails team stopped fixing security issues in them in April and October 2025.

Bundler does not install 5.x on those versions: it keeps 4.2, which holds every fix of this release that is not a breaking change. Upgrade Rails first, then the gem.

### `dimension` `min` / `max` take a width and a height

**Who is affected?** Applications passing a Range to `min:` or `max:` directly in `dimension` (not inside `width:` / `height:`), or a Proc returning one. 4.2 logs a deprecation warning for each of them.

**What changed.** `dimension: { min: 800..600 }` meant a width of at least 800 and a height of at least 600, but reads as "between 800 and 600". A Range now raises `ArgumentError` when the class loads (from `valid?` when a Proc returns it), and the message gives the replacement.

**How to fix.** The first number of the Range is the width, the second the height:

```ruby
# 4.x
validates :avatar, dimension: { max: 256..256 }
validates :photo, dimension: { min: 800..600, max: 1200..900 }
validates :cover, dimension: { max: ->(record) { record.max_width..record.max_height } }

# 5.x (also works on 4.2)
validates :avatar, dimension: { max: { width: 256, height: 256 } }
validates :photo, dimension: { min: { width: 800, height: 600 }, max: { width: 1200, height: 900 } }
validates :cover, dimension: { max: ->(record) { { width: record.max_width, height: record.max_height } } }
```

The rule, the error types, the messages and their `%{width}` / `%{height}` stay the same. To get one error per dimension instead, use `width: { max: 256 }, height: { max: 256 }`.

The surest way to find them all is to run your app on 4.2 first and read its deprecation warnings. This finds the most common ones:

```sh
git grep -nE 'dimension: *\{ *(min|max): *[^{ ]' app
```

### Saved files of a `has_many_attached` are validated

**Who is affected?** Applications with a `has_many_attached` whose saved files break one of its `content_type`, `dimension`, `aspect_ratio`, `duration`, `pages`, `processable_file` or `with_audio` rules. These are usually files saved before the rule was added or tightened, or while its condition (`if: :published?`) was not met.

**What changed.** Those validators only checked the files of a `has_many_attached` when one was added. They now check them on every save, as they already did for a `has_one_attached`, and as Rails validators do for any attribute. A record keeping a file that breaks a rule can no longer be saved, even when only its title changes. `size`, `total_size` and `limit` already worked that way.

**How to find the attributes concerned.** Run this script in a console connected to your production data, **before upgrading** (it also works on 5.x):

```ruby
Rails.application.eager_load!
files_only = %i[content_type dimension aspect_ratio duration pages processable_file with_audio]
report = Hash.new { |hash, key| hash[key] = [] }

# Rails touches a record when the gem stores an analysis on one of its files.
ActiveRecord::Base.no_touching do
  ActiveRecord::Base.descendants.reject(&:abstract_class?).each do |model|
    model.reflect_on_all_attachments.select { |attachment| attachment.macro == :has_many_attached }.each do |attachment|
      name = attachment.name
      next if model.validators_on(name).none? { |validator| validator.class.name.start_with?("ActiveStorageValidations::") }

      ids = ActiveStorage::Attachment.where(name: name, record_type: model.polymorphic_name).distinct.pluck(:record_id)
      model.where(model.primary_key => ids).find_each do |record|
        next unless record.instance_of?(model) # single table inheritance

        # Nothing is saved: assigning the saved files again makes 4.x validate them.
        record.public_send("#{name}=", record.public_send(name).blobs.to_a)
        record.valid?
        record.errors.where(name).each do |error|
          validator = error.options[:validator_type]
          report["#{model.name}##{name} (#{validator}: #{error.type})"] |= [ record.id ] if files_only.include?(validator)
        end
      end
    end
  end
end

report.each { |rule, record_ids| puts "#{rule}: #{record_ids.size} record(s), e.g. #{record_ids.first(5).join(", ")}" }
puts "Nothing to do" if report.empty?
```

An empty report means nothing changes for you. Otherwise each line names an attribute, the rule its files break, and the records to look at. Good to know before running it:

- It saves none of your records (nor their `updated_at`), but the gem stores its analysis on the blobs, as any validation does. A file never analyzed before is downloaded once, so on a large table run it from a background job or on a copy of the data
- It runs in the default validation context: a rule with `on: :publish` is not checked unless you pass it (`record.valid?(:publish)`)
- `attachment_missing` means that the file is gone from the storage service

**How to fix.** Fix or remove the files, or keep the 4.x behavior for the attributes listed, by validating their files only when they change:

```ruby
validates :photos, content_type: :png, if: -> { attachment_changes.key?("photos") }
```

### A refused file is no longer read

**Who is affected?** Specs, or code, expecting several errors on one file: a cheap one (`limit`, `size`, `total_size`, `content_type`) and one that needs to read the file (`dimension`, `aspect_ratio`, `duration`, `with_audio`, `pages`, `processable_file`, `spoofing_protection`).

**What changed.** The cheap validators run first, whatever the order they are declared in, and a file they refuse is not downloaded nor analyzed. The same records are valid or invalid, but a refused file shows fewer errors, and the cheap ones come first:

```ruby
validates :avatar, dimension: { width: { max: 2000 } }, content_type: :png

# A PDF as avatar
# 4.x: "Avatar is not a valid media file", "Avatar has an invalid content type…"
# 5.x: "Avatar has an invalid content type…"
```

Three rare setups are worth a look:

- A `validate` method declared **between** the gem's validators of an attribute that reads their errors: the costly ones may now run after it. Declare it last
- A costly validator with `strict: true`: when a cheap one refuses the file, the record gets its error instead of the exception
- Code that deletes the error of a cheap validator during the validation, to accept the file anyway: the other rules were not checked on that file. Put the exception in the `if:` of the validator instead

**How to fix.** Update the expected errors, or keep every validator running:

```ruby
# config/initializers/active_storage_validations.rb
ActiveStorageValidations.short_circuit = false
```

### Validator options are no longer forwarded to `errors.add`

**Who is affected?** Only custom messages interpolating a raw option, and code reading those options from `errors.details`. The documented values (`%{min}`, `%{max}`, `%{exact}`, `%{file_size}`, `%{width}`, `%{height}`, `%{length}`, `%{count}`, `%{authorized_human_content_types}`, `%{filename}`, … — see each validator's "Error messages (I18n)" README section) are unchanged, as are `validator_type` and `filename` in `errors.details`.

**What changed.** Up to 4.x, every option given to a validator (except `with:` / `in:`) was passed along to `errors.add`. `errors.details` therefore carried Procs and Ranges (and could not be serialized as JSON), configuration such as `timeout:` and `spoofing_protection:` leaked into the I18n interpolation arguments, and custom messages could interpolate raw options that were never documented.

Version 5 aligns with Rails' built-in validators (`LengthValidator::RESERVED_OPTIONS`, `NumericalityValidator#filtered_options`): the check options (`less_than:`, `greater_than_or_equal_to:`, `between:`, `equal_to:`, `width:`, `height:`, `min:`, `max:`, `with:`, `in:`, …) and the gem configuration (`timeout:`, `spoofing_protection:`) never reach `errors.add`. Rails' own options (`message:`, `if:`, `on:`, `strict:`, …) are handled by Rails as before.

**How to fix: custom messages.** Messages (inline `message:` or overridden gem I18n keys) interpolating a raw option used to work by accident. They now raise `I18n::MissingInterpolationArgument` when rendered (`errors.full_messages`, `errors.messages`, form error helpers):

```ruby
# 4.x: rendered "must be at most 2048 bytes"
# 5.x: raises I18n::MissingInterpolationArgument (:less_than_or_equal_to)
validates :avatar, size: { less_than_or_equal_to: 2.kilobytes, message: "must be at most %{less_than_or_equal_to} bytes" }

# 5.x: use the documented value
validates :avatar, size: { less_than_or_equal_to: 2.kilobytes, message: "must be at most %{max}" }
```

| Validators | Raw option (no longer available) | Use instead |
| --- | --- | --- |
| `size`, `total_size`, `duration`, `pages` | `%{less_than}`, `%{less_than_or_equal_to}` | `%{max}` |
| | `%{greater_than}`, `%{greater_than_or_equal_to}` | `%{min}` |
| | `%{between}` | `%{min}` and `%{max}` |
| | `%{equal_to}` | `%{exact}` |
| `dimension` | `%{width}` / `%{height}` / `%{min}` / `%{max}` as declared (Hash or Range) | the resolved values each message documents: `%{min}` / `%{max}` for `*_not_included_in`, `%{length}` for `*_not_equal_to` and `*_than_or_equal_to`, `%{width}` / `%{height}` for `dimension_min_not_included_in` / `dimension_max_not_included_in` |
| `content_type`, `aspect_ratio` | `%{with}` / `%{in}` | already not forwarded in 4.x — nothing to change |
| all validators | `%{timeout}`, `%{spoofing_protection}` | configuration, never meant for messages |

Find candidates with:

```sh
git grep -nE '%\{(less_than|greater_than|between|equal_to|timeout|spoofing_protection)' app config
```

**How to fix: `errors.details`.**

```ruby
record.errors.details[:avatar].first

# 4.x
# => { error: :file_size_not_less_than_or_equal_to, less_than_or_equal_to: 2048, validator_type: :size,
#      min: nil, exact: nil, max: "2 KB", file_size: "5 KB", filename: "file_5ko" }

# 5.x
# => { error: :file_size_not_less_than_or_equal_to, validator_type: :size,
#      min: nil, exact: nil, max: "2 KB", file_size: "5 KB", filename: "file_5ko" }
```

Read the documented value instead (`max` here), or the option itself from the model: `User.validators_on(:avatar).grep(ActiveStorageValidations::SizeValidator).first.options[:less_than_or_equal_to]`.

### Unbounded `between:` / dimension ranges

**Who is affected?** Only apps that already crashed on the first invalid file (or on the first `valid?` for unbounded dimension ranges). A bounded `between: 1.kilobyte..5.megabytes` is unchanged.

**What changed.** `size`, `total_size`, `duration` and `pages` used to accept endless / beginless ranges (`between: 1.kilobyte..`). The comparison itself worked, but building the error message for the first invalid file raised `RangeError`. The same applied to `dimension` `width` / `height` `{ in: }`, which raised `RangeError` from `Range#min` / `#max` on the first `valid?`. Such options now fail fast at boot:

```
ArgumentError: You must pass a Range with both bounds to :between (use :greater_than_or_equal_to or :less_than_or_equal_to for a single bound)
```

**How to fix.** Use a single-bound option:

```ruby
# 4.x: loaded, RangeError on the first invalid file
validates :avatar, size: { between: 1.kilobyte.. }
validates :video, duration: { between: ..5.minutes }
validates :photo, dimension: { width: { in: 100.. } }

# 5.x
validates :avatar, size: { greater_than_or_equal_to: 1.kilobyte }
validates :video, duration: { less_than_or_equal_to: 5.minutes }
validates :photo, dimension: { width: { min: 100 } }
```

Ranges returned by Procs are not checked at boot (Procs bypass `check_validity!`). They no longer raise either, but prefer a single-bound option there too so the error message gets a real bound.

### Malformed `dimension` options raise at boot

**Who is affected?** Only `dimension` options the validator ignored, misread or crashed on. Every form documented in the README is unchanged.

**What changed.** `check_validity!` only checked that `width`, `height`, `min` or `max` was present. These options now raise `ArgumentError` at boot:

| Option | 4.x | 5.x |
| --- | --- | --- |
| `width: { minimum: 1000 }`, `width: {}` (no `:min` / `:max` / `:in`) | Loaded, validated nothing: every file accepted | Raises |
| `width: { in: 100..200, max: 300 }` | `:in` won, `:max` ignored | Raises |
| `width: 100..200` (Range without `in:`) | Compared as an exact width: every file rejected | Raises |
| `width: { min: 100..200 }` | `ArgumentError` from `valid?` | Raises |
| `width: nil`, `max: nil` | Loaded, validated nothing | Raises |
| `min: 100..100, width: { max: 500 }` | `width` bounds silently dropped | Raises |
| `min: 100..100, width: 150` | `NoMethodError` from `valid?` | Raises |

**How to fix.**

```ruby
# 4.x: loaded, accepted every file
validates :photo, dimension: { width: { minimum: 1000 } }
# 4.x: loaded, rejected every file
validates :photo, dimension: { width: 100..200 }
# 4.x: loaded, ignored the width max
validates :photo, dimension: { min: 100..100, width: { max: 500 } }

# 5.x
validates :photo, dimension: { width: { min: 1000 } }
validates :photo, dimension: { width: { in: 100..200 } }
validates :photo, dimension: { width: { min: 100, max: 500 }, height: { min: 100 } }
```

Values returned by Procs (`width: -> { … }`, `min: -> { … }`) cannot be checked at boot. They are checked the same way when the Proc is evaluated, and raise the same `ArgumentError` from `valid?`: a Proc returning `{ minimum: 1000 }` used to accept every file, and a Range was compared as an exact width (every file rejected). A Proc returning `nil` sets no bound, and a Proc may return a one-sided range.

### Empty `content_type` / `aspect_ratio` lists fail closed

**Who is affected?** Only `with: []` / `in: []`, or a Proc that can return an empty list.

**What changed.** A static empty list (`content_type: { with: [] }`, `aspect_ratio: { in: [] }`) now raises `ArgumentError` at boot. A Proc that returns `[]` (or `nil`) used to skip the validator and accept every file; it now rejects the attachment (`content_type_invalid` / `aspect_ratio_invalid`).

**How to fix.** Treat an empty Proc result as "nothing is authorized", like Rails `inclusion: { in: [] }`. If you meant "accept anything" in some cases, make the validator conditional (`if:` / `unless:`) instead of returning `[]`.

### `aspect_ratio` options are validated strictly

**Who is affected?** Only a typo or extra suffix on an `is_x_y` option.

**What changed.** `ASPECT_RATIO_REGEX` was not anchored, so options such as `:is_16_9_extra` or `:is_16_9square` passed `check_validity!` and were silently validated as `16:9`. Only the named ratios (`:square`, `:portrait`, `:landscape`) and exact `is_<width>_<height>` values (`:is_16_9`, `"is_4_3"`) are accepted now; anything else raises `ArgumentError` at boot with the accepted formats.

**How to fix.**

```ruby
# 4.x: loaded and behaved like :is_16_9
validates :avatar, aspect_ratio: :is_16_9square

# 5.x
validates :avatar, aspect_ratio: :is_16_9
```

### `with_audio: { with: false }` fails closed

**Who is affected?** Environments where `ffprobe` is missing (CI, development machines, slim production images) with a model using `with_audio: { with: false }`. With [untrusted libvips loaders](#untrusted-libvips-loaders-are-skipped), one of the two breaking cases that can turn a passing upload into a rejection without a misconfigured option.

**What changed.** Empty analyzer metadata means the file could not be analyzed at all: `ffprobe` is not installed or [timed out](../README.md#configuration), the file is unreadable, or its media type is unsupported. In 4.x that empty result was read as "no audio track", so `with_audio: { with: false }` accepted every such file (and `with: true` reported `audio_missing`). Both now add `media_metadata_missing`, like `dimension`, `duration`, `aspect_ratio`, `pages` and `processable_file` do. Images and PDFs are still treated as having no audio track.

**How to fix.** Install `ffmpeg` (which ships `ffprobe`) wherever validations run, raise the per-validator `timeout:` if large videos time out, and update specs that expected `audio_missing` for unanalyzable files. The `validate_with_audio_of` matcher is unchanged.

### Untrusted libvips loaders are skipped

**Who is affected?** Apps on Rails older than 7.2.3.2, 8.0.5.1 or 8.1.3.1, analyzing images with libvips (`config.active_storage.variant_processor = :vips`), whose `dimension` / `aspect_ratio` validators get files only an untrusted loader opens: SVG, BMP / ICO / PSD and anything else libvips hands to ImageMagick, JPEG 2000, JPEG XL, Netpbm, camera RAW, FITS. JPEG, PNG, GIF, WebP, TIFF, HEIF and AVIF are not affected.

**What changed.** libvips flags those loaders as unfuzzed: only safe on trusted content. Rails 7.2.3.2+ / 8.0.5.1+ / 8.1.3.1+ and image_processing 2.0+ call `Vips.block_untrusted(true)`; older Rails do not, and validation analyzes the raw upload before anything else reads it. The gem now skips those loaders itself, file by file, without changing your app's setting. Those files get no metadata, as on a recent Rails: `dimension` / `aspect_ratio` add `media_metadata_missing`, and `processable_file` excuses them from their leading bytes (a broken BMP with a valid header passes it, as on a recent Rails).

**How to fix.** Upgrade Rails to a patch that blocks these loaders itself. To keep validating one of these formats, block them all and re-enable that loader in an initializer, as on a recent Rails; once blocking is on, the gem uses the loaders your app allows:

```ruby
Vips.block_untrusted(true)
Vips.block("VipsForeignLoadSvg", false) # keep SVG
```

### `spoofing_protection` rejects sibling types

**Who is affected?** Apps using `content_type` `spoofing_protection` whose users upload files that `file` / `magika` identify as a *sibling* of the declared type. This closes a hole: it is the one breaking change that turns an accepted upload into a rejection on purpose.

**What changed.** The declared and detected types were compared after adding the Marcel parents of both, so any two types sharing a parent matched:

| Declared | Detected | 4.x | 5.x |
| --- | --- | --- | --- |
| `text/csv` | `text/x-php` (a PHP script named `data.csv`) | Accepted (both `text/plain` children) | `content_type_spoofed` |
| `application/vnd.openxmlformats-officedocument.wordprocessingml.document` (DOCX) | `application/java-archive` | Accepted (both `application/zip`) | `content_type_spoofed` |
| `application/msword` | `application/vnd.ms-excel` | Accepted (both `application/x-tika-msoffice`) | `content_type_spoofed` |
| `text/csv` | `text/plain` | Accepted | Accepted (ancestor) |
| DOCX / XLSM | `application/zip` | Accepted | Accepted (ancestor, at any depth) |

The types now match only when they are the same, Marcel aliases of each other (Marcel 2), the audio / video flavors of one container (`audio/ogg` / `video/ogg`, `audio/webm` / `video/webm`), or when one is an ancestor of the other in `Marcel::TYPE_PARENTS`.

The gem's suite checks this against real uploads with both backends: genuine files of 50 common formats (also declared with the variants browsers send, such as `image/pjpeg`, `audio/wav` or `application/x-zip-compressed`), and PHP, HTML, shell, Python, SVG-with-script, Windows / Linux executable and JAR payloads uploaded as 15 common formats. A file whose real type is a more specific kind of the declared one is still accepted: a PHP or SVG file uploaded as `.txt` is plain text, a JAR uploaded as `.zip` is a ZIP. With `:file`, a JAR uploaded as `.docx` / `.xlsx` is still accepted (libmagic reports it as `application/zip`); `:magika` tells them apart.

Magika misidentifies a few genuine formats (HEIC as `video/mp4`, HTML as `text/plain`, AVI / WMV / AAC as `application/octet-stream`), so `spoofing_protection: :magika` rejects them, as it did in 4.x. Use `:file` for those formats.

**How to fix.** Nothing for genuine files sniffed as their own type or a less specific one. If a real format is sniffed as a sibling of what browsers declare for it, make one a parent of the other in an initializer (`Marcel::MimeType.extend "detected/type", parents: %w[declared/type]`) and please open an issue so the gem ships the link; or try the other backend (`spoofing_protection: :magika` / `:file`).

### `content_type_analysis_failed` error

**Who is affected?** Only code that matches the error type, and locale files that override `content_type_spoofed`. The file is still rejected.

**What changed.** With `spoofing_protection`, a spoofing analysis that produced nothing (`file` / `magika` command timed out, unsupported file, invalid CLI output) used to be reported as `content_type_spoofed`, as if the file had been analyzed and found spoofed. It now adds a dedicated `content_type_analysis_failed` error, shipped in every bundled locale and exposing the same values as `content_type_invalid`.

**How to fix.**

- Code matching on the error type (`errors.of_kind?(:avatar, :content_type_spoofed)`, `errors.where(:avatar, :content_type_spoofed)`, `errors.details`): also handle `:content_type_analysis_failed`
- Locale files overriding `content_type_spoofed`: override the new key as well

```yml
en:
  errors:
    messages:
      content_type_analysis_failed:
        one: "could not be verified (authorized content type is %{authorized_human_content_types})"
        other: "could not be verified (authorized content types are %{authorized_human_content_types})"
```

### Invalid options raise

**Who is affected?** Only options that already crashed, or silently rejected (or accepted) files.

**What changed.** These options now raise `ArgumentError` at boot:

| Option | 4.x | 5.x |
| --- | --- | --- |
| `size: { less_than: "2MB" }` (any comparison bound that is not a number) | `ArgumentError` from `valid?` | Raises |
| `size: { less_than: -1 }` (negative comparison bound) | Every file rejected | Raises |
| `size: { between: 5.kilobytes..1.kilobyte }`, `between: 3...3` (reversed / empty range) | Every file rejected | Raises |
| `limit: { max: -1 }` | Every record rejected, even without files | Raises |
| `with_audio: { with: "no" }` (anything but `true` / `false`) | Behaved as `true` | Raises |
| `duration: { less_than: 5.minutes, timeout: 0 }`, `ActiveStorageValidations.command_timeout = 0` | Every file failed with `media_metadata_missing` | Raises |
| `timeout: ->(record) { 5 }` | `NoMethodError` from `valid?` | Raises (Procs are not supported for `timeout:`) |
| `content_type: Mime[:png]` (a type that is neither a String, a Symbol nor a Regexp) | Every file rejected with a blank "authorized content types are" message | Raises (use `"image/png"` or `:png`) |

The same rules apply to a value returned by a Proc (`less_than: ->(record) { … }`, `with: ->(record) { … }`, `limit: { max: ->(record) { … } }`), which raises the same `ArgumentError` when it is evaluated if it has the wrong type (a String bound, a non-boolean `with:`). A comparison or `limit` Proc may still return a negative number, a Float / BigDecimal or a reversed range, e.g. a quota the record is already over: the file then fails with the usual validation error, as in 4.x. In particular, a `with_audio` Proc returning `nil` (e.g. a `nil` boolean column) used to reject silent files with `audio_present`.

**How to fix.** Pass a non-negative number (Integer, Float or `ActiveSupport::Duration`), an ordered Range, `true` / `false` for `with_audio`, and a positive number of seconds or `nil` for `timeout:`. Make Procs return the same types (any number for comparison and `limit` bounds), or `nil` for "no bound" (see below).

### Comparison Procs returning `nil` set no bound

**Who is affected?** Only `size`, `total_size`, `duration` or `pages` Procs that can return `nil`.

**What changed.** A Proc returning `nil` (`less_than: ->(record) { record.plan.max_upload_size }` on a plan without a limit) used to reject every file with a blank bound in the message ("file size must be less than  (current size is 1 KB)"). It now sets no bound and accepts the file, like `limit: { max: ->(record) { nil } }` already did.

**How to fix.** Nothing if "no bound" is what `nil` meant. If you relied on `nil` rejecting every file, return `0` (or a real bound) from the Proc, or make the validator conditional (`if:` / `unless:`).

### Matchers require a validator and leave the subject unchanged

**Who is affected?** Only test suites using the gem matchers in one of the ways below. Validation results in your app do not change.

**What changed.**

- A matcher fails when the attribute has no validator of its type. `validate_size_of(:avatar)`, `validate_content_type_of(:avatar).allowing(...)`, `validate_dimensions_of(:avatar)`, `validate_limits_of(:avatar)`, `validate_aspect_ratio_of(:avatar).allowing(...)` (and other chains whose probes all pass without a validator) used to pass on an attribute with no such validator, so the negated form always failed.
- Matchers leave the subject as they found it. Probe files are assigned through the attribute writer (`record.avatar = file`), which never saves, and the record's own pending attachment and errors are restored afterwards. On a persisted record, a passing probe used to save its attachment for real, and the probes dropped the record's own pending attachments (`validate_attached_of` deleted a persisted attachment). The probes still run on the record you pass, so `if:` conditions and Procs see its persistence state and associations, and the validation context stays `:update` for a persisted record.
- `#description` lists the chained qualifiers, and failure messages list only the probes with an unexpected outcome (the negated message of a matching matcher no longer lists the probes that were expected to fail).

**How to fix.**

- `is_expected.to validate_size_of(:avatar)` that now fails: the attribute has no `size` validator, add it or remove the expectation
- Specs reading the subject after a matcher ran (an attachment saved by a probe, a pending attachment removed): attach or detach explicitly
- Specs asserting a matcher `description`, `failure_message` or `failure_message_when_negated` string: update the expected text

## Fixes that can change validation results

These are bug fixes, not breaking changes, and none needs a code change. They all shipped in 4.2.0 too, so they only matter when upgrading from 4.1 or earlier: a file that passed there can now fail (or the reverse) if you hit that case. Everything else in the changelogs' **FIXED** lists only removes crashes or matcher false positives.

| Validator | 4.x | 5.x |
| --- | --- | --- |
| `size`, `total_size`, `duration`, `pages` with a bound of `0` (`equal_to: 0`, `greater_than_or_equal_to: 0`) | Check skipped, every file rejected | Bound applied |
| `limit: { max: 0 }` / `{ min: 0 }` | Check skipped, records with no files rejected | Bound applied: no files passes `max: 0`, any file fails it |
| `dimension` `width` / `height` `{ max: 0 }` (or a Proc returning `0`) | Check skipped, every file accepted | Bound applied |
| `dimension` exclusive `in:` (`400...600`) | 600 accepted | 600 rejected |
| `size`, `limit`, `total_size` with attachments marked for destruction | Doomed files counted | Ignored, like `attached:` |
| Metadata validators and `content_type` with a persisted file marked for destruction (`has_one_attached`, or `has_many_attached` while attaching new files) | Doomed file still validated | Ignored |
| `aspect_ratio` `is_x_y` | Exact to 3 decimals: 1366×768, 854×480 rejected as `:is_16_9` | Still exact to 3 decimals, and also accepted when one side is within a pixel of the other one scaled to `x:y`, for images at least x×y pixels |
| `duration` | Rounded to 0.1s before comparing: 1.96s failed `less_than: 2.seconds`, a 5.029s file passed `equal_to: 5.seconds` | Compared to the millisecond ♻️, see [below](#duration-is-compared-to-the-millisecond) |
| `duration` of a file whose tracks differ (a 0.04s video track and a 30s audio track) | The video (or audio) track's duration: 0.04s | The longest of the container and its tracks: 30s ♻️ |
| `duration` on WebM / Matroska audio (browser `MediaRecorder` Opus) | `media_metadata_missing` | Container duration used ♻️ |
| `processable_file` on an empty media container (zero streams) | Accepted (also by `with_audio: { with: false }`) | Rejected ♻️ |
| `processable_file` with libvips' untrusted loaders blocked (Rails 7.2.3.2+ / 8.0.5.1+ / 8.1.3.1+) on a file declared as BMP, ICO, PSD, SVG, JPEG XL, JPEG 2000 or Netpbm | Accepted whatever its content | Accepted only when its leading bytes are one of those formats |
| `content_type` `spoofing_protection` on Marcel 2 / Rails main (8.2+) | `audio/aac`, `application/xml`, `audio/mp4` rejected | Accepted |
| `content_type` with an alias (`"audio/x-flac"`, `"application/x-msaccess"`) or a type with parameters (`"application/dita+xml;format=map"`) | Every upload of that type rejected | Accepted |
| `content_type` `spoofing_protection` with a blank declared content type | Mismatch check skipped | Checked against the filename-resolved type |
| `with_audio: { with: -> { … } }` | Proc treated as truthy, every file failed | Proc evaluated |
| `dimension` / `aspect_ratio` on a PDF whose first page is rotated (`/Rotate 90`) | Stored page size (200×300) | Displayed page size (300×200) ♻️ |
| `dimension` / `aspect_ratio` on an image with an EXIF orientation of 2, 4, 5 or 7 (mirrored) | Width and height swapped for 2 and 4, not for 5 and 7 | Swapped for 5 to 8 only, the orientations that turn the image a quarter ♻️ |
| `dimension` / `aspect_ratio` with libvips on a TIFF whose Orientation tag turns it a quarter | Stored size | Displayed size ♻️ |
| `dimension` / `aspect_ratio` with ImageMagick on a GIF whose first frame is smaller than its canvas | First frame's size | Canvas size, like libvips ♻️ |
| `dimension` on a video whose display aspect ratio is not a whole multiple (854×480 is 427:240) | Height computed then truncated: 854×479 | Rounded: 854×480 ♻️ |
| `dimension` on a PDF page of 1,000,000 pts or more (`pdfinfo` prints `2e+06`) | Read as 2 pts | Read as 2,000,000 pts ♻️ |
| Video metadata validators on an audio-only MP4 with cover art | Cover read as the video track (its dimensions, `video: true`) | No video track: `dimension` / `aspect_ratio` add `media_metadata_missing` ♻️ |
| Metadata validators on a file declared as `application/octet-stream`, `IMAGE/PNG` or `""` | No analyzer picked, file rejected | Analyzed from the normalized declared type, or from the type Rails identified (or the filename) when it is blank or generic |

♻️ = the old result is cached on blobs analyzed under 4.x, see below.

### Already-analyzed blobs (optional)

Some analyzer fixes (♻️ above) change what is cached in `asv_*` blob metadata. They do not require a code change, but blobs already validated under 4.x keep the old metadata until you clear it:

- `asv_duration` was rounded to 0.1s, empty for WebM / Matroska audio, and the video (or audio) track's duration when the file's other tracks are longer
- `asv_width` / `asv_height` were swapped for mirrored EXIF orientations and not for mirrored quarter turns, missed the TIFF Orientation tag with libvips, held the first frame of a GIF with ImageMagick, a pixel short for some videos, or misread for PDF pages of 1,000,000 pts or more
- Empty media containers were cached as `{ audio: false, video: false }`, which `processable_file` read as a successful analysis

Call `blob.remove_active_storage_validations_metadata!` to re-analyze those blobs. On a persisted blob the method now `save!`s the cleared cache (it used to only mutate memory, so `reload` restored the old `asv_*` keys). Non-`asv_*` custom metadata is kept.

## Other changes that can show up without a code change

### Forged `asv_*` metadata is ignored

The gem caches its analysis on the blob as `asv_*` custom metadata and skips the analysis when those keys are present. Clients could write them: Rails' direct upload endpoint (`POST /rails/active_storage/direct_uploads`, mounted by default) permits `metadata: {}` and only strips `analyzed`, `identified` and `composed`, and the signed id it returns can be submitted to any attachment param, even in apps that never use direct uploads. A forged `asv_width` / `asv_height`, `asv_duration` or `asv_content_type` therefore let an oversized image pass `dimension` / `aspect_ratio`, an undecodable file pass `processable_file`, or a spoofed file pass `spoofing_protection`.

A new blob now drops `asv_*` keys when it is initialized (the direct upload endpoint, `create_and_upload!(metadata:)` and `attach(io:, metadata:)` all build blobs that way), so only the gem writes them afterwards. Nothing changes for blobs already stored: their cache, 4.x included, is still trusted and nothing is re-analyzed. Only code that passed `asv_*` keys itself when building a blob is affected: those keys are now ignored.

### Localized duration values

`duration` error messages humanize `%{duration}`, `%{min}`, `%{max}` and `%{exact}` in the current locale (`1 minute et 30 secondes` in French) through the new `active_storage_validations.duration` keys shipped in every bundled locale, instead of the English-only `ActiveSupport::Duration#inspect`. The message text changes for non-English locales, so specs asserting the exact wording need an update. Locales the gem does not ship fall back to the English wording; to localize one of them, add the seven unit keys and the sentence connectors (see `config/locales/en.yml` in the gem):

```yml
pt:
  active_storage_validations:
    duration:
      minutes:
        one: "%{count} minuto"
        other: "%{count} minutos"
      seconds:
        one: "%{count} segundo"
        other: "%{count} segundos"
      # years, months, weeks, days, hours follow the same one / other pattern
      connectors:
        words_connector: ", "
        two_words_connector: " e "
        last_word_connector: " e "
```

### `duration` is compared to the millisecond

Analyzed durations are no longer rounded to 0.1s before comparing (see the table above), and error messages now show the same millisecond value: a 5.029s file failing `less_than_or_equal_to: 5.seconds` reads "(current duration is 5.029 seconds)", where 5.0 read "(current duration is 5 seconds)" and looked like a bug. Specs asserting the rounded wording need an update.

Encoders pad audio and video, so a "5-second" file rarely lasts exactly 5.000s. `equal_to: 5.seconds` passed a 5.029s file under 4.x and rejects it now. Use a range instead:

```ruby
# 4.x: a 5.029s file passed (rounded to 5.0)
# 5.x: rejected, "must be equal to 5 seconds (current duration is 5.029 seconds)"
validates :clip, duration: { equal_to: 5.seconds }

# 5.x
validates :clip, duration: { between: 5.seconds..5.1.seconds }
```

### `content_type` / `aspect_ratio` Proc results are checked

A `content_type` Proc returning an unsupported type (e.g. `"image/jpg"`) used to reject every file with a blank message, and an `aspect_ratio` Proc returning an unknown ratio (`:sqaure`, `"16:9"`) rejected every file with "must be 0:0". Both now raise, when the Proc is evaluated, the same `ArgumentError` static options get at boot. This also applies to a Proc nested in the list (`in: [:pdf, ->(record) { … }]`), whose returned Array is now flattened instead of dropped. Fix the Proc (`"image/jpeg"`, a Marcel shorthand such as `:jpeg`, `:square`, `:is_16_9`).

### `file` 5.26+ for `spoofing_protection`

The `:file` backend (`spoofing_protection: true` / `:file`) now runs `file -E -P bytes=1048576`: `-P bytes` sniffs uploads on the same first MiB as persisted blobs (recent libmagic reads up to 7 MiB by default), and `-E` makes filesystem errors exit non-zero instead of printing "cannot open …" as if it were the detected type. Both flags need `file` 5.26 (2016) or later, which every maintained Linux distribution and macOS ship. With an older `file` (e.g. CentOS 7, Amazon Linux 2) every spoofing check fails with `content_type_analysis_failed`: upgrade `file`, point `ActiveStorage.paths[:file]` at a newer binary, or use `spoofing_protection: :magika`. Check with `file --version`.

### Image analyzer default when Rails has not set a processor

When `ActiveStorage.variant_processor` is unset, image analyzers now fall back to `:vips` instead of `:mini_magick` (matching the README recommendation and Rails). A fully booted Rails app still uses whatever Rails set (`:vips`, unless your `load_defaults` or your configuration says `:mini_magick`). Set `config.active_storage.variant_processor = :mini_magick` to keep ImageMagick.

### Internal API removals

Only relevant if you monkey-patch the gem:

- `ASVAttachableAdapter.wrap` no longer takes `file_supported:`, and `ASVAttachable#supports_file_attachment?` is removed: every supported Rails attaches `File` and `Pathname` objects
- `ASVAttachableAdapter` handlers expose only `content_type`, `filename` and `with_media_path(tempfile, max_bytes: nil)`; `read` / `rewind` are gone
- `ASVAttachable#attachable_io`, `#rewind_attachable_io`, `#attachable_content_type_rails_like`, `#attachable_content_type`, `#supports_pathname_attachment?` and `#attachable_media_type` are removed. `ASVAnalyzable#metadata_analyzer_for` / `#generate_metadata_for` take the blob as an optional last argument
- `AspectRatioValidator::PRECISION` is removed (use `RATIO_PRECISION`)
- `ASVOptionable#flatten_options` returns only the validator check options
- Matchers build their probe attachments on `StringIO`s; `Matchers::ASVAttachable#dummy_blob` is removed
- Every matcher inherits `Matchers::BaseValidatorMatcher`, which includes the shared concerns: the `initialize_*able` methods are gone, `ASVExceptOnable` is merged into `ASVContextable` and `Matchers::ASVActiveStorageable` into the base class

See [CHANGES.md](../CHANGES.md) for the full list of fixes, grouped by validator, analyzer and matcher.
