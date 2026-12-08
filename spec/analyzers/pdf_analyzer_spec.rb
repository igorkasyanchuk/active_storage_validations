# frozen_string_literal: true

require "rails_helper"
require "analyzers/support/analyzer_helpers"

RSpec.describe ActiveStorageValidations::Analyzer::PdfAnalyzer do
  def self.test_rotatable_media?
    false
  end

  let(:analyzer) { described_class.new(attachable) }

  let(:media_extension) { ".pdf" }
  let(:media_filename) { "pdf_150x150#{media_extension}" }
  let(:media_filename_over_10ko) { "pdf_150x150_79ko#{media_extension}" }
  let(:media_filename_0ko) { "pdf_file_0ko#{media_extension}" }
  let(:media_path) { Rails.root.join("public", media_filename) }
  let(:media_io) { open_fixture(media_path) }
  let(:media_content_type) { "application/pdf" }
  let(:expected_metadata) { { width: 150, height: 150, pages: 1 } }
  let(:expected_metadata_over_10ko) { { width: 36, height: 36, pages: 1 } }

  it_behaves_like "returns the right metadata for any attachable"
  it_behaves_like "works fine with 2 pages pdf"

  describe "page size parsing" do
    subject(:metadata) { analyzer.metadata }

    let(:attachable) do
      {
        io: open_fixture(Rails.root.join("public", "pdf_150x150.pdf")),
        filename: "pdf_150x150.pdf",
        content_type: "application/pdf"
      }
    end

    before do
      allow(analyzer).to receive(:media_from_path).and_return(
        { "page_size" => page_size, "pages" => "1" }
      )
    end

    [
      [ "612 x 792 pts (letter)", 612, 792 ],
      [ "123.4 x 200.7 pts", 123, 200 ],
      [ "595.28 x 841.89 pts (A4)", 595, 841 ],
      [ "595.276 x 841.89 pts (A4)", 595, 841 ],
      [ "2e+06 x 1.5e+06 pts", 2_000_000, 1_500_000 ]
    ].each do |reported_page_size, width, height|
      context "when pdfinfo reports #{reported_page_size}" do
        let(:page_size) { reported_page_size }

        it "returns truncated integer dimensions" do
          expect(metadata).to eq({ width: width, height: height, pages: 1 })
        end
      end
    end
  end

  describe "page rotation" do
    subject(:metadata) { analyzer.metadata }

    context "with a page rotated by 90 degrees" do
      let(:attachable) { pdf_200x300_rotated_90_file }

      it "returns the dimensions as displayed" do
        expect(metadata).to eq({ width: 300, height: 200, pages: 1 })
      end
    end

    describe "pdfinfo Page rot" do
      let(:attachable) { pdf_200x300_file }

      before do
        allow(analyzer).to receive(:media_from_path).and_return(
          { "page_size" => "200 x 300 pts", "page_rot" => page_rot, "pages" => "1" }
        )
      end

      [
        [ "0", 200, 300 ],
        [ "90", 300, 200 ],
        [ "180", 200, 300 ],
        [ "270", 300, 200 ],
        [ "-90", 300, 200 ]
      ].each do |reported_rotation, width, height|
        context "when it is #{reported_rotation} degrees" do
          let(:page_rot) { reported_rotation }

          it "returns #{width}x#{height}" do
            expect(metadata).to eq({ width: width, height: height, pages: 1 })
          end
        end
      end
    end
  end

  describe "pages parsing" do
    subject(:metadata) { analyzer.metadata }

    let(:attachable) do
      {
        io: open_fixture(Rails.root.join("public", "pdf_150x150.pdf")),
        filename: "pdf_150x150.pdf",
        content_type: "application/pdf"
      }
    end

    before do
      allow(analyzer).to receive(:media_from_path).and_return(pdfinfo)
    end

    context "when pdfinfo omits Pages" do
      let(:pdfinfo) { { "page_size" => "150 x 150 pts" } }

      it "omits pages rather than caching 0" do
        expect(metadata).to eq({ width: 150, height: 150 })
      end
    end

    context "when pdfinfo reports Pages: 0" do
      let(:pdfinfo) { { "page_size" => "150 x 150 pts", "pages" => "0" } }

      it "omits pages rather than caching 0" do
        expect(metadata).to eq({ width: 150, height: 150 })
      end
    end

    context "when pdfinfo reports only Pages: 0" do
      let(:pdfinfo) { { "pages" => "0" } }

      it "returns empty metadata so analysis can retry" do
        expect(metadata).to eq({})
      end
    end
  end

  describe "ActiveStorage.paths[:pdfinfo]" do
    let(:attachable) { pdf_150x150_file }

    around do |example|
      previous = ActiveStorage.paths[:pdfinfo]
      ActiveStorage.paths[:pdfinfo] = "/nonexistent/asv/pdfinfo"
      example.run
    ensure
      ActiveStorage.paths[:pdfinfo] = previous
    end

    # The real pdfinfo would measure the file: an empty result proves the
    # configured path was run (and that a missing binary fails closed).
    it "runs the configured binary" do
      expect(described_class.new(attachable).metadata).to eq({})
    end
  end

  describe "timeouts" do
    let(:path) { Rails.root.join("public", "pdf_150x150.pdf").to_s }
    let(:attachable) do
      {
        io: open_fixture(path),
        filename: "pdf_150x150.pdf",
        content_type: "application/pdf"
      }
    end
    let(:analyzer) { described_class.new(attachable, timeout: 0.2) }

    after { ActiveStorageValidations.command_timeout = 10.seconds }

    context "when the command times out" do
      subject(:media) { analyzer.send(:media_from_path, path) }

      before { allow(analyzer).to receive(:run_command).and_return(timed_out_command_result) }

      it "returns nil from media_from_path" do
        expect(media).to be_nil
      end
    end
  end
end
