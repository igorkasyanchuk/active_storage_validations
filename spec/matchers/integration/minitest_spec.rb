# frozen_string_literal: true

require "rails_helper"
require "open3"
require "tmpdir"

# The matchers are also used from Minitest (shoulda-context or plain asserts),
# where RSpec and rspec-mocks are not loaded. 4.1.1 shipped a regression that
# only showed there (the matchers needed minitest-mock on Minitest 6): run
# them in a process that never loads RSpec.
RSpec.describe "Matchers used from Minitest" do
  subject(:result) do
    Open3.capture3(
      { "DATABASE_URL" => "sqlite3:#{File.join(dir, 'minitest.sqlite3')}", "NO_COVERAGE" => "1" },
      RbConfig.ruby, "-rbundler/setup", "-I", File.join(root, "lib"), "-e", script,
      chdir: root
    )
  end

  let(:root) { File.expand_path("../../..", __dir__) }
  let(:dir) { Dir.mktmpdir }
  let(:script) do
    <<~RUBY
      require "combustion"
      Combustion.path = "test/dummy"
      Combustion.initialize!(:active_record, :active_storage, :active_job) do
        config.active_job.queue_adapter = :inline
        config.active_storage.previewers = []
      end
      require "active_support/test_case"
      require "minitest/autorun"
      require "active_storage_validations/matchers"

      class MatchersTest < ActiveSupport::TestCase
        include ActiveStorageValidations::Matchers
        # shoulda-context style: `should validate_size_of(...)` builds the
        # matcher at class level.
        extend ActiveStorageValidations::Matchers
        CLASS_LEVEL_MATCHER = validate_size_of(:less_than).less_than(2.kilobytes)

        # On Rails 7.0 the rspec-rails railtie defines an empty RSpec module:
        # what matters is that no RSpec runner, mocks nor expectations exist.
        test "RSpec is not loaded" do
          assert_nil defined?(::RSpec::Core)
          assert_nil defined?(::RSpec::Mocks)
          assert_nil defined?(::RSpec::Expectations)
        end

        test "a matcher built at class level" do
          assert CLASS_LEVEL_MATCHER.matches?(Size::Matcher)
        end

        {
          "size" => [ -> { validate_size_of(:less_than).less_than(2.kilobytes) }, -> { validate_size_of(:less_than).less_than(3.kilobytes) }, Size::Matcher ],
          "total_size" => [ -> { validate_total_size_of(:less_than).less_than(2.kilobytes) }, -> { validate_total_size_of(:less_than).less_than(3.kilobytes) }, TotalSize::Matcher ],
          "duration" => [ -> { validate_duration_of(:less_than).less_than(2.seconds) }, -> { validate_duration_of(:less_than).less_than(3.seconds) }, Duration::Matcher ],
          "pages" => [ -> { validate_pages_of(:less_than).less_than(2) }, -> { validate_pages_of(:less_than).less_than(3) }, Pages::Matcher ],
          "dimension" => [ -> { validate_dimensions_of(:width_exact).width(150) }, -> { validate_dimensions_of(:width_exact).width(151) }, Dimension::Matcher ],
          "aspect_ratio" => [ -> { validate_aspect_ratio_of(:allowing_one_square).allowing(:square) }, -> { validate_aspect_ratio_of(:allowing_one_square).allowing(:portrait) }, AspectRatio::Matcher ],
          "content_type" => [ -> { validate_content_type_of(:allowing_one).allowing(:png).rejecting(:gif) }, -> { validate_content_type_of(:allowing_one).allowing(:gif) }, ContentType::Matcher ],
          "limit" => [ -> { validate_limits_of(:min_max).min(1).max(5) }, -> { validate_limits_of(:min_max).min(2).max(5) }, Limit::Matcher ],
          "attached" => [ -> { validate_attached_of(:required) }, -> { validate_attached_of(:not_required) }, Attached::Matcher ],
          "processable_file" => [ -> { validate_processable_file_of(:processable) }, -> { validate_processable_file_of(:not_processable) }, ProcessableFile::Matcher ],
          "with_audio" => [ -> { validate_with_audio_of(:with_audio) }, -> { validate_with_audio_of(:with_audio).without_audio }, WithAudio::Matcher ]
        }.each do |name, (matching, not_matching, klass)|
          test "\#{name} matches its validator" do
            assert instance_exec(&matching).matches?(klass)
          end

          test "\#{name} does not match another validator" do
            refute instance_exec(&not_matching).matches?(klass)
          end
        end
      end
    RUBY
  end

  after { FileUtils.rm_rf(dir) }

  it "runs the matchers without RSpec" do
    output, errors, status = result

    expect(status).to be_success, "#{output}\n#{errors}"
    expect(output).to include("24 runs, 26 assertions, 0 failures, 0 errors")
  end
end
