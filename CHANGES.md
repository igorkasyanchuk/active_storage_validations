# Unreleased

# Released
- 5.0.0
  - Same Ruby (`>= 3.3`) as 4.x, Rails `>= 7.2`, and every 4.2.0 change (listed under 4.2.0, not repeated here); `spoofing_protection` with the default `:file` backend now needs `file` >= 5.26 (2016). No validator, option, matcher, or I18n key was renamed or removed, and one syntax changed (`dimension` `min:` / `max:`). **Most apps bump the gem and keep the same code**: the breaking changes below are edge cases, each saying who is affected. See the [upgrade guide](docs/upgrade_to_5.md) for the one-minute checklist
  - **BREAKING** (edge cases, except the Rails version and the `dimension` Ranges)
    - **Rails 7.0 and 7.1 are no longer supported**: neither receives security fixes from the Rails team anymore (since April and October 2025). Stay on 4.2 until your app runs Rails 7.2 or later. [Details](docs/upgrade_to_5.md#rails-72-or-later)
    - **`dimension` `min:` / `max:` no longer take a Range** (`min: 800..600`, deprecated in 4.2): it holds a width and a height, but reads as "between 800 and 600". Use `min: { width: 800, height: 600 }`: same rule, same errors. A Range raises `ArgumentError` when the class loads, with its replacement in the message. [Details](docs/upgrade_to_5.md#dimension-min--max-take-a-width-and-a-height)
    - **Saved files of a `has_many_attached` are validated on every save**, like those of a `has_one_attached` and like any Rails validator. `content_type`, `dimension`, `aspect_ratio`, `duration`, `pages`, `processable_file` and `with_audio` only validated them when a file was added, so a conditional rule (`if: :published?`) or one added later never applied to them. A record keeping a file that breaks a rule can no longer be saved. The upgrade guide has a script listing the attributes concerned in your database, and the `if:` that keeps the 4.x behavior. The files are loaded once per attribute (2 queries), for all its validators. [Details](docs/upgrade_to_5.md#saved-files-of-a-has_many_attached-are-validated)
    - **Validator options are no longer forwarded to `errors.add`**, like Rails' built-in validators (`LengthValidator::RESERVED_OPTIONS`). Affects custom `message:` strings or locale overrides interpolating a raw option (`%{less_than}`, …), which now raise `I18n::MissingInterpolationArgument`, and code reading those options from `errors.details`. Use the documented values (`%{max}`, `%{min}`, `%{exact}`, …), which are unchanged. `errors.details` no longer carries check options or configuration (`timeout:`, `spoofing_protection:`), so it stays JSON-serializable with Proc / Range options. [Details](docs/upgrade_to_5.md#validator-options-are-no-longer-forwarded-to-errorsadd)
    - **Endless / beginless ranges raise at boot**: `size` / `total_size` / `duration` / `pages` `between: 1.kilobyte..` and `dimension` `width` / `height` `{ in: 100.. }`. They used to load, then raise `RangeError` on the first invalid file. Use a single-bound option (`greater_than_or_equal_to:`, `{ min: }`, …). Proc ranges are not checked at boot and no longer raise. [Details](docs/upgrade_to_5.md#unbounded-between--dimension-ranges)
    - **Empty `content_type` / `aspect_ratio` lists fail closed**: `with: []` / `in: []` raises at boot, and a Proc returning `[]` rejects the file. Both used to accept every file. [Details](docs/upgrade_to_5.md#empty-content_type--aspect_ratio-lists-fail-closed)
    - **Malformed `dimension` options raise at boot**: a `width` / `height` Hash with no known key (`{ minimum: 1000 }`, `{}`) used to validate nothing and accept every file; a bare Range (`width: 100..200`) rejected every file as an exact width; `{ min: 100..200 }` inside `width` / `height`, `nil` values, `:in` combined with `:min` / `:max`, and top-level `min:` / `max:` combined with `width` / `height` (which silently dropped a bound, or raised `NoMethodError`) now raise `ArgumentError`. Values returned by Procs (`width: -> { … }`, `min: -> { … }`) are checked when evaluated and raise the same `ArgumentError` from `valid?` (a Proc returning `{ minimum: 1000 }` accepted every file, a Range was compared as an exact width); a Proc returning `nil` sets no bound. [Details](docs/upgrade_to_5.md#malformed-dimension-options-raise-at-boot)
    - **Invalid comparison, `limit`, `with_audio` and `timeout` options raise at boot**:
      - `size` / `total_size` / `duration` / `pages`: a bound that is not a non-negative number (`less_than: "2MB"` used to raise from `valid?`, `less_than: -1` rejected every file), or a reversed / empty `between:` range (`5..1`, `3...3`, which rejected every file)
      - `limit`: a negative `min:` / `max:` (`max: -1` rejected every record, even without files)
      - `with_audio`: a `with:` other than `true` / `false` (`with: "no"` behaved as `true`)
      - `timeout:` / `ActiveStorageValidations.command_timeout`: anything but a positive number or `nil` (`0` failed every file, a Proc raised `NoMethodError` from `valid?`)
      - `content_type`: a type that is neither a String, a Symbol nor a Regexp (`Mime[:png]`, which loaded, then rejected every file with a blank "authorized content types are" message). Use `"image/png"` or `:png`
      - Values returned by Procs are checked when evaluated and raise the same `ArgumentError` when they have the wrong type (a `with_audio` Proc returning `nil` used to reject silent files as `audio_present`). A comparison or `limit` Proc may still return a negative number, a Float / BigDecimal or a reversed range (a quota already exceeded): the file fails with the usual error, as in 4.x. [Details](docs/upgrade_to_5.md#invalid-options-raise)
    - **A comparison Proc returning `nil` sets no bound**: `size: { less_than: ->(record) { record.plan.max_size } }` returning `nil` used to reject every file with a blank bound in the message ("must be less than  (current size is 1 KB)"); it now accepts it, like `limit` already did. [Details](docs/upgrade_to_5.md#comparison-procs-returning-nil-set-no-bound)
    - **Inexact `aspect_ratio` values raise at boot** (`:is_16_9_extra`, `:is_16_9square`). `ASPECT_RATIO_REGEX` is now anchored; those values used to load and be validated as `16:9`. [Details](docs/upgrade_to_5.md#aspect_ratio-options-are-validated-strictly)
    - **`with_audio` fails closed on unanalyzable files**: when `ffprobe` is missing, times out, or cannot read the file, both `with: true` and `with: false` now add `media_metadata_missing`. `with: false` used to accept those files, `with: true` reported `audio_missing`. Images and PDFs still count as having no audio track. [Details](docs/upgrade_to_5.md#with_audio--with-false--fails-closed)
    - **`spoofing_protection: true` / `:file` needs `file` >= 5.26** (2016; every maintained Linux distribution and macOS ship it). The backend now runs `file -E -P bytes=1048576` (see **CHANGED**); with an older `file` (CentOS 7, Amazon Linux 2) every spoofing check fails with `content_type_analysis_failed`. Upgrade `file`, point `ActiveStorage.paths[:file]` at a newer binary, or use `spoofing_protection: :magika`. Check with `file --version`. [Details](docs/upgrade_to_5.md#file-526-for-spoofing_protection)
    - **Matchers fail on an attribute without a validator of their type**: `validate_size_of(:avatar)` (and the `content_type`, `dimension`, `limit`, `aspect_ratio`, … matchers) used to pass when `:avatar` had no such validator and the chain probed nothing, so `is_expected.not_to validate_size_of(:avatar)` always failed. Matchers also leave the subject unchanged: they assign probe files through the attribute writer and restore the record's own pending attachment and errors, so they no longer save probe attachments on a persisted record, nor drop the record's own pending attachments. Only specs relying on those side effects are affected. [Details](docs/upgrade_to_5.md#matchers-require-a-validator-and-leave-the-subject-unchanged)
    - **Untrusted libvips loaders are skipped on older Rails**: Rails older than 7.2.3.2 / 8.0.5.1 / 8.1.3.1 do not call `Vips.block_untrusted(true)`, so validation ran libvips' unfuzzed loaders (SVG, BMP / ICO / PSD through ImageMagick, JPEG 2000, JPEG XL, Netpbm, camera RAW) on raw uploads. The gem now skips them per file, as a recent Rails does: `dimension` / `aspect_ratio` fail with `media_metadata_missing` on those files. To keep one, block them all and re-enable it (`Vips.block_untrusted(true)`, then `Vips.block("VipsForeignLoadSvg", false)`). [Details](docs/upgrade_to_5.md#untrusted-libvips-loaders-are-skipped)
    - **`spoofing_protection` rejects sibling types**: the declared and detected types used to match when they merely shared a Marcel parent, so a PHP script uploaded as `data.csv` passed `content_type: { with: :csv, spoofing_protection: true }` (`text/x-php` and `text/csv` are both `text/plain` children), like a JAR as a DOCX (both `application/zip`) or an Excel file as Word. They now match only when one is the other, a Marcel alias of it, or an ancestor / descendant of it (`text/plain` for a CSV, `application/zip` for a DOCX or an XLSM). The audio / video flavors of the Ogg and WebM containers still match each other (Magika reports an Ogg video as `audio/ogg`; a `MediaRecorder` `audio/webm` recording, which both sniffers report as `video/webm`, now passes a direct upload). A real file sniffed as a sibling of its declared type is now `content_type_spoofed`. [Details](docs/upgrade_to_5.md#spoofing_protection-rejects-sibling-types)
    - **New `content_type_analysis_failed` error** (all bundled locales, same values as `content_type_invalid`) when the spoofing analysis itself produced nothing (`file` / `magika` timed out, unsupported file, invalid CLI output). It used to be reported as `content_type_spoofed`. The file is still rejected; only code matching `:content_type_spoofed` or overriding that locale key is affected. [Details](docs/upgrade_to_5.md#content_type_analysis_failed-error)
  - **ADDED**
    - `ActiveStorageValidations.short_circuit` (default: `true`): set it to `false` to run every validator on every file, as 4.x did
  - **CHANGED**
    - **A file refused by `limit`, `size`, `total_size` or `content_type` is no longer read** by `dimension`, `aspect_ratio`, `duration`, `with_audio`, `pages`, `processable_file` and `spoofing_protection`, whatever the order they are declared in: a direct upload over the `size` limit used to be downloaded and analyzed before being refused. The same records are valid or invalid; a refused file shows its cheap errors only (a PDF sent as an image no longer adds "is not a valid media file" to its invalid content type), so specs listing every error may need an update. [Details](docs/upgrade_to_5.md#a-refused-file-is-no-longer-read)
    - Matcher `#description` lists the chained qualifiers (`validate file size of :avatar, less than 2 MB, on :update`), so RSpec one-liners and shoulda-context test names tell two chains on one attribute apart. Failure messages list only the probes with an unexpected outcome, including probes the validator accepted whereas it should have rejected them; `validate_aspect_ratio_of`, `validate_attached_of`, `validate_processable_file_of` and `validate_with_audio_of` failure messages now say which probe failed
    - When `ActiveStorage.variant_processor` is unset, image analyzers fall back to `:vips` instead of `:mini_magick` (README recommendation, Rails default). A booted Rails app still uses the processor Rails set. Set `config.active_storage.variant_processor = :mini_magick` to keep ImageMagick
    - `content_type` `spoofing_protection` with the `:file` backend downloads only the first MiB of persisted blobs, and runs `file -E -P bytes=1048576` so every attachable is sniffed on that same first MiB (recent libmagic reads up to 7 MiB by default, so an upload and the same file as a blob could get different verdicts) and a filesystem error ("cannot open …", exit status 0 without `-E`) is never taken for the detected type. Requires `file` >= 5.26 (2016). `:magika` still downloads the whole blob. [Details](docs/upgrade_to_5.md#file-526-for-spoofing_protection)
  - **FIXED** (found in review, none reported as GitHub issues; none require a code change. ♻️ = blobs analyzed under 4.x keep stale metadata until cleared with `bin/rails active_storage_validations:remove_metadata` or `blob.remove_active_storage_validations_metadata!`)
    - **Matchers**
      - Attribute names given as Strings (`validate_content_type_of("avatar")`) work: the matchers found none of the errors of their probes, so `#allowing` always matched and the comparison matchers never did
      - `validate_dimensions_of(...).width_min(0)` / `.height_min(0)` read every form of lower bound: they matched a 1px one declared as `min: { width: 1, height: 1 }`, `width: 1` or `width: { in: 1..5 }`, and refused `width: { min: -> { 0 } }`
      - `#except_on(:create)` matches: probes run in a context the validator does not skip (they used to validate in `:create`, so the validator never ran and every probe passed)
    - **Validators**
      - A custom `message:` shows its bounds for a file missing from the storage service too: `%{max}` was blank for `pages`, and `%{authorized_aspect_ratios}` for `aspect_ratio`
      - An endless range excluding its end returned by a Proc (`between: -> { 1.kilobyte... }`, `width: { in: -> { 100... } }`) adds the usual error instead of raising on the first file out of range
  - **MISC**
    - Internals (only relevant if you monkey-patch the gem, see [upgrade guide](docs/upgrade_to_5.md#internal-api-removals))
      - Remove dead attachable helpers (`attachable_content_type_rails_like`, `attachable_content_type`, `attachable_io`, `rewind_attachable_io`, `supports_pathname_attachment?`, `attachable_media_type`) and the adapter `read` / `rewind`: `ASVAttachableAdapter` handlers only expose `content_type`, `filename` and `with_media_path`
      - `ASVOptionable#flatten_options` keeps only the validator check options instead of replacing every other option with `{}`
    - `spoofing_protection` lives in its own concern, `ASVSpoofingProtectable`
    - Analyzers share one way to open a file, skip an unreadable one and report a missing tool
    - Comparison validators build their errors in one place, and `total_size` inherits `size`
    - Matchers share a base class instead of repeating the same setup, options and probes
    - Tests & tooling
      - Run the Magika CLI once for the whole spoofing real-upload matrix (`magika_batch`) instead of once per example: the suite went from 8 minutes to under 1
- 4.2.0
  - **In short**: an upgrade from 4.1 with no API removed and no new option required (one option form is deprecated, see **DEPRECATED**). Same Ruby (`>= 3.3`) and Rails (`>= 7.0.1`). It ships the fixes found while preparing 5.0, without 5.0's stricter option checks. Read **CHANGED** before upgrading: a few fixes can make a file that passed under 4.1 fail, or the reverse (check your `duration` `equal_to:` rules), and some default error texts change, so specs asserting them may need updating
  - **Cached analyses (♻️)**: blobs analyzed before 4.2 keep their cached metadata (`asv_*` keys), so the analyzer fixes marked ♻️ apply to new uploads only. Run `bin/rails active_storage_validations:remove_metadata` (new, see **ADDED**) to clear that cache, or call `blob.remove_active_storage_validations_metadata!` for one blob. A cleared blob is analyzed again the next time it is validated: on the next save of its record for a `has_one_attached` (even when only another attribute changes, so a file that breaks a rule, or is missing from the storage service, blocks that save), when a file is added for a `has_many_attached`. The task itself validates nothing
  - **SECURITY**
    - Forged analysis results are ignored. A client could write `asv_*` keys into a new blob's metadata (Rails' direct upload endpoint accepts `metadata: {}`) and skip the analysis: an oversized image passed `dimension`, an undecodable file passed `processable_file`, a spoofed file passed `spoofing_protection`. New blobs now drop those keys, so only the gem writes them. Blobs created before 4.2 keep whatever keys they have: clear them with the `remove_metadata` task if clients could reach your direct uploads. Test factories that pre-seed `asv_*` keys to skip the analysis lose them too: mock it instead (`ActiveStorageValidations::Matchers.mock_metadata`)
    - ♻️ Video and audio analysis no longer hands playlists to `ffprobe`. An HLS / DASH playlist or an ffmpeg concat list uploaded as a video (a text file naming other media files) made `ffprobe` open the files it names, elsewhere on the server, and report their streams: it passed `dimension`, `duration`, `with_audio` and `processable_file` as those files, and an entry such as a FIFO held the analysis until `command_timeout`. Playlists are now recognized from their first bytes before `ffprobe` runs, and yield no metadata (`media_metadata_missing`, `file_not_processable`)
    - `processable_file` checks the file itself before excusing a libvips-untrusted format. With Rails 7.2.3.2+ / 8.0.5.1+ / 8.1.3.1+, libvips refuses BMP, ICO, PSD, SVG, JPEG XL, JPEG 2000 and Netpbm, and the gem lets those formats through. It trusted the declared content type, so any file uploaded as `image/bmp` passed. It now reads the file's first bytes
  - **DEPRECATED**
    - The Range form of the top-level `dimension` options (`min: 800..600`, `max: 1200..900`) is removed in 5.0: it holds a width and a height, but reads as "between 800 and 600". Use `min: { width: 800, height: 600 }` (new, see **ADDED**): same rule, same errors. The Range still works and logs a warning with its replacement, when the class loads, or when the file is validated if a Proc returns it. The warning goes through `ActiveStorageValidations.deprecator`, registered in `Rails.application.deprecators` (Rails 7.1+), so it follows your `config.active_support.deprecation`
  - **CHANGED** (fixes you may notice: a file can pass or fail differently than under 4.1)
    - `duration`
      - ♻️ Durations are compared to the millisecond instead of being rounded to 0.1s: a 1.96s file now passes `less_than: 2.seconds`, a 2.04s file now fails `less_than_or_equal_to: 2.seconds`. **Check your `equal_to:` rules**: encoders pad files, so a "5-second" file often lasts 5.029s and now fails `equal_to: 5.seconds`. Add `precision: 1` to compare tenths of a second, as 4.1 did (see **ADDED**)
      - ♻️ A file lasts as long as its longest track. The video (or audio) track came first, so an MP4 with a 0.04s video track and a 30s audio track passed `less_than: 10.seconds`
      - Error messages show durations to the millisecond (`5.029 seconds`, or at the `precision:` you set) and in the user's language (see **ADDED**). Rounded to tenths, a 5.029s file failing `less_than_or_equal_to: 5.seconds` read "current duration is 5 seconds"
    - Sizes are the displayed ones (`dimension`, `aspect_ratio`)
      - ♻️ EXIF orientation: width and height are swapped for the quarter turns (orientations 5 to 8) only. Mirrored images (2, 4) were swapped by mistake and mirrored quarter turns (5, 7) were not. libvips also reads the TIFF Orientation tag
      - ♻️ An animated GIF is measured by its canvas with ImageMagick too. It used the first frame, which can be smaller
      - ♻️ A video height computed from the display aspect ratio is rounded, not truncated (854×480 was read as 854×479)
      - ♻️ A PDF page rotated by 90° (`/Rotate`) reports its displayed size (300×200, not 200×300), and pages of 1,000,000 pts or more are read correctly (`pdfinfo` prints `2e+06`, which was read as 2)
      - ♻️ An audio-only MP4 with cover art has no video track. The cover was read as one (its size, `video: true`)
      - ♻️ With ImageMagick, a PNG whose only orientation is ImageMagick's private `orNT` chunk is measured as stored, as libvips and browsers show it. It was measured rotated
    - `aspect_ratio` `is_x_y` also accepts a side one pixel away from the exact ratio, so 1366×768 and 854×480 match `:is_16_9`. This only applies to images at least x×y pixels: a 4×3 image does not match 16:9. Everything 4.1 accepted still passes
    - Files marked for destruction (nested attributes with `_destroy`) are ignored by `size`, `limit`, `total_size`, `content_type` and the metadata validators. They were counted and validated, so a form could not remove an invalid file. `attached` still fails when every file is marked
    - ♻️ `processable_file` rejects an empty media container (`ffprobe` succeeds but finds no audio or video stream)
    - Files declared as `application/octet-stream`, `IMAGE/PNG` or `""` (some clients and direct uploads) are analyzed, from the type Rails detected or the filename. They got no analyzer and failed `dimension`, `duration`, `processable_file`, …
    - `content_type`
      - Rules written as an alias (`"audio/x-flac"`, `"application/x-msaccess"`) or with parameters (`"application/dita+xml;format=map"`) accept uploads of that type: a `.flac` file declared as `audio/x-flac` resolves to `audio/flac`, which the rule did not match. The rule as written is still accepted too (an extensionless upload declared with the alias). Types that only exist with parameters or capitals (`"application/vnd.ms-visio.drawing.macroEnabled.12"`) no longer raise at boot
      - `spoofing_protection` accepts genuine RAR archives on recent libmagic (`application/vnd.rar`, Ubuntu 26.04), and `audio/aac`, `application/xml`, `audio/mp4` on Rails 8.2+ (Marcel 2). With a blank declared type, it checks the type resolved from the filename instead of skipping the check
    - `content_type` nested lists (`[IMAGE_TYPES, :pdf]`, `[%i[png gif], :pdf]`) authorize the types they hold. 4.1 skipped the nested list, so it rejected a PNG there; each of its types is now checked at boot too, like the others (a typo such as `[%i[png gfi], :pdf]` raises `ArgumentError`)
    - `limit` Procs returning `nil` set no bound: `limit: { max: ->(record) { record.plan.max_files } }` returning `nil` accepts the record. 4.1 rejected it with a blank bound ("maximum is  files")
    - A Proc returning an invalid value raises `ArgumentError` from `valid?`, as the same static option does at boot: an unknown type for `content_type` (`"image/jpg"`), an unknown ratio for `aspect_ratio` (`:sqaure`). It rejected every file with a broken message ("must be 0:0"). A Proc nested in a list (`[:pdf, -> { … }]`) is checked too, and an Array it returns is flattened. The metadata validators (`aspect_ratio`, `content_type`, `dimension`, `duration`, `pages`, `processable_file`, `with_audio`) evaluate their Procs only when they have a file to check: on a saved record whose `has_many_attached` gets no new file, 4.1 called them and ignored the result, so a Proc that raised made `valid?` raise
    - Error texts (specs asserting them need updating): English `limit` messages read "(minimum is 2)" / "(maximum is 3, got 4)" instead of "must have at least 2 files" / "maximum is 3 files"; `content_type` labels read `MP3`, `M4A`, `MOV`, `MPG` and list a type once; `aspect_ratio` portrait / landscape words in 11 locales; Ukrainian, Vietnamese and Japanese wording; Russian, Ukrainian and Polish plural forms; `validate_processable_file_of` says "processable file"; duration values (see **ADDED**)
    - `errors.details`: a custom `message:` placeholder that an error does not carry is now listed with a `nil` value (it raised before), and `dimension` errors carry only their own values
    - Matchers: `validate_duration_of` probes one unit of the validator's precision (1 ms by default) off its bounds instead of 1 second, so a chain looser than the validator (`less_than_or_equal_to(4.seconds)` on `less_than: 5.seconds`) no longer matches
  - **ADDED**
    - `dimension` `min:` / `max:` take a width and a height: `dimension: { min: { width: 800, height: 600 }, max: { width: 1200, height: 900 } }`. Integers, Procs, or a Proc returning the Hash. Use them to show one message for the whole image, and `width:` / `height:` to show one per dimension: see [the README](README.md#one-message-for-the-whole-image)
    - `duration` `precision:` option: the number of decimal places of a second a duration is rounded to before it is compared and shown, from `0` to `3` (default `3`, milliseconds). `duration: { equal_to: 5.seconds, precision: 1 }` accepts a 5.029s file. `validate_duration_of` probes at the validator's precision, and `#precision(n)` checks it
    - `aspect_ratio` ISO 216 paper ratios (A4, A3, …, 1:√2): `:a_series` (either orientation), `:a_series_portrait`, `:a_series_landscape`, with the same rounding and pixel of slack as `is_x_y`. `validate_aspect_ratio_of` accepts them
    - `content_type` media type wildcards, as in the HTML `accept` attribute: `content_type: "image/*"` or `["image/*", :pdf]`. Messages show `image/*` (a Regexp shows its source), the form builder passes it to `accept`, and `validate_content_type_of(...).allowing("image/*")` / `.rejecting("video/*")` probe every type Marcel knows of that media type. An unknown media type (`"imag/*"`) raises at boot
    - `bin/rails active_storage_validations:check` checks that the tools the app's validators need (libvips or ImageMagick, `ffprobe`, `pdfinfo`, `file`, `magika`) are installed, and exits with an error when one is missing: run it in CI or in a Docker build. A missing tool rejected every valid file with "is not a valid media file", with an info log line as the only clue. The README lists the [packages to install](README.md#checking-the-tools-are-installed)
    - `ActiveStorageValidations.remove_metadata!` and `bin/rails active_storage_validations:remove_metadata` clear the analysis cached on saved blobs (`asv_*` keys), so their next validation analyzes them again: run it after an upgrade that improves an analyzer (see the ♻️ fixes). The task takes `CONTENT_TYPE=video/webm,image/png`, the method any blob relation. Both keep other custom metadata and skip the blob callbacks, so attached records are not touched
    - `#with_message` also matches the message an error renders (the gem's translation when the validator has no `message:`), and accepts a Regexp: `validate_size_of(:avatar).less_than(2.megabytes).with_message(/must be less than 2 MB/)`. `validate_duration_of`, `validate_pages_of`, `validate_dimensions_of` and `validate_aspect_ratio_of` probe a file just out of the chained bounds for it (`validate_duration_of(:clip).less_than(2.seconds).with_message(/must be less than 2 seconds/)`)
    - `analyze.active_storage_validations` and `timeout.active_storage_validations` payloads name the analyzed file: `filename`, `content_type`, `byte_size` and `blob_key` (`nil` until the file is a blob)
    - Named `aspect_ratio` ratios are translated in `%{authorized_aspect_ratios}` (`carré, 16:9` in French) through new `active_storage_validations.aspect_ratios` keys in all 17 bundled locales. Non-English apps get new wording, so specs asserting the old English names need updating
    - Duration values in error messages are translated: `%{duration}`, `%{min}`, `%{max}` and `%{exact}` read `1 minute et 30 secondes` in French, through new `active_storage_validations.duration` keys in all 17 bundled locales. Decimals follow the locale's `number.format.separator` (from rails-i18n or your app); other locales fall back to English. Non-English apps get new wording, so specs asserting the old English text need updating
  - **FIXED** (crashes and wrong rejections removed; the text changes they bring are summed up under **CHANGED** > Error texts)
    - Error messages
      - A custom `message:` no longer crashes when the error lacks one of its values: `message: "must be under %{max}"` raised `I18n::MissingInterpolationArgument` for a file `duration`, `pages` or `aspect_ratio` could not analyze, a 500 on upload. Those errors now carry the bounds; any other missing value is left blank
      - `dimension` errors carry only their own values (a height error showed the width's `min` / `max`), and `min:` / `max:` both report when a file breaks both
      - Exclusive `duration` ranges report the last allowed value with a 1ms step: `2.seconds...7.seconds` reports `6.999 seconds`, not `6 seconds`
      - `content_type` messages show a type Marcel knows no extension for as it is written (`authorized_human_content_types` was blank for it)
      - `content_type` messages use the usual extension (`MP3`, `M4A`, `MOV`, `MPG`, not Marcel's first one: `MPGA`, `MP4A`, `QT`, `MPEG`), and a type listed twice (`[:jpg, :jpeg, "image/jpeg"]`) is shown and counted once ("authorized content type is JPG", not "types are JPG, JPG, JPG")
      - `message: :custom_key` (a Symbol, looked up like Rails does) no longer raises `I18n::MissingInterpolationArgument` when its translation, in any locale, uses a value the error lacks: that value is left blank, as for a String message
      - English `limit` messages no longer read "must have at least 1 files": they read "(minimum is %{min})" and "(maximum is %{max}, got %{count})". The Spanish ones no longer say "got"
      - `aspect_ratio` portrait / landscape messages use the page orientation words in Danish, German, Italian, Dutch, Polish, Brazilian Portuguese, Russian, Swedish, Turkish, Ukrainian and Vietnamese (German "Hochformat", not "Porträt")
    - Options
      - A bound of `0` is applied (`equal_to: 0`, `greater_than_or_equal_to: 0`, `limit: { min: 0 }` / `{ max: 0 }`, `dimension` `{ max: 0 }`). It was skipped, so those validators rejected or accepted every file
      - `with_audio: { with: -> { … } }` runs the Proc. It was always truthy, so every file failed
      - `limit: { min: 1, max: -> { … } }` (a Proc on one side only) loads instead of raising
      - A `dimension` `width:` / `height:` Proc returning a frozen Hash no longer raises `FrozenError`, and a non-frozen one is no longer modified
      - `total_size` skips a record whose files are all marked for destruction, like a record without files (`greater_than:` failed with "current size is 0 Bytes")
      - Procs of the validators that analyze each file (`dimension`, `aspect_ratio`, `pages`, `with_audio`) are called once per validation, not once per attached file: a Proc running a query made one query per file
    - Analysis (metadata validators and `spoofing_protection`)
      - Attachables whose path does not hold their content are copied first: a Hash `io:` without a path (streaming wrapper, Zip entry), a `Rack::Test::UploadedFile` on a `StringIO`, an unlinked or anonymous Tempfile. They raised `TypeError`, `NoMethodError` or `Errno::ENOENT`, or were analyzed as a directory
      - A `File` / `Pathname` whose name ends with brackets (`photo.png[0]`, an app saving uploads under the client's name) is copied before analysis: libvips and ImageMagick read the brackets as options or a frame, and measured a sibling `photo.png` instead
      - Relative `File` / `Pathname` paths are made absolute, so `-image.png` is not read as a command option nor `clip:1.mp4` as an ffmpeg protocol. Closed IOs and names starting with `~` work too
      - Copied files keep their extension, so ImageMagick reads ICO and TGA blobs like uploads
      - ImageMagick reads only the first frame of animated GIFs and multi-page TIFFs, which could hit `command_timeout`
      - ♻️ WebM / Matroska audio (browser `MediaRecorder` recordings) is measured from the container. It failed with `media_metadata_missing`. A recording with no duration in its container either is measured from its last frame
      - With ImageMagick, filenames containing `%` are analyzed (`summer%20dress.png` was read as another file name and failed with `media_metadata_missing`), and a failed analysis reports its `duration` in `analyze.active_storage_validations`
      - `spoofing_protection` sniffs a symlinked `File` / `Pathname` by its target. Linux libmagic reported `inode/symlink`, so the file failed with `content_type_spoofed`
      - Calling `attach` twice before saving (`has_many_attached`, Rails 7.1+) no longer reports `attachment_missing` for the files of the first call: Rails hands them back as blobs not uploaded yet, so they are analyzed from the attached file
      - The first validation of a saved file the gem never analyzed no longer touches its record: `valid?` changed `updated_at`, and saving a record with a `lock_version` raised `ActiveRecord::StaleObjectError`
      - A validation in a reading role (`connected_to(role: :reading)`, automatic role switching on GET requests) no longer raises `ActiveRecord::ReadOnlyError` while caching an analysis: the result is kept in memory for that validation
      - A blob whose custom metadata is not a Hash (Rails' direct upload endpoint accepts `metadata: { custom: "x" }`) no longer raises `NoMethodError` from `valid?`, a 500 on upload
      - ♻️ A video whose display aspect ratio has a zero side (`16:0`) is measured with its encoded height. It was measured 0 pixels high and failed `dimension` / `aspect_ratio` with `media_metadata_missing`
      - Video and audio analysis no longer raises on unexpected ffprobe output (invalid JSON, `N/A`, a `"90.0"` rotation, no side data): it fails closed
      - Windows: analyzer commands work again (they raised since 4.0)
      - An exception raised while a command runs (`Rack::Timeout`, job shutdown) kills the command instead of leaving it running
      - `variant_processor` set to `:disabled` (Rails 8.1 asks apps without the image_processing gem to set it) analyzes images with the default processor instead of raising; an unknown value fails closed (`media_metadata_missing`). A Rails 8.2+ transformer class is analyzed with ImageMagick when it extends Rails' ImageMagick transformer, with libvips otherwise
      - Audio tags are no longer cached on the blob (they could exceed S3's 2 KB metadata limit and fail the upload): `AudioAnalyzer#metadata` no longer returns `:tags`, and its `:duration` is in milliseconds, and PDFs missing their page count or size no longer cache zeros
      - `blob.remove_active_storage_validations_metadata!` saves the cleared cache on persisted blobs (with `save!`, so the blob callbacks run) and keeps their other custom metadata
    - Form builder: the inferred `accept` no longer hides allowed files when a `content_type` list mixes a type with a Proc or a narrow Regexp. Such a validator sets no `accept`. A nested list (`[%i[png gif], :pdf]`) is flattened, like the validator does (it set no `accept`)
    - Locales: Ukrainian, Vietnamese and Japanese wording fixed; Russian, Ukrainian and Polish ship the `few` / `many` plural forms rails-i18n uses
    - Matchers
      - Exclusive ranges are honored by `#between`, `#width_between` and `#height_between`
      - `validate_dimensions_of`: `#width_min` / `#height_min` / `#width_max` / `#height_max` probe the bound itself (an exclusive validator no longer matches), work above 2000px, and probe the other axis within the validator's bounds
      - Zero bounds match correct validators: `validate_limits_of(...).min(0)` / `.max(0)`, `#greater_than_or_equal_to(0)` / `#equal_to(0)` on duration and pages, `validate_duration_of(...).less_than(1.second)`, `#width_min(0)` / `#width_max(1)` on dimensions
      - `#with_message` matches when several validators share the message, probes the right file for `validate_with_audio_of(...).without_audio` and `validate_limits_of` with `#allow_blank`, detaches the `content_type` probe file, and raises a clear error for `validate_limits_of` without `#min` / `#max`
      - `#on` / `#except_on` no longer raise with mixed or shared contexts
      - `validate_content_type_of(...).spoofing_protection(false)` matches a validator without the option
      - The `media_metadata_missing` / `attachment_missing` errors of `duration`, `pages` and `content_type`, and the `attachment_missing` errors of `dimension`, `aspect_ratio`, `with_audio` and `processable_file`, are recognized
      - Matchers work on validators declared with `strict: true`. Their probes raised `ActiveModel::StrictValidationFailed`
      - `validate_content_type_of(...).spoofing_protection` no longer runs the `file` / `magika` CLI on its empty probe files (it raised `CommandLineToolNotInstalledError` without them), and allows a type that only exists with its parameters (`"application/dita+xml;format=map"`)
      - `validate_aspect_ratio_of` probes a named ratio with several shapes: `allowing(:portrait)` no longer matches a validator allowing only `:is_1_2`, nor `rejecting(:landscape)` a 16:9 one
      - `#on` / `#except_on` with an Array listing some of the validator's contexts match, like a Symbol does
      - `validate_duration_of` probes at the coarsest `precision:` of the attribute's duration validators, not the first one's
      - `validate_total_size_of` on a `has_one_attached` raises a clear `ArgumentError` instead of Rails' "Could not find or build blob"
      - `validate_limits_of(...).min(0).with_message(...)` checks the declared message instead of passing unchecked, and failure messages no longer list the values of an earlier `matches?`
      - Metadata matchers mock only their probe file (they cached fake metadata on the record's other attachments), keep their mock per thread, and keep no state from a previous subject. `Matchers.mock_metadata` called with an `Attached` or `nil` still mocks every analyzer, as in 4.1
      - `validate_processable_file_of` messages say "processable file", not "processable image"
  - **MISC**
    - Performance: validating a saved record no longer queries `active_storage_attachments` when no file changed. Each validator on a `has_many_attached` ran an EXISTS query on every validation, two for the metadata validators (Active Model's `blank?` check, which runs even without `allow_blank`, then the validator's own `attached?`), so updating a record without touching its files cost one database round trip per validator. A cache-hit validation is 8× to 100× faster (26µs instead of 211µs for one validator, 6.9µs instead of 685µs for four; 337µs and 1.11ms before on PostgreSQL). On Rails 8.2, which analyzes attachments on attach by default, matchers no longer have Active Storage analyze their probe files (ImageMagick / libvips or ffprobe for each probe): the gem's matcher specs run in 3s instead of 25s. The first analysis of an upload that has a file on disk (a form upload, a `File`, a `Pathname`) no longer creates and deletes an unused tempfile: only attachables without a usable path (a blob, a `StringIO`) are copied to one. A cold `dimension` validation with libvips takes 384µs instead of 518µs (PostgreSQL; 405µs instead of 456µs on SQLite). A file that cannot be analyzed (the command fails, is missing or times out) is analyzed once per validation instead of once per metadata validator, and `ffprobe` no longer runs twice on a file it cannot read: `dimension` + `duration` + `with_audio` + `processable_file` on an empty MP4 ran `ffprobe` 8 times (218ms, and 9 downloads for a direct upload) and now run it once (26ms, 2 downloads). A file that hangs `ffprobe` held that validation for 8 timeouts (80 seconds with the default `command_timeout`), now for one. The next validation still analyzes the file again, and validators with different `timeout:` options keep their own analysis
    - Gem: declares its `railties` dependency, can be required before Rails, and ships `CHANGES.md` and the upgrade guides
    - README: the `dimension` boot checks are described as 4.2 runs them; the analyzer timeout notes say that `with_audio: { with: false }` accepts a file it could not analyze; `timeout:`, `precision:` and `spoofing_protection:` are documented as static-only; the matcher options (`#allow_blank`, `#timeout`), the missing error keys (`attachment_missing`, `media_metadata_missing`) and the one-comparison-per-validator rule are documented; typos and a broken benchmark anchor are fixed
    - README: a new section, [Faster test suites](README.md#faster-test-suites), shows how to attach blobs that are already analyzed instead of analyzing a file in every test. It also suits factories that pre-seeded `asv_*` keys (see **SECURITY**)
    - Internals: plain methods instead of `define_method` in `DimensionValidator`; matcher probe files are in-memory `StringIO`s
    - Tests & tooling: Rails pin 8.1.4.1 and the latest Rails patches in CI (7.2.4, 8.0.5.2, 8.1.4.1, main); json `< 3` pin removed; a storage-metadata contract spec (every analyzer output fits S3's 2 KB limit); SimpleCov 90% on CI (simplecov 1.2); Magika CLI installed from a checksummed tarball and ImageMagick from a checksummed AppImage; unused dummy `Document` model removed; Ruby 4.0 with Rails 7.0 in CI (it was excluded, though the gemspec allows it); benchmarks also run on PostgreSQL
- 4.1.1
  - **FIXED**
    - Fix size / metadata matchers raising on Minitest 6 after `Minitest::Mock` was extracted (https://github.com/igorkasyanchuk/active_storage_validations/issues/430). Matchers now stub via a singleton method and do not need `minitest-mock`
    - Fix Swedish `aspect_ratio` interpolation placeholders (`authorized_aspect_ratios`)
    - Fix `filename` error option for `UploadedFile` / `File` / `Pathname` attachables
    - Fix `with_audio` rejecting audio files: the audio analyzer now reports an `audio` metadata key, so `with_audio` works on audio attachments and not only on videos
    - Fix metadata analysis running again on every validation when the analyzer cannot extract the requested key (e.g. `duration` on an image). Unavailable metadata is now memoized on the blob, so those files are analyzed once. Files that yield no metadata at all (missing command-line tool, timed out command, unreadable file) are still retried
    - Fix `processable_file` accepting unprocessable files when `content_type` with `spoofing_protection` was declared on the same attribute. The cached `asv_content_type` counted as a successful analysis, so the media analyzer never ran. Content-type keys are no longer visible to the metadata validators
    - Fix `duration` rejecting media shorter than one second. The guard meant to catch unreadable metadata truncated the duration to an integer, so a 0.5s file reported `media_metadata_missing` instead of being compared against the bounds
    - Fix `content_type` and `aspect_ratio` keeping per-validation state on the validator instance. Active Model reuses one validator per class across threads, so concurrent validations could report another record's content type or aspect ratio — and, with `spoofing_protection`, compare a file against another file's detected type
    - Fix PDF first-page dimensions for sizes with two or more fractional digits (e.g. A4 `595.276 x 841.89`). The `pdfinfo` parser used to split extra digits into a second number, so height became `8`
    - Fix `ImageAnalyzer` support cache being keyed by instance. A new analyzer is built per attachable, so the cache never hit and retained every instance (and its attachable) for the process lifetime. It is now keyed by analyzer class
    - Fix `validate_limits_of` / `validate_processable_file_of` `#allow_blank` being a no-op (the matchers included the concern but never called it). `#allow_blank` now checks the validator option
    - Fix comparison matcher `#equal_to` matching looser bounds (e.g. `less_than_or_equal_to`). It now also requires `exact ±` the smallest unit to fail
    - Fix comparison matchers `#less_than_or_equal_to` / `#greater_than_or_equal_to` / `#between` matching exclusive bounds (e.g. `less_than`). They now require the inclusive endpoint itself to pass
    - Stop inserting an `active_storage_blobs` row from a bare `valid?` on a new record. `asv_*` metadata stays in memory on the unsaved blob and is written when the record is saved. Already-persisted blobs still `save!` so the cache survives `reload`
- **MISC**
  - Add a locale key / interpolation contract spec; include `ru` in `I18n.available_locales`
  - Clarify why `file_field` skips Proc `content_type` options when inferring the HTML `accept` attribute
  - Document the `analyze.active_storage_validations` notification alongside `timeout.active_storage_validations`
  - Remove an unreachable de-duplication guard in `ASVErrorable#add_error`; every offending file already gets its own error
  - Resolve the declared content type once per attachable instead of twice, saving a `find_signed!` query for attachables passed as a signed id
  - Collapse attachable type dispatch (Blob / UploadedFile / Hash / File / Pathname / signed id) into `ASVAttachableAdapter` used by validators, analyzers, and error filenames
  - Add Dependabot for GitHub Actions and the root Gemfile; upload SimpleCov from the Ruby 3.4 / Rails 8.1 / vips CI job (artifact only; Codecov upload removed)
  - Bump CI GitHub Actions to latest majors (`actions/checkout@v7`, `actions/upload-artifact@v7`)
  - Bump development gems (mini_magick, rubocop, rubocop-performance, simplecov, sqlite3, webmock, vernier) and the local Rails pin to 8.1.3.1
  - Remove invalid `validate_attached_of(...).allow_blank` matcher example (`attached` rejects `:allow_blank`)
  - Align bench workflow Actions with CI (`checkout` / `upload-artifact` v7); pin Magika CLI to `cli/v1.1.0`; run `apt-get update` once per job
  - Raise `CommandLineToolNotInstalledError` from a shared `ContentTypeAnalyzer` ancestor so both `file` and `magika` backends can be rescued together
  - Fail the suite when SimpleCov line coverage drops below 50% (`spec/spec_helper.rb`)
 
- 4.1.0
  - **ADDED**
    - Add `with_audio` validator and `validate_with_audio_of` matcher for requiring or forbidding an audio track in video files (https://github.com/igorkasyanchuk/active_storage_validations/issues/303). Use `with_audio: true` to require audio or `with_audio: { with: false }` to forbid it. Supports per-validator `timeout:` and matcher `#timeout`.

- 4.0.0
  - **BREAKING**
    - Drop support for Rails 6.1.4, 7.0.0 (we keep support for Rails >= 7.0.1)
    - Drop support for Ruby < 3.3 (`required_ruby_version` is now `>= 3.3.0`)
    - `FormBuilder#file_field` now automatically sets the HTML `accept` attribute from `content_type` validators (https://github.com/igorkasyanchuk/active_storage_validations/pull/415). Disable globally with `ActiveStorageValidations.infer_file_field_accept = false`, or per field with `infer_accept: false`
    - Analyzer commands (`ffprobe`, `pdfinfo`, `file`, ImageMagick `identify`, libvips) now default to a 10s `command_timeout` (https://github.com/igorkasyanchuk/active_storage_validations/issues/410). Most apps are unaffected; this is breaking for uploads whose metadata analysis legitimately takes longer than 10s (e.g. very large videos on slow/network storage). Raise globally, per validator with `timeout:`, or set `nil` to restore unbounded waits — see [upgrade guide](docs/upgrade_to_4.md)
  - **ADDED**
    - Add `#except_on` matcher option to support Rails `:except_on` validation option (available since Rails 8.0) (https://github.com/igorkasyanchuk/active_storage_validations/issues/380)
    - Add optional per-validator `timeout:` and `timeout.active_storage_validations` instrumentation for analyzer commands. Timed-out analysis fails closed using existing validation errors
    - Add `#timeout` matcher option for metadata validators (`dimension`, `aspect_ratio`, `duration`, `pages`, `processable_file`) and `content_type`
    - Add `spoofing_protection: :magika` backend (Google Magika CLI) for `content_type`; `true` still means `:file`. Cache stores `asv_content_type_backend`. Matcher: `#spoofing_protection` / `#spoofing_protection(:magika)` (https://github.com/igorkasyanchuk/active_storage_validations/issues/404)
  - **FIXED**
    - Fix `dimension: { min:, max: }` when both top-level bounds are set together (previously the second bound overwrote the first in `process_options`)
    - Fix Proc options with arity 0 (e.g. `-> { 2.kilobytes..7.kilobytes }`) being called with the record argument
    - Fix metadata matchers (`aspect_ratio`, `dimension`, …) crashing with `NoMethodError` when the same attribute also has `content_type` spoofing protection (matcher `Analyzer` stub now responds to `#content_type`)
  - **MISC**
    - Add support for Ruby 4.0 in CI matrix
    - Add [AGENTS.md](AGENTS.md) with codebase guide for AI coding agents
    - Add informational `benchmark/` suite for metadata validators (cold vs cached `asv_*`, vips vs mini_magick) with CI job and checked-in baseline
    - Migrate the gem test suite from Minitest to RSpec; add `rubocop-rspec` (https://github.com/igorkasyanchuk/active_storage_validations/issues/307). Consumer matcher APIs for RSpec and Minitest/shoulda are unchanged
    - Strengthen validator specs: comparison Proc options, `total_size` multi-file sums, `media_metadata_missing` / `attachment_missing`, duration/pages several-checks validity, Rails `:except_on`
    - Correct `spoofing_protection` docs: `file`/libmagic does not load the whole file into RAM; remote blobs are still streamed to a tempfile (https://github.com/igorkasyanchuk/active_storage_validations/issues/376)

  - To upgrade from version 3.x to 4.x, please read the [upgrade guide](docs/upgrade_to_4.md)

- 3.0.6
  - Fix `processable_file` rejecting formats with libvips untrusted loaders (e.g. SVG) after Rails enables `Vips.block_untrusted(true)` (https://github.com/igorkasyanchuk/active_storage_validations/issues/423). No impact on Rails versions that do not enable this Vips change (before 7.2.3.2 / 8.0.5.1 / 8.1.3.1, unless the app blocks untrusted loaders itself).
  - Fix validation of multiple new attachables with nil blob ids (https://github.com/igorkasyanchuk/active_storage_validations/pull/422) @tmnb

- 3.0.5
  - Fix issue when uploading a Blob and signed_id String that references the same Blob (https://github.com/igorkasyanchuk/active_storage_validations/issues/419)

- 3.0.4
  - Add `filename` error options for direct uploads (https://github.com/igorkasyanchuk/active_storage_validations/pull/414).

- 3.0.3
  - Fix issue with pdf having decimal dimensions (e.g. 200.3 pt) (https://github.com/igorkasyanchuk/active_storage_validations/issues/401) @tekin
  - Fix typos in I18n variables for `sv`, `uk`, `vi` and `zh-CN` locales, improve I18n issue detection (https://github.com/igorkasyanchuk/active_storage_validations/pull/403) @miry
  - Remove useless checks for parent relation, this bug was present from Rails `8.0.2` until `8.0.4` (excluded), because of Rails own bug (https://github.com/igorkasyanchuk/active_storage_validations/issues/377) @mth0158

- 3.0.2
  - Fix issue with active_storage_validations metadata not being saved if only running a `valid?` call  (https://github.com/igorkasyanchuk/active_storage_validations/issues/361)
  - Fix typo for English dimension translations (#https://github.com/igorkasyanchuk/active_storage_validations/issues/395)

- 3.0.1
  - Fix translation issues for German keys for pdf `pages` validator (`pages_not_greater_than_or_equal_to` / `pages_not_equal_to`)
  - Fix translation issues for Japanese keys (#https://github.com/igorkasyanchuk/active_storage_validations/issues/392)

- 3.0.0
  - Allow to perform dimension / aspect_ratio validations on single page pdf (https://github.com/igorkasyanchuk/active_storage_validations/pull/374)
  - Added `pages` validator to validate pdf number of pages (https://github.com/igorkasyanchuk/active_storage_validations/pull/374)
  - Added `equal_to` option to `duration`, `size`and `total_size` validators (https://github.com/igorkasyanchuk/active_storage_validations/pull/386)
  - To upgrade from version 2.x to 3.x, please read the [upgrade guide](docs/upgrade_to_3.md)

- 2.0.4
  - Fix issue when updating a child record through a parent (like: parent_model.update(child_attributes: { image: file })) for Rails >= 8.0.2 (https://github.com/igorkasyanchuk/active_storage_validations/pull/378)
  - Fix issue causing a stack error too deep edge case (not reproductible) because of the `after: :load_config_initializers` option (https://github.com/igorkasyanchuk/active_storage_validations/pull/382)

- 2.0.3
  - Allow to pass an Array, a splatted Array, or a single string for allowing / rejecting content_type matcher methods (https://github.com/igorkasyanchuk/active_storage_validations/pull/372)
  - Fix issue when an attachment was missing on a blob (https://github.com/igorkasyanchuk/active_storage_validations/pull/373)

- 2.0.2
  - Fix undesirable mutation of Marcel::TYPE_EXTS (https://github.com/igorkasyanchuk/active_storage_validations/issues/356)
  - Fix gem loading issue with Marcel custom initialisers (https://github.com/igorkasyanchuk/active_storage_validations/issues/355)

- 2.0.1
  - Fix for invalid content type validation ([PR #347](https://github.com/igorkasyanchuk/active_storage_validations/pull/347))
  - Fix issue with custom_metadata not working with external services such as S3 ([PR #349](https://github.com/igorkasyanchuk/active_storage_validations/pull/349))
  - Fix issue when using several matchers using different metadata keys ([PR #351](https://github.com/igorkasyanchuk/active_storage_validations/pull/351))

- 2.0.0
  - We are happy to release the `active_storage_validations` version 2! This major version add several features such as:
    - Add support for video & audio files
      - `dimension` validator now supports video files
      - `aspect_ratio` validator now supports video files
      - `processable_image` validator is now `processable_file` validator and supports image/video/audio
    - New validator added:
      -  `duration` validator has been added for audio / video files
    - Major performance improvement have been added: we now only perform the expensive io analysis operation on the newly attached files
    - All error messages have been given an upgrade and new variables that you can use
    - Complete rewrite of gem README
  - To upgrade from version 1.x to 2.x, please read the [upgrade guide](docs/upgrade_to_2.md)
  - Find the associated PRs here:
    - https://github.com/igorkasyanchuk/active_storage_validations/pull/310
    - https://github.com/igorkasyanchuk/active_storage_validations/pull/341

- 1.4.0
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/324
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/326
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/332
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/327
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/325
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/294

- 1.3.5
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/322
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/318
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/313
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/312
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/306
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/300
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/299

- 1.3.4
  Bug fixes:
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/296
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/297

- 1.3.3
  Bug fixes:
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/290/files
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/289/files
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/288/files

- 1.3.2
  Bug fixes:
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/284
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/285
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/286

- 1.3.0
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/256
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/268
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/267
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/263

- 1.2.0
  Many improvements and fixes:
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/236
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/237
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/238
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/240
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/245
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/248
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/251
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/250
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/247
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/252
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/253
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/262


- 1.1.4
  Many improvements and fixes:
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/235
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/233
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/232
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/229
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/228
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/226
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/161
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/153
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/221
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/220


- 1.1.3
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/217/files
  - drop Rails 6.0 from CI
  - added Rails 7.1 to CI

- 1.1.2
  - https://github.com/igorkasyanchuk/active_storage_validations/issues/213
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/214
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/206
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/208

- 1.1.1
  - https://github.com/igorkasyanchuk/active_storage_validations/pull/202

- 1.0.4
  - Support for StringIO attachments https://github.com/igorkasyanchuk/active_storage_validations/pull/176
  - Support libvips < 8.8 https://github.com/igorkasyanchuk/active_storage_validations/pull/185
  - Test against Ruby 3.2

- 1.0.3
  - Fix missing block when using valid? method https://github.com/igorkasyanchuk/active_storage_validations/pull/174

- 1.0.2
  - Support using allowing and rejecting together on content type matcher https://github.com/igorkasyanchuk/active_storage_validations/pull/172

- 1.0.1
  - add ProcessableImageValidator https://github.com/igorkasyanchuk/active_storage_validations/pull/168
  - fix slowness https://github.com/igorkasyanchuk/active_storage_validations/pull/169

- 1.0.0
  - allow Procs as an input for validation options https://github.com/igorkasyanchuk/active_storage_validations/pull/135/files
  - new translation zh-CN https://github.com/igorkasyanchuk/active_storage_validations/pull/162
  - drop support of Rails 5.2 (in tests, but in reality it should work, just check PR in this version)

- 0.9.8
  - Fix a file extension issue in Metadata#read_image https://github.com/igorkasyanchuk/active_storage_validations/pull/148/files
  - Dynamic exception class https://github.com/igorkasyanchuk/active_storage_validations/pull/150
  - Display All Validation Errors https://github.com/igorkasyanchuk/active_storage_validations/pull/152

- 0.9.7
  - tests for Rails 7 and Ruby 3.1 https://github.com/igorkasyanchuk/active_storage_validations/pull/143
  - Fix pt-BR translations https://github.com/igorkasyanchuk/active_storage_validations/pull/132
  - Remove references to image/jpg content type https://github.com/igorkasyanchuk/active_storage_validations/pull/144
  - missing relationship in dummy app https://github.com/igorkasyanchuk/active_storage_validations/pull/142
  - References Marcel::TYPES only for Rails < 6.1 https://github.com/igorkasyanchuk/active_storage_validations/pull/138
  - better clarify how to define between size https://github.com/igorkasyanchuk/active_storage_validations/pull/133
  - Add vips support for aspect ratio and dimension validators https://github.com/igorkasyanchuk/active_storage_validations/pull/140

- 0.9.6
  - Add min_size and max_size to :file_size_out_of_range error message https://github.com/igorkasyanchuk/active_storage_validations/pull/134
  - Reference Marcel::EXTENSIONS https://github.com/igorkasyanchuk/active_storage_validations/pull/137

- 0.9.5
  - add latest Rails support in tests https://github.com/igorkasyanchuk/active_storage_validations/pull/126
  - file permissions set to 0644 https://github.com/igorkasyanchuk/active_storage_validations/pull/125
  - use Marcel to detect the correct content_type https://github.com/igorkasyanchuk/active_storage_validations/pull/123
  - enable CI for pull requests https://github.com/igorkasyanchuk/active_storage_validations/pull/124

- 0.9.4
  - Add with_message for dimension_validator_matcher  https://github.com/igorkasyanchuk/active_storage_validations/pull/117
  - Fix typo in tests https://github.com/igorkasyanchuk/active_storage_validations/pull/119
  - Raise error when undefined mime type symbol is given https://github.com/igorkasyanchuk/active_storage_validations/pull/120
  - Enable to set message on error of attached validator https://github.com/igorkasyanchuk/active_storage_validations/pull/121


- 0.9.3
  - Added Vietnamese translation https://github.com/igorkasyanchuk/active_storage_validations/pull/108
  - Allow regex in content_type arrays https://github.com/igorkasyanchuk/active_storage_validations/pull/104
  - fixes for spanish translation https://github.com/igorkasyanchuk/active_storage_validations/pull/114, https://github.com/igorkasyanchuk/active_storage_validations/pull/115/

- 0.9.2
  - moved to github actions (@StefSchenkelaars)
  - better support for ruby 3, rails 6.1 (@StefSchenkelaars)

- 0.9.1
  - ensure to detach attachment before validating attached https://github.com/igorkasyanchuk/active_storage_validations/pull/81
  - fixing UK translations https://github.com/igorkasyanchuk/active_storage_validations/pull/92
  - added ES translation https://github.com/igorkasyanchuk/active_storage_validations/pull/90
  - Rails 6.1 support https://github.com/igorkasyanchuk/active_storage_validations/pull/94
  - added dutch translation https://github.com/igorkasyanchuk/active_storage_validations/pull/97
  - fix deprecation warnings for Ruby 2.7 https://github.com/igorkasyanchuk/active_storage_validations/pull/100

- 0.9.0
  - added Turkish translation https://github.com/igorkasyanchuk/active_storage_validations/pull/75
  - fixed attached matcher https://github.com/igorkasyanchuk/active_storage_validations/pull/79

- 0.8.9
  - better DE translations

- 0.8.8
  - Fix something wrong with params: https://github.com/igorkasyanchuk/active_storage_validations/pull/66 @High5Apps
  - added Janapese language (@willnet)

- 0.8.7
  - added test matchers https://github.com/igorkasyanchuk/active_storage_validations/pull/56

- 0.8.6
  - added FR, RU, UK translations

- 0.8.5
  - small tweaks

- 0.8.4
  - fixed error messages for aspect ratio validation PR #44
  - better limit validation for rails 6 PR #45

- 0.8.3
  - added pt-BR translation PR #40

- 0.8.2
  - allows to pass Regexp for a content type validation: `validates :avatar, content_type: /\Aimage\/.*\z/`

- 0.8.1
  - allows to pass symbol for a content type validation: `validates :avatar, attached: true, content_type: :png`

- 0.8.0
  - added aspect ratio validator
  - support for Rails 5.2 and Rails 6

- 0.7.1
  - added dimension validator

