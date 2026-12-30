# frozen_string_literal: true

require "rails_helper"

RSpec.describe ActiveStorageValidations::DurationValidator do
  let(:validator_test_class) { Duration::Validator }
  let(:params) { {} }

  # Expected duration value for the I18n.locale active when the expectation runs
  # (error messages are checked in every bundled locale).
  # Decimal seconds follow the locale's separator ("2,024 secondes").
  def seconds_in_words(seconds)
    localized do
      connectors = I18n.t("active_storage_validations.duration.connectors")
      ActiveSupport::Duration.build(seconds).parts
        .map do |unit, count|
          words = I18n.t("active_storage_validations.duration.#{unit}", count: count)
          count.is_a?(Integer) ? words : words.sub(count.to_s, ActiveSupport::NumberHelper.number_to_delimited(count))
        end
        .to_sentence(locale: false, **connectors)
    end
  end

  describe "ASVAttachable shared behavior" do
    it_behaves_like "ASVAttachable"
  end

  describe "#initialize_error_options" do
    it_behaves_like "ASVErrorable"
  end

  describe "#check_validity!" do
    it_behaves_like "checks validator validity"

    describe ":precision" do
      subject(:validator) { described_class.new(attributes: [ :file ], less_than: 1.minute, precision: precision) }

      [ 0, 1, 3 ].each do |value|
        context "when it is #{value}" do
          let(:precision) { value }

          it { expect { validator }.not_to raise_error }
        end
      end

      [ 4, -1, 1.5, "1", nil ].each do |value|
        context "when it is #{value.inspect}" do
          let(:precision) { value }

          it "raises an error at validator initialization" do
            expect { validator }.to raise_error(ArgumentError, /You must pass an Integer from 0 to 3 to :precision/)
          end
        end
      end
    end
  end

  describe "Validator checks" do
    let(:model) { validator_test_class::Check.new(params) }

    it_behaves_like "works fine with attachables"


    describe ":less_than" do
      let(:file_having_lower_than_less_than_option) { audio_1s }
      let(:file_having_exact_less_than_option) { audio_2s }
      let(:file_having_higher_than_less_than_option) { audio_5s }
      let(:error_name) { "duration_not_less_than" }
      let(:error_options_for_file_having_exact_less_than_option) do
        {
          duration: seconds_in_words(2.024),
          filename: file_having_exact_less_than_option[:filename],
          min: nil,
          max: seconds_in_words(2)
        }
      end
      let(:error_options_for_file_having_higher_than_less_than_option) do
        {
          duration: seconds_in_words(5.029),
          filename: file_having_higher_than_less_than_option[:filename],
          min: nil,
          max: seconds_in_words(2)
        }
      end

      it_behaves_like "comparison less_than option"
    end

    describe ":less_than_or_equal_to" do
      let(:file_having_lower_than_less_than_or_equal_to_option) { audio_1s }
      let(:file_having_exact_less_than_or_equal_to_option) { audio_2s }
      let(:file_having_higher_than_less_than_or_equal_to_option) { audio_5s }
      let(:error_name) { "duration_not_less_than_or_equal_to" }
      let(:error_options_for_file_having_exact_less_than_or_equal_to_option) do
        {
          duration: seconds_in_words(2.024),
          filename: file_having_exact_less_than_or_equal_to_option[:filename],
          min: nil,
          max: seconds_in_words(3)
        }
      end
      let(:error_options_for_file_having_higher_than_less_than_or_equal_to_option) do
        {
          duration: seconds_in_words(5.029),
          filename: file_having_higher_than_less_than_or_equal_to_option[:filename],
          min: nil,
          max: seconds_in_words(3)
        }
      end

      it_behaves_like "comparison less_than_or_equal_to option"
    end

    describe ":greater_than" do
      let(:file_having_lower_than_greater_than_option) { audio_1s }
      let(:file_having_exact_greater_than_option) { audio_7s }
      let(:file_having_higher_than_greater_than_option) { audio_10s }
      let(:error_name) { "duration_not_greater_than" }
      let(:error_options_for_file_having_lower_than_greater_than_option) do
        {
          duration: seconds_in_words(1.032),
          filename: file_having_lower_than_greater_than_option[:filename],
          min: seconds_in_words(8),
          max: nil
        }
      end
      let(:error_options_for_file_having_exact_greater_than_option) do
        {
          duration: seconds_in_words(7.014),
          filename: file_having_exact_greater_than_option[:filename],
          min: seconds_in_words(8),
          max: nil
        }
      end

      it_behaves_like "comparison greater_than option"
    end

    describe ":greater_than_or_equal_to" do
      let(:file_having_lower_than_greater_than_or_equal_to_option) { audio_1s }
      let(:file_having_exact_greater_than_or_equal_to_option) { audio_7s }
      let(:file_having_higher_than_greater_than_or_equal_to_option) { audio_10s }
      let(:error_name) { "duration_not_greater_than_or_equal_to" }
      let(:error_options_for_file_having_lower_than_greater_than_or_equal_to_option) do
        {
          duration: seconds_in_words(1.032),
          filename: file_having_lower_than_greater_than_or_equal_to_option[:filename],
          min: seconds_in_words(7),
          max: nil
        }
      end

      it_behaves_like "comparison greater_than_or_equal_to option"
    end

    describe ":between" do
      let(:file_having_lower_than_lower_bound_between_option) { audio_1s }
      let(:file_having_exact_lower_bound_between_option) { audio_2s }
      let(:file_having_between_bounds_between_option) { audio_5s }
      let(:file_having_exact_higher_bound_between_option) { audio_7s }
      let(:file_having_higher_than_higher_bound_between_option) { audio_10s }
      let(:error_name) { "duration_not_between" }
      let(:error_options_for_file_having_lower_than_lower_bound_between_option) do
        {
          duration: seconds_in_words(1.032),
          filename: file_having_lower_than_lower_bound_between_option[:filename],
          min: seconds_in_words(2),
          max: seconds_in_words(8)
        }
      end
      let(:error_options_for_file_having_higher_than_higher_bound_between_option) do
        {
          duration: seconds_in_words(10.018),
          filename: file_having_higher_than_higher_bound_between_option[:filename],
          min: seconds_in_words(2),
          max: seconds_in_words(8)
        }
      end

      it_behaves_like "comparison between option"
    end

    describe "exclusive :between (e.g. between: 2.seconds...7.seconds)" do
      let(:attribute) { :between_exclusive }
      let(:error_options) do
        {
          duration: seconds_in_words(7.014),
          filename: audio_7s[:filename],
          min: seconds_in_words(2),
          max: seconds_in_words(6.999)
        }
      end

      context "when provided with a file inside the exclusive range" do
        subject(:record) { model.public_send(attribute).attach(audio_5s) and model }

        it { is_expected_to_be_valid }
      end

      context "when provided with a file at the exclusive end bound" do
        subject(:record) { model.public_send(attribute).attach(audio_7s) and model }

        it { is_expected_not_to_be_valid }
        it { is_expected_to_include_error_message("duration_not_between", with_locales: [ "en" ], error_options: error_options) }
        it { is_expected_to_have_error_options(error_options) }
      end
    end

    describe ":equal_to" do
      let(:file_having_lower_than_equal_to_option) { audio_2s }
      let(:file_having_exact_equal_to_option) { audio_5s }
      let(:file_having_higher_than_equal_to_option) { audio_7s }
      let(:error_name) { "duration_not_equal_to" }
      let(:error_options_for_file_having_lower_than_equal_to_option) do
        {
          duration: seconds_in_words(2.024),
          filename: file_having_lower_than_equal_to_option[:filename],
          exact: seconds_in_words(5.029)
        }
      end
      let(:error_options_for_file_having_higher_than_equal_to_option) do
        {
          duration: seconds_in_words(7.014),
          filename: file_having_higher_than_equal_to_option[:filename],
          exact: seconds_in_words(5.029)
        }
      end

      it_behaves_like "comparison equal_to option"
    end

    describe ":precision" do
      context "with equal_to: 5.seconds, precision: 1 and a 5.029s file" do
        # validates :equal_to_with_precision, duration: { equal_to: 5.seconds, precision: 1 }
        subject(:record) { model.equal_to_with_precision.attach(audio_5s) and model }

        it "compares the duration rounded to tenths" do
          is_expected_to_be_valid
        end
      end

      context "when the file breaks the bound" do
        # validates :less_than_or_equal_to_with_precision, duration: { less_than_or_equal_to: 5.seconds, precision: 0 }
        subject(:record) { model.less_than_or_equal_to_with_precision.attach(audio_7s) and model }

        it "does not forward the option to errors.add, like timeout" do
          record.valid?

          expect(record.errors.details[:less_than_or_equal_to_with_precision].first).not_to have_key(:precision)
        end
      end

      context "with less_than_or_equal_to: 5.seconds, precision: 0" do
        # validates :less_than_or_equal_to_with_precision, duration: { less_than_or_equal_to: 5.seconds, precision: 0 }
        let(:attribute) { :less_than_or_equal_to_with_precision }

        context "with a 5.029s file" do
          subject(:record) { model.public_send(attribute).attach(audio_5s) and model }

          it { is_expected_to_be_valid }
        end

        context "with a 7.014s file" do
          subject(:record) { model.public_send(attribute).attach(audio_7s) and model }

          let(:error_options) do
            { duration: seconds_in_words(7), filename: audio_7s[:filename], min: nil, max: seconds_in_words(5) }
          end

          it { is_expected_not_to_be_valid }
          it { is_expected_to_include_error_message("duration_not_less_than_or_equal_to", error_options: error_options) }
        end
      end

      context "with an exclusive between: 2.seconds...7.seconds, precision: 1 and a 7.014s file" do
        # validates :between_exclusive_with_precision, duration: { between: 2.seconds...7.seconds, precision: 1 }
        subject(:record) { model.between_exclusive_with_precision.attach(audio_7s) and model }

        let(:error_options) do
          { duration: seconds_in_words(7), filename: audio_7s[:filename], min: seconds_in_words(2), max: seconds_in_words(6.9) }
        end

        it { is_expected_not_to_be_valid }
        it { is_expected_to_include_error_message("duration_not_between", with_locales: [ "en" ], error_options: error_options) }
      end
    end

    describe "Edge cases" do
      context "when the passed file is not a valid media" do
        subject(:record) { model.public_send(attribute).attach(empty_io_file) and model }

        let(:attribute) { :with_invalid_media_file }
        let(:error_options) do
          {
            filename: empty_io_file[:filename]
          }
        end

        it { is_expected_not_to_be_valid }
        it { is_expected_to_include_error_message("media_metadata_missing", error_options: error_options) }
        it { is_expected_to_have_error_options(error_options) }
      end

      context "when the passed file lasts less than a second" do
        # validates :less_than, duration: { less_than: 2.seconds }
        subject(:record) { model.less_than.attach(audio_0_5s) and model }

        it { is_expected_to_be_valid }
      end

      context "when a file lasting less than a second breaks the constraint" do
        # validates :greater_than, duration: { greater_than: 8.seconds }
        subject(:record) { model.greater_than.attach(audio_0_5s) and model }

        it { is_expected_not_to_be_valid }

        it "reports a duration error rather than unreadable metadata" do
          record.valid?

          expect(record.errors.map(&:type)).to eq([ :duration_not_greater_than ])
        end
      end

      context "when the audio container carries the duration but the stream does not (WebM / Opus)" do
        # validates :less_than, duration: { less_than: 2.seconds }
        subject(:record) { model.less_than.attach(audio_3s_webm) and model }

        let(:error_options) do
          {
            duration: seconds_in_words(3.008),
            filename: audio_3s_webm[:filename],
            min: nil,
            max: seconds_in_words(2)
          }
        end

        it { is_expected_not_to_be_valid }
        it { is_expected_to_include_error_message("duration_not_less_than", error_options: error_options) }
        it { is_expected_to_have_error_options(error_options) }
      end

      describe "when the attached file is missing from storage" do
        let(:attribute) { :less_than }
        let(:file_for_attachment_missing) { audio_1s }

        it_behaves_like "reports attachment_missing"
      end

      describe "sub-second duration against an exclusive bound" do
        # rubocop:disable RSpec/AnyInstance -- validator instantiated by Active Model
        def stub_duration(seconds)
          allow_any_instance_of(described_class).to receive(:metadata_for).and_return({ duration: seconds })
        end
        # rubocop:enable RSpec/AnyInstance

        context "when the file is 1.96s and the bound is less_than: 2.seconds" do
          subject(:record) { model.less_than.attach(audio_5s) and model }

          before { stub_duration(1.96) }

          it { is_expected_to_be_valid }
        end

        # The analyzed duration is rounded to the precision (milliseconds), not
        # truncated: 1.9996s is 2.000s.
        context "when the file is 1.9996s and the bound is less_than: 2.seconds" do
          subject(:record) { model.less_than.attach(audio_5s) and model }

          before { stub_duration(1.9996) }

          it { is_expected_not_to_be_valid }
        end

        context "when the file is 1.9994s and the bound is less_than: 2.seconds" do
          subject(:record) { model.less_than.attach(audio_5s) and model }

          before { stub_duration(1.9994) }

          it { is_expected_to_be_valid }
        end

        context "when the file is 2.04s and the bound is less_than_or_equal_to: 2.seconds" do
          subject(:record) { model.less_than_or_equal_to_two.attach(audio_5s) and model }

          before { stub_duration(2.04) }

          it { is_expected_not_to_be_valid }
        end
      end
    end
  end

  describe "Blob Metadata" do
    let(:attachable) do
      {
        io: open_fixture(Rails.root.join("public", "audio.mp3")),
        filename: "audio.mp3",
        content_type: "audio/mp3"
      }
    end

    it_behaves_like "is performance optimized"

    context "when the analyzer cannot extract the requested metadata" do
      subject(:model) { Duration::Validator::IsPerformanceOptimized.new }

      before { model.is_performance_optimized.attach(pdf_150x150_file) }

      it "memoizes the unavailable duration on the blob" do
        model.valid?

        expect(model.is_performance_optimized.blob.active_storage_validations_metadata).to include(duration: "")
      end

      it "does not analyze the file again on the next validation" do
        analyzer = instance_double(ActiveStorageValidations::Analyzer::PdfAnalyzer)
        allow(ActiveStorageValidations::Analyzer::PdfAnalyzer).to receive(:new).and_return(analyzer)
        allow(analyzer).to receive(:metadata).and_return({ width: 150, height: 150, pages: 1 })

        2.times { model.valid? }

        expect(analyzer).to have_received(:metadata).once
      end
    end
  end

  describe "Rails options" do
    it_behaves_like "works with all rails common validation options"

    it_behaves_like "interpolates custom message placeholders" do
      let(:file_not_matching_placeholders) { audio_5s }
      let(:message_for_unanalyzable_file) { "With message placeholders must be under 2 seconds (got )" }
      let(:message_for_file_not_matching) { "With message placeholders must be under 2 seconds (got 5.029 seconds)" }
    end

    # Raw options are no longer message values since 5.0 (upgrade guide).
    describe "custom message interpolating a raw option" do
      subject(:model) { validator_test_class::WithMessage.new(params) }

      before { model.with_message_raw_option.attach(audio_5s) }

      it "still raises" do
        model.valid?

        expect { model.errors.full_messages }.to raise_error(I18n::MissingInterpolationArgument, /less_than/)
      end
    end
  end

  describe "duration values in error messages" do
    subject(:duration_in_words) { validator.send(:format_bound_value, seconds) }

    let(:validator) { described_class.new(attributes: :file, less_than: 1.minute) }

    {
      en: {
        1 => "1 second", 2.5 => "2.5 seconds", 5.029 => "5.029 seconds", 5.0 => "5 seconds", 90 => "1 minute and 30 seconds",
        61.234 => "1 minute and 1.234 seconds", 3661 => "1 hour, 1 minute, and 1 second", 4.9996 => "5 seconds"
      },
      fr: { 1 => "1 seconde", 90 => "1 minute et 30 secondes", 3661 => "1 heure, 1 minute et 1 seconde" },
      de: { 90 => "1 Minute und 30 Sekunden" },
      ja: { 90 => "1分30秒", 3661 => "1時間1分1秒" },
      pl: { 1 => "1 sekunda", 5 => "5 sekund" }
    }.each do |locale, expectations|
      context "with the #{locale} locale" do
        around { |example| I18n.with_locale(locale) { example.run } }

        expectations.each do |value, expected|
          context "with #{value} seconds" do
            let(:seconds) { value }

            it { is_expected.to eq(expected) }
          end
        end
      end
    end

    context "with a locale the gem does not ship" do
      around do |example|
        enforce_available_locales = I18n.enforce_available_locales
        I18n.enforce_available_locales = false
        I18n.with_locale(:pt) { example.run }
      ensure
        I18n.enforce_available_locales = enforce_available_locales
      end

      let(:seconds) { 90 }

      it "falls back to the English wording" do
        expect(duration_in_words).to eq("1 minute and 30 seconds")
      end
    end

    context "with a zero duration" do
      let(:seconds) { 0 }

      it "renders seconds like ActiveSupport::Duration#inspect" do
        expect(duration_in_words).to eq("0 seconds")
      end
    end

    context "with a decimal duration in a locale using a decimal comma" do
      around do |example|
        I18n.backend.store_translations(:fr, number: { format: { separator: ",", delimiter: " " } })
        I18n.with_locale(:fr) { example.run }
      ensure
        I18n.reload!
      end

      let(:seconds) { 1.5 }

      it "localizes the number" do
        expect(duration_in_words).to eq("1,5 secondes")
      end
    end

    # rails-i18n style pluralization: CLDR "few" / "many" forms
    context "with a locale whose plural rules have few and many forms" do
      around do |example|
        original_backend = I18n.backend
        I18n.backend = Class.new(I18n::Backend::Simple) { include I18n::Backend::Pluralization }.new
        I18n.backend.store_translations(:ru, i18n: { plural: { rule: east_slavic_plural_rule } })
        I18n.with_locale(:ru) { example.run }
      ensure
        I18n.backend = original_backend
      end

      let(:east_slavic_plural_rule) do
        lambda do |n|
          next :other unless n.is_a?(Integer)

          if n % 10 == 1 && n % 100 != 11 then :one
          elsif (2..4).cover?(n % 10) && !(12..14).cover?(n % 100) then :few
          else :many
          end
        end
      end

      { 1 => "1 секунда", 2 => "2 секунды", 5 => "5 секунд", 21 => "21 секунда", 1.5 => "1.5 секунд" }.each do |count, words|
        context "when the duration is #{count} seconds" do
          let(:seconds) { count }

          it { is_expected.to eq(words) }
        end
      end
    end
  end
end
