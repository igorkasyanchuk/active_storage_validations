# frozen_string_literal: true

require "rails_helper"

RSpec.describe "command timeout integration" do
  after do
    ActiveStorageValidations.command_timeout = 10.seconds
  end

  describe "#analyzer_timeout_options" do
    subject(:timeout_options) { validator.send(:analyzer_timeout_options) }

    context "when timeout is set on the validator" do
      let(:validator) do
        ActiveStorageValidations::DurationValidator.new(
          attributes: [ :audio ],
          less_than: 5.minutes,
          timeout: 2.seconds
        )
      end

      it "passes timeout through to analyzers" do
        expect(timeout_options).to eq({ timeout: 2.seconds })
      end
    end

    context "when timeout is absent" do
      let(:validator) do
        ActiveStorageValidations::DurationValidator.new(
          attributes: [ :audio ],
          less_than: 5.minutes
        )
      end

      it "does not pass timeout" do
        expect(timeout_options).to eq({})
      end
    end

    context "when timeout is explicitly nil" do
      let(:validator) do
        ActiveStorageValidations::ProcessableFileValidator.new(
          attributes: [ :has_to_be_processable ],
          timeout: nil
        )
      end

      it "passes nil to disable the deadline" do
        expect(timeout_options).to eq({ timeout: nil })
      end
    end
  end

  describe "timeout validity" do
    validators = {
      ActiveStorageValidations::AspectRatioValidator => { with: :square },
      ActiveStorageValidations::ContentTypeValidator => { with: :png, spoofing_protection: true },
      ActiveStorageValidations::DimensionValidator => { width: 150 },
      ActiveStorageValidations::DurationValidator => { less_than: 5.minutes },
      ActiveStorageValidations::PagesValidator => { less_than: 5 },
      ActiveStorageValidations::ProcessableFileValidator => {},
      ActiveStorageValidations::WithAudioValidator => {}
    }

    validators.each do |validator_class, check_options|
      describe validator_class.name.demodulize do
        subject(:validator) { validator_class.new(attributes: [ :file ], **check_options, timeout: timeout) }

        [ 2.seconds, 0.5, nil ].each do |valid_timeout|
          context "with timeout: #{valid_timeout.inspect}" do
            let(:timeout) { valid_timeout }

            it { expect { validator }.not_to raise_error }
          end
        end

        [ 0, -1, "5", ->(_record) { 5 } ].each do |invalid_timeout|
          context "with timeout: #{invalid_timeout.inspect}" do
            let(:timeout) { invalid_timeout }

            it "raises an error at validator initialization" do
              expect { validator }.to raise_error(ArgumentError, /You must pass a positive number of seconds, or nil to disable it, to :timeout/)
            end
          end
        end
      end
    end

    describe "ActiveStorageValidations.command_timeout=" do
      [ 0, -1, "5", ->(_record) { 5 } ].each do |invalid_timeout|
        context "with #{invalid_timeout.inspect}" do
          it "raises an error and keeps the previous timeout" do
            expect { ActiveStorageValidations.command_timeout = invalid_timeout }
              .to raise_error(ArgumentError, /command_timeout must be a positive number of seconds, or nil to disable it/)
            expect(ActiveStorageValidations.command_timeout).to eq(10.seconds)
          end
        end
      end

      it "accepts nil to disable the deadline" do
        ActiveStorageValidations.command_timeout = nil

        expect(ActiveStorageValidations.command_timeout).to be_nil
      end
    end
  end

  # A validator's `timeout:` must reach the analyzer it runs: without it the
  # analysis silently falls back to the global command_timeout (10 seconds).
  describe "validator timeout reaching the analyzers" do
    subject(:record) { klass.new(title: "Title").tap { |model| model.file.attach(file) } }

    let(:klass) do
      validations = self.validations
      Class.new(ApplicationRecord) do
        self.table_name = "projects"
        def self.name = "TimeoutPassThroughCheck"

        has_one_attached :file
        validates :file, **validations
      end
    end

    def analyzer_spy(analyzer_class)
      allow(analyzer_class).to receive(:new).and_call_original
      analyzer_class
    end

    {
      "dimension (image)" => [ { dimension: { width: { max: 1000 }, timeout: 30.seconds } }, :image_150x150_file, :image ],
      "aspect_ratio (image)" => [ { aspect_ratio: { with: :square, timeout: 30.seconds } }, :image_150x150_file, :image ],
      "processable_file (image)" => [ { processable_file: { timeout: 30.seconds } }, :image_150x150_file, :image ],
      "duration (audio)" => [ { duration: { less_than: 1.minute, timeout: 30.seconds } }, :audio_file, ActiveStorageValidations::Analyzer::AudioAnalyzer ],
      "duration (video)" => [ { duration: { less_than: 1.minute, timeout: 30.seconds } }, :video_file, ActiveStorageValidations::Analyzer::VideoAnalyzer ],
      "with_audio (video)" => [ { with_audio: { with: false, timeout: 30.seconds } }, :video_file, ActiveStorageValidations::Analyzer::VideoAnalyzer ],
      "pages (pdf)" => [ { pages: { less_than: 10, timeout: 30.seconds } }, :pdf_150x150_file, ActiveStorageValidations::Analyzer::PdfAnalyzer ],
      "content_type spoofing_protection: :file" => [ { content_type: { with: :png, spoofing_protection: :file, timeout: 30.seconds } }, :image_150x150_file, ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::File ]
    }.each do |description, (validations, file, analyzer)|
      context "with #{description}" do
        let(:validations) { validations }
        let(:file) { public_send(file) }
        let(:analyzer_class) do
          next analyzer unless analyzer == :image

          ActiveStorage.variant_processor == :vips ? ActiveStorageValidations::Analyzer::ImageAnalyzer::Vips : ActiveStorageValidations::Analyzer::ImageAnalyzer::ImageMagick
        end

        it "builds the analyzer with the validator timeout" do
          analyzer_spy(analyzer_class)
          record.valid?
          expect(analyzer_class).to have_received(:new).with(anything, timeout: 30.seconds)
        end
      end
    end

    context "with content_type spoofing_protection: :magika" do
      let(:validations) { { content_type: { with: :png, spoofing_protection: :magika, timeout: 30.seconds } } }
      let(:file) { image_150x150_file }
      let(:magika) { ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::Magika }

      it "builds the analyzer with the validator timeout" do
        allow(magika).to receive(:new).and_return(
          instance_double(magika, content_type: { content_type: "image/png", content_type_backend: "magika" })
        )
        record.valid?
        expect(magika).to have_received(:new).with(anything, timeout: 30.seconds)
      end
    end

    context "without a validator timeout" do
      let(:validations) { { pages: { less_than: 10 } } }
      let(:file) { pdf_150x150_file }

      it "lets the analyzer use the global command_timeout" do
        analyzer_spy(ActiveStorageValidations::Analyzer::PdfAnalyzer)
        record.valid?
        expect(ActiveStorageValidations::Analyzer::PdfAnalyzer).to have_received(:new).with(anything)
      end
    end
  end

  describe "timeout is not treated as a comparison bound" do
    context "with a duration comparison option" do
      let(:validator) do
        ActiveStorageValidations::DurationValidator.new(
          attributes: [ :audio ],
          less_than: 5.minutes,
          timeout: 2.seconds
        )
      end

      it "accepts timeout alongside the comparison option" do
        expect { validator.check_validity! }.not_to raise_error
      end

      it "keeps timeout out of flattened comparison options" do
        flat = validator.send(:flatten_options, Object.new, validator.options)

        expect(flat[:less_than]).to eq(5.minutes)
        expect(flat).not_to have_key(:timeout)
        expect(flat.key?(:equal_to)).to be(false)
      end
    end

    context "with a size comparison option" do
      let(:validator) do
        ActiveStorageValidations::SizeValidator.new(
          attributes: [ :file ],
          less_than: 1.megabyte,
          timeout: 3.seconds
        )
      end

      it "accepts timeout alongside the comparison option" do
        expect { validator.check_validity! }.not_to raise_error
      end

      it "keeps timeout out of flattened comparison options" do
        flat = validator.send(:flatten_options, Object.new, validator.options)

        expect(flat[:less_than]).to eq(1.megabyte)
        expect(flat).not_to have_key(:timeout)
      end
    end
  end

  context "when analysis returns empty metadata after a timeout" do
    subject(:valid) { model.valid? }

    before do
      # rubocop:disable RSpec/AnyInstance -- analyzer created internally by the validator
      allow_any_instance_of(ActiveStorageValidations::Analyzer::ImageAnalyzer::ImageMagick).to receive(:metadata).and_return({})
      allow_any_instance_of(ActiveStorageValidations::Analyzer::ImageAnalyzer::Vips).to receive(:metadata).and_return({})
      # rubocop:enable RSpec/AnyInstance
      model.has_to_be_processable.attach(image_150x150_file)
    end

    let(:model) { ProcessableFile::Validator::Check.new }

    it "is invalid" do
      expect(valid).to be(false)
    end

    it "adds the existing file_not_processable error" do
      valid
      expect(
        model.errors.map { |error| error.options[:validator_type] }
      ).to include(:processable_file)
    end
  end

  context "when duration analysis returns empty metadata after a timeout" do
    subject(:valid) { model.valid? }

    before do
      # rubocop:disable RSpec/AnyInstance -- analyzer created internally by the validator
      allow_any_instance_of(ActiveStorageValidations::Analyzer::VideoAnalyzer).to receive(:metadata).and_return({})
      allow_any_instance_of(ActiveStorageValidations::Analyzer::AudioAnalyzer).to receive(:metadata).and_return({})
      # rubocop:enable RSpec/AnyInstance
      model.less_than.attach(audio_file)
    end

    let(:model) { Duration::Validator::Check.new }

    it "is invalid" do
      expect(valid).to be(false)
    end

    it "adds the existing media_metadata_missing error" do
      valid
      expect(model.errors.any? { |error|
        error.type == :media_metadata_missing || error.message.include?("not a valid media file")
      }).to be(true)
    end
  end

  context "when a timeout leaves empty analysis results" do
    subject(:valid) { model.valid? }

    let(:model) { Dimension::Validator::Check.new }

    before do
      model.width_min.attach(image_500x500_file)
      # rubocop:disable RSpec/AnyInstance -- analyzer created internally by the validator
      allow_any_instance_of(ActiveStorageValidations::Analyzer::ImageAnalyzer::ImageMagick).to receive(:metadata).and_return({})
      allow_any_instance_of(ActiveStorageValidations::Analyzer::ImageAnalyzer::Vips).to receive(:metadata).and_return({})
      # rubocop:enable RSpec/AnyInstance
    end

    it "is invalid" do
      expect(valid).to be(false)
    end

    it "does not persist asv_* keys" do
      valid
      custom_keys = model.width_min.blob.metadata.fetch("custom", {}).keys
      asv_keys = custom_keys.select { |key| key.to_s.start_with?("asv_") }
      expect(asv_keys).to be_empty
    end

    context "when analysis succeeds on a later validation" do
      before do
        valid
        # rubocop:disable RSpec/AnyInstance -- analyzer created internally by the validator
        allow_any_instance_of(ActiveStorageValidations::Analyzer::ImageAnalyzer::ImageMagick).to receive(:metadata).and_call_original
        allow_any_instance_of(ActiveStorageValidations::Analyzer::ImageAnalyzer::Vips).to receive(:metadata).and_call_original
        # rubocop:enable RSpec/AnyInstance
        model.errors.clear
      end

      it "retries analysis and succeeds" do
        expect(model.valid?).to be(true)
      end
    end
  end

  context "when content_type spoofing protection times out" do
    subject(:valid) { model.valid? }

    let(:model) { ContentType::Validator::Check.new }

    before do
      model.spoofing_protection.attach(jpeg_file)
      # rubocop:disable RSpec/AnyInstance -- analyzer created internally by the validator
      allow_any_instance_of(ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::File).to receive(:content_type).and_return(nil)
      # rubocop:enable RSpec/AnyInstance
    end

    it "does not raise" do
      expect { valid }.not_to raise_error
    end

    it "is invalid" do
      expect(valid).to be(false)
    end

    it "adds a content_type error" do
      valid
      expect(model.errors.any? { |error|
        error.options[:validator_type] == :content_type ||
          error.type.to_s.include?("content_type")
      }).to be(true)
    end
  end
end
