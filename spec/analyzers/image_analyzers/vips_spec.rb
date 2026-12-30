# frozen_string_literal: true

require "rails_helper"
require "analyzers/support/analyzer_helpers"

RSpec.describe ActiveStorageValidations::Analyzer::ImageAnalyzer::Vips, image_processor: :vips do
  def self.test_rotatable_media?
    true
  end

  let(:analyzer) { described_class.new(attachable) }

  # Using a jpg file to test rotation because the behaviour is uniform among OS,
  # we tried doing it with a png file but the result was different
  # between our local machine and the CI.
  let(:media_extension) { ".png" }
  let(:media_extension_rotated) { ".jpg" }
  let(:media_filename) { "image_150x150#{media_extension}" }
  let(:media_filename_over_10ko) { "image_150x150_28ko#{media_extension}" }
  let(:media_filename_rotated) { "image_700x500_rotated_90#{media_extension_rotated}" }
  let(:media_filename_0ko) { "image_file_0ko#{media_extension}" }
  let(:media_path) { Rails.root.join("public", media_filename) }
  let(:media_io) { open_fixture(media_path) }
  let(:media_content_type) { "image/png" }
  let(:media_content_type_rotated) { "image/jpeg" }
  let(:expected_metadata) { { width: 150, height: 150 } }
  let(:expected_metadata_over_10ko) { { width: 150, height: 150 } }
  let(:expected_metadata_rotated) { { width: 700, height: 500 } }

  it_behaves_like "returns the right metadata for any attachable"
  it_behaves_like "applies the exif orientation"
  it_behaves_like "reports the displayed image size"
  it_behaves_like "reads a bracketed path as itself"

  describe "multi-frame images" do
    subject(:metadata) { analyzer.metadata }

    let(:path) { Rails.root.join("public", "image_200x100_animated.gif").to_s }
    let(:attachable) do
      {
        io: open_fixture(path),
        filename: "image_200x100_animated.gif",
        content_type: "image/gif"
      }
    end

    it "returns the dimensions of the first frame" do
      expect(metadata).to eq({ width: 200, height: 100 })
    end
  end

  describe "timeouts" do
    let(:path) { Rails.root.join("public", "image_150x150.png").to_s }
    let(:attachable) do
      {
        io: open_fixture(path),
        filename: "image_150x150.png",
        content_type: "image/png"
      }
    end
    let(:analyzer) { described_class.new(attachable, timeout: 0.1) }

    after { ActiveStorageValidations.command_timeout = 10.seconds }

    it "returns empty metadata and emits timeout when the load exceeds the deadline" do
      release = Queue.new
      events = []
      subscriber = ActiveSupport::Notifications.subscribe("timeout.active_storage_validations") do |*args|
        events << ActiveSupport::Notifications::Event.new(*args)
      end

      allow(analyzer).to receive(:open_vips_image) { release.pop; nil }
      expect(analyzer.metadata).to eq({})

      expect(events.size).to eq(1)
      expect(events.first.payload[:command]).to eq("vips")
      expect(events.first.payload[:timeout]).to be_within(0.001).of(0.1)
    ensure
      release << :done if defined?(release)
      ActiveSupport::Notifications.unsubscribe(subscriber) if defined?(subscriber) && subscriber
    end

    # ActiveStorageValidations.command_timeout = nil (or timeout: nil) disables
    # the deadline: the image is loaded in the calling thread.
    context "without a deadline" do
      let(:analyzer) { described_class.new(attachable, timeout: nil) }

      it "returns the metadata" do
        expect(analyzer.metadata).to eq({ width: 150, height: 150 })
      end

      it "does not start a load thread" do
        allow(Thread).to receive(:new).and_call_original
        analyzer.metadata
        expect(Thread).not_to have_received(:new)
      end
    end

    it "returns empty metadata when libvips raises while reading the image" do
      require "vips" # loaded by the analyzer otherwise, after this stub

      allow(analyzer).to receive(:rotated_image?).and_raise(::Vips::Error, "corrupt header")
      expect(analyzer.metadata).to eq({})
    end

    it "returns empty metadata for unsupported files without raising" do
      allow(analyzer).to receive(:open_vips_image).and_return(nil)
      expect(analyzer.metadata).to eq({})
    end
  end
end
