# frozen_string_literal: true

require "rails_helper"

RSpec.describe ActiveStorageValidations::ProcessableFileValidator do
  let(:validator_test_class) { ProcessableFile::Validator }
  let(:params) { {} }

  describe "ASVAttachable shared behavior" do
    it_behaves_like "ASVAttachable"
  end

  describe "#initialize_error_options" do
    it_behaves_like "ASVErrorable"
  end

  describe "Validator checks" do
    let(:model) { validator_test_class::Check.new(params) }

    it_behaves_like "works fine with attachables"


    %w[image video audio].each do |media_type|
      context "when provided with a #{media_type} that is processable" do
        # validates :has_to_be_processable, processable_file: true
        subject(:record) { model.has_to_be_processable.attach(processable_file) and model }

        let(:processable_file) do
          case media_type
          when "image" then image_1920x1080_file
          when "video" then video_file
          when "audio" then audio_file
          end
        end

        it { is_expected_to_be_valid }
      end
    end

    # The analyzer follows the declared type, normalized, and only falls back to
    # the type Rails identified for the blob when the declared one is blank or
    # generic.
    [ "application/octet-stream", "IMAGE/PNG", "image", "" ].each do |declared_type|
      context "when a processable image is declared as #{declared_type.inspect}" do
        subject(:record) { model.has_to_be_processable.attach(image) and model }

        let(:image) { fixture_file("image_150x150.png", filename: "image_150x150.png", content_type: declared_type) }

        it { is_expected_to_be_valid }
      end
    end

    context "when a processable image is attached as application/octet-stream without identification" do
      subject(:record) { model.has_to_be_processable.attach(image) and model }

      let(:image) do
        fixture_file("image_150x150.png", filename: "image_150x150.png", content_type: "application/octet-stream").merge(identify: false)
      end

      it "falls back to the filename" do
        expect(record.has_to_be_processable.blob.content_type).to eq("application/octet-stream")
        is_expected_to_be_valid
      end
    end

    # Rails identifies the blob as video/mp4: routing on that would hand the
    # file to the video analyzer and let it pass image-only validators.
    context "when a video is declared as an image" do
      subject(:record) { model.has_to_be_processable.attach(video) and model }

      let(:video) { fixture_file("video.mp4", filename: "video.png", content_type: "image/png") }

      it "is analyzed as the declared image and rejected" do
        expect(record.has_to_be_processable.blob.content_type).to eq("video/mp4")
        is_expected_not_to_be_valid
      end
    end

    context "when provided with a file that is not processable" do
      # validates :has_to_be_processable, processable_file: true
      subject(:record) { model.has_to_be_processable.attach(tar_file_with_image_content_type) and model }

      let(:error_options) do
        {
          filename: "404.png"
        }
      end

      it { is_expected_not_to_be_valid }
      it { is_expected_to_include_error_message("file_not_processable", error_options: error_options) }
      it { is_expected_to_have_error_options(error_options) }
    end

    context "when provided with an empty media container" do
      # ffprobe exits 0 with zero streams; that must not count as a decode.
      %w[video audio].each do |media_type|
        context "when the declared type is #{media_type}" do
          subject(:record) { model.has_to_be_processable.attach(empty_container) and model }

          let(:empty_container) do
            case media_type
            when "video" then video_file
            when "audio" then audio_file
            end
          end
          let(:analyzer_class) do
            media_type == "video" ? ActiveStorageValidations::Analyzer::VideoAnalyzer : ActiveStorageValidations::Analyzer::AudioAnalyzer
          end
          let(:error_options) { { filename: empty_container[:filename] } }

          before do
            allow_any_instance_of(analyzer_class).to receive(:media_from_path).and_return( # rubocop:disable RSpec/AnyInstance
              { "streams" => [], "format" => { "nb_streams" => 0, "format_name" => "mov,mp4,m4a,3gp,3g2,mj2" } }
            )
          end

          it { is_expected_not_to_be_valid }
          it { is_expected_to_include_error_message("file_not_processable", error_options: error_options) }
        end
      end
    end

    context "when provided with a StringIO that is an image" do
      # validates :has_to_be_processable, processable_file: true
      subject(:record) { model.has_to_be_processable.attach(image_string_io) and model }

      it { is_expected_to_be_valid }
    end

    describe "when the attached file is missing from storage" do
      let(:attribute) { :has_to_be_processable }
      let(:file_for_attachment_missing) { image_150x150_file }

      it_behaves_like "reports attachment_missing"
    end

    # Older Rails do not block them: the Vips analyzer skips them itself, so
    # the same formats are excused, from their bytes.
    context "when using Vips without untrusted loaders blocked by the app", image_processor: :vips do
      let(:vips_block_state) { {} }

      before do
        require "vips"
        skip "requires libvips 8.13+ and ruby-vips 2.2.1+" unless Vips.respond_to?(:block_untrusted) && Vips.at_least_libvips?(8, 13)

        vips_block_state[:was_blocked] = ActiveStorageValidations::Analyzer::ImageAnalyzer::Vips.untrusted_operations_blocked?
        Vips.block_untrusted(false)
        described_class.reset_vips_untrusted_operations_blocked_cache!
      end

      after do
        Vips.block_untrusted(vips_block_state[:was_blocked]) if vips_block_state.key?(:was_blocked)
        described_class.reset_vips_untrusted_operations_blocked_cache!
      end

      context "when provided with an SVG" do
        # validates :has_to_be_processable, processable_file: true
        subject(:record) { model.has_to_be_processable.attach(svg_file) and model }

        it { is_expected_to_be_valid }
      end

      context "when provided with a non-image declared as image/svg+xml" do
        # validates :has_to_be_processable, processable_file: true
        subject(:record) { model.has_to_be_processable.attach(not_an_image) and model }

        let(:not_an_image) { { io: StringIO.new("not an image at all\n" * 10), filename: "image.svg", content_type: "image/svg+xml" } }

        it { is_expected_not_to_be_valid }
      end
    end

    # libvips reads the header only, ImageMagick decodes the image (README).
    describe "a truncated image whose header is intact" do
      # validates :has_to_be_processable, processable_file: true
      subject(:record) { model.has_to_be_processable.attach(image_1920x1080_truncated_file) and model }

      context "with libvips", image_processor: :vips do
        around do |example|
          previous = ActiveStorage.variant_processor
          ActiveStorage.variant_processor = :vips
          example.run
        ensure
          ActiveStorage.variant_processor = previous
        end

        it { is_expected_to_be_valid }
      end

      context "with ImageMagick", image_processor: :mini_magick do
        around do |example|
          previous = ActiveStorage.variant_processor
          ActiveStorage.variant_processor = :mini_magick
          example.run
        ensure
          ActiveStorage.variant_processor = previous
        end

        it { is_expected_not_to_be_valid }
      end
    end

    context "when using Vips with untrusted loaders blocked", image_processor: :vips do
      # Rails 7.2.3.2+ / 8.0.5.1+ / 8.1.3.1+ call Vips.block_untrusted(true), so
      # analysis of formats with untrusted loaders returns empty metadata by design.
      # https://github.com/rails/rails/security/advisories/GHSA-xr9x-r78c-5hrm
      let(:vips_block_state) { {} }

      before do
        begin
          require "vips"
        rescue LoadError
          skip "requires ruby-vips"
        end

        skip "requires Vips.block_untrusted (ruby-vips >= 2.2.1)" unless Vips.respond_to?(:block_untrusted)

        described_class.reset_vips_untrusted_operations_blocked_cache!
        vips_block_state[:was_blocked] = described_class.vips_untrusted_operations_blocked?
        described_class.reset_vips_untrusted_operations_blocked_cache!
        Vips.block_untrusted(true)
        described_class.reset_vips_untrusted_operations_blocked_cache!
      end

      after do
        next unless vips_block_state.key?(:was_blocked)
        next unless defined?(Vips) && Vips.respond_to?(:block_untrusted)

        Vips.block_untrusted(!!vips_block_state[:was_blocked])
        described_class.reset_vips_untrusted_operations_blocked_cache!
      end

      context "when provided with an SVG" do
        # validates :has_to_be_processable, processable_file: true
        subject(:record) { model.has_to_be_processable.attach(svg_file) and model }

        it { is_expected_to_be_valid }
      end

      context "when provided with a BMP" do
        # validates :has_to_be_processable, processable_file: true
        subject(:record) { model.has_to_be_processable.attach(bmp_file) and model }

        it { is_expected_to_be_valid }
      end

      context "when provided with a PSD" do
        # validates :has_to_be_processable, processable_file: true
        subject(:record) { model.has_to_be_processable.attach(psd_file) and model }

        it { is_expected_to_be_valid }
      end

      %i[image_16x16_ico_file image_16x16_jp2_file image_16x16_jxl_file].each do |file|
        context "when provided with #{file.to_s.delete_suffix('_file').delete_prefix('image_16x16_').upcase}" do
          # validates :has_to_be_processable, processable_file: true
          subject(:record) { model.has_to_be_processable.attach(public_send(file)) and model }

          # Without IMAGE_PROCESSOR, ImageMagick would analyze them, and it may
          # lack the JPEG 2000 / JPEG XL delegates.
          around do |example|
            previous = ActiveStorage.variant_processor
            ActiveStorage.variant_processor = :vips
            example.run
          ensure
            ActiveStorage.variant_processor = previous
          end

          it { is_expected_to_be_valid }
        end
      end

      context "when provided with a binary PPM (Marcel has no magic for it)" do
        # validates :has_to_be_processable, processable_file: true
        subject(:record) { model.has_to_be_processable.attach(ppm) and model }

        let(:ppm) do
          {
            io: StringIO.new("P6\n# comment\n2 1\n255\n".b + ("\xFF\x00\x00".b * 2)),
            filename: "image.ppm",
            content_type: "image/x-portable-pixmap"
          }
        end

        it { is_expected_to_be_valid }
      end

      # Only the file's bytes grant the exemption, never the declared type.
      %w[image/bmp image/svg+xml image/vnd.microsoft.icon image/x-portable-anymap].each do |declared_type|
        context "when provided with a non-image declared as #{declared_type}" do
          # validates :has_to_be_processable, processable_file: true
          subject(:record) { model.has_to_be_processable.attach(not_an_image) and model }

          let(:not_an_image) do
            {
              io: StringIO.new("not an image at all\n" * 10),
              filename: "image.#{Marcel::TYPE_EXTS[declared_type].first}",
              content_type: declared_type
            }
          end

          it { is_expected_not_to_be_valid }
          it { is_expected_to_include_error_message("file_not_processable", error_options: { filename: not_an_image[:filename] }) }
        end
      end

      # libvips refuses those formats only when it blocks its untrusted loaders
      # (older Rails do not): otherwise it tried to decode the file, and a file
      # it could not decode is not processable, whatever its first bytes.
      context "when libvips does not block its untrusted loaders" do
        # validates :has_to_be_processable, processable_file: true
        subject(:record) { model.has_to_be_processable.attach(corrupt_bmp) and model }

        # A BMP header whose width and height are zeroed: still a BMP to Marcel.
        let(:corrupt_bmp) do
          header = File.binread(Rails.root.join("public", "most_common_mime_types", "example.bmp"), 54)
          header[18, 8] = "\x00".b * 8
          { io: StringIO.new(header), filename: "image.bmp", content_type: "image/bmp" }
        end

        before { allow(described_class).to receive(:vips_untrusted_operations_blocked?).and_return(false) }

        it "does not excuse a BMP it could not decode" do
          expect(Marcel::Magic.by_magic(StringIO.new(corrupt_bmp[:io].string))&.type).to eq("image/bmp")
          is_expected_not_to_be_valid
        end
      end

      context "when provided with a file that is not processable" do
        # validates :has_to_be_processable, processable_file: true
        subject(:record) { model.has_to_be_processable.attach(tar_file_with_image_content_type) and model }

        let(:error_options) do
          {
            filename: "404.png"
          }
        end

        it { is_expected_not_to_be_valid }
        it { is_expected_to_include_error_message("file_not_processable", error_options: error_options) }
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
  end

  describe "Rails options" do
    it_behaves_like "works with all rails common validation options"
  end
end
