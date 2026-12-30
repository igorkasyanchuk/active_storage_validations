# frozen_string_literal: true

require "rails_helper"
require "analyzers/support/analyzer_helpers"

RSpec.describe ActiveStorageValidations::Analyzer::ImageAnalyzer::ImageMagick, image_processor: :mini_magick do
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

  describe "timeouts" do
    let(:path) { Rails.root.join("public", "image_150x150.png").to_s }
    let(:attachable) do
      {
        io: open_fixture(path),
        filename: "image_150x150.png",
        content_type: "image/png"
      }
    end
    let(:analyzer) { described_class.new(attachable, timeout: 5.seconds) }

    after { ActiveStorageValidations.command_timeout = 10.seconds }

    it "returns nil from media_from_path when identify times out" do
      allow(analyzer).to receive(:run_command).and_return(timed_out_command_result)
      expect(analyzer.send(:media_from_path, path)).to be_nil
    end

    it "runs identify through run_command" do
      seen_argv = nil
      real_run = analyzer.method(:run_command)

      allow(analyzer).to receive(:run_command) do |*args, **kwargs|
        seen_argv = args
        real_run.call(*args, **kwargs)
      end

      info = analyzer.send(:media_from_path, path)

      expect(analyzer.send(:media_supported?, info)).to be(true)
      expect(info.width).to eq(150)
      expect(info.height).to eq(150)
      expect(seen_argv.any? { |part| part.to_s.include?("identify") || part.to_s == "magick" }).to be(true)
    end

    it "returns empty metadata when identify times out during metadata" do
      allow(analyzer).to receive(:run_command).and_return(timed_out_command_result)
      expect(analyzer.metadata).to eq({})
    end
  end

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

    it "asks identify for the first frame only" do
      seen_argv = nil
      real_run = analyzer.method(:run_command)

      allow(analyzer).to receive(:run_command) do |*args, **kwargs|
        seen_argv = args
        real_run.call(*args, **kwargs)
      end

      metadata

      expect(seen_argv.last).to end_with("[0]")
    end

    it "does not print one set of fields per frame" do
      stdout = nil
      real_run = analyzer.method(:run_command)

      allow(analyzer).to receive(:run_command) do |*args, **kwargs|
        real_run.call(*args, **kwargs).tap { |result| stdout = result.stdout }
      end

      metadata

      expect(stdout.strip.split("\t")).to eq([ "200", "100", "200", "100", "GIF", "", "Undefined" ])
    end

    it "leaves an explicit frame selector untouched" do
      expect(analyzer.send(:first_frame, "/tmp/animated.gif[2]")).to eq("/tmp/animated.gif[2]")
    end

    # ImageMagick reads printf patterns in a filename followed by a frame
    # selector: summer%20dress.png[0] was "summer<20 spaces>0ress.png".
    context "when the filename contains a %" do
      let(:dir) { Pathname.new(Dir.mktmpdir) }
      # The path of a Hash io is handed to ImageMagick as it is.
      let(:path) { dir.join("summer%20dress.png").tap { |file| FileUtils.cp(Rails.root.join("public", "image_150x150.png"), file) } }
      let(:attachable) { { io: open_fixture(path), filename: "summer%20dress.png", content_type: "image/png" } }

      after { FileUtils.rm_rf(dir) }

      it "reads that file" do
        expect(metadata).to eq({ width: 150, height: 150 })
      end
    end
  end

  describe "instrumentation" do
    let(:attachable) { fixture_file("image_150x150_truncated.png", filename: "image_150x150_truncated.png", content_type: "image/png") }

    it "reports the duration of a failed identify" do
      payloads = []
      subscriber = ActiveSupport::Notifications.subscribe("analyze.active_storage_validations") { |*, payload| payloads << payload }

      expect(analyzer.metadata).to eq({})
      expect(payloads.last).to include(:duration)
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
    end
  end

  describe "#parse_identify_output" do
    let(:path) { Rails.root.join("public", "image_150x150.png").to_s }
    let(:attachable) do
      {
        io: open_fixture(path),
        filename: "image_150x150.png",
        content_type: "image/png"
      }
    end
    let(:analyzer) { described_class.new(attachable, timeout: 5.seconds) }

    it "marks empty stdout as invalid without raising" do
      info = analyzer.send(:parse_identify_output, "")

      expect(analyzer.send(:media_supported?, info)).to be(false)
      expect(info.width).to eq(0)
      expect(info.height).to eq(0)
    end

    it "marks garbage stdout as invalid without raising" do
      info = analyzer.send(:parse_identify_output, "not-a-dimension")

      expect(analyzer.send(:media_supported?, info)).to be(false)
    end

    # Fields: %w %h %W %H %m %[EXIF:Orientation] %[orientation]
    it "keeps the EXIF orientation of a PNG" do
      info = analyzer.send(:parse_identify_output, "150\t100\t150\t100\tPNG\t6\tRightTop\n")

      expect(analyzer.send(:rotated_image?, info)).to be(true)
    end

    it "ignores the orientation of a PNG that only ImageMagick's orNT chunk carries" do
      info = analyzer.send(:parse_identify_output, "150\t100\t150\t100\tPNG\t\tRightTop\n")

      expect(analyzer.send(:rotated_image?, info)).to be(false)
    end

    it "keeps the orientation of a JPEG" do
      info = analyzer.send(:parse_identify_output, "150\t100\t150\t100\tJPEG\t6\tRightTop\n")

      expect(analyzer.send(:rotated_image?, info)).to be(true)
    end

    it "uses the first frame of multi-frame identify output" do
      stdout = "150\t150\t150\t150\tPNG\t\tUndefined\n300\t200\t300\t200\tPNG\t\tRightTop\n"
      info = analyzer.send(:parse_identify_output, stdout)

      expect(analyzer.send(:media_supported?, info)).to be(true)
      expect(info.width).to eq(150)
      expect(info.height).to eq(150)
      # Trailing frames leave junk after the first tab-split; rotation must not crash.
      expect(analyzer.send(:rotated_image?, info)).to be(false)
    end
  end
end
