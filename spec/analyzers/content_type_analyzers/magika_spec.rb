# frozen_string_literal: true

require "rails_helper"

RSpec.describe ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::Magika do
  let(:analyzer) { described_class.new(attachable) }
  let(:attachable) do
    {
      io: open_fixture(Rails.root.join("public", "image_150x150.png")),
      filename: "image_150x150.png",
      content_type: "image/png"
    }
  end
  let(:magika_json) do
    [
      {
        "path" => "image_150x150.png",
        "result" => {
          "status" => "ok",
          "value" => {
            "output" => {
              "mime_type" => "image/png",
              "label" => "png"
            },
            "score" => 0.99
          }
        }
      }
    ].to_json
  end

  def successful_command_result(stdout)
    ActiveStorageValidations::ASVCommandable::CommandResult.new(
      stdout: stdout,
      stderr: "",
      status: instance_double(Process::Status, success?: true),
      timed_out: false
    )
  end

  describe "#content_type" do
    subject(:content_type) { analyzer.content_type }

    context "when Magika returns a successful JSON payload" do
      before { allow(analyzer).to receive(:run_command).and_return(successful_command_result(magika_json)) }

      it "returns the mime type from Magika JSON output" do
        expect(content_type).to eq({ content_type: "image/png", content_type_backend: "magika" })
      end
    end

    context "when the blob is larger than libmagic's read limit" do
      let(:file_backend_limit) { ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::File::LIBMAGIC_BYTES_LIMIT }
      let(:attachable) do
        ActiveStorage::Blob.create_and_upload!(
          io: StringIO.new("\0" * (file_backend_limit + 1)),
          filename: "big.bin",
          content_type: "application/octet-stream",
          service_name: "test"
        )
      end

      before do
        allow(analyzer).to receive(:run_command).and_return(successful_command_result(magika_json))
        allow(attachable).to receive(:download).and_call_original
        allow(attachable).to receive(:download_chunk).and_call_original
      end

      it "still downloads the whole blob (Magika samples the end of the file)" do
        content_type

        expect(attachable).to have_received(:download)
        expect(attachable).not_to have_received(:download_chunk)
      end
    end

    context "when Magika JSON is invalid" do
      before { allow(analyzer).to receive(:run_command).and_return(successful_command_result("not-json")) }

      it "returns nil" do
        expect(content_type).to be_nil
      end
    end

    context "when Magika JSON is an empty array" do
      before { allow(analyzer).to receive(:run_command).and_return(successful_command_result("[]")) }

      it "returns nil" do
        expect(content_type).to be_nil
      end
    end

    context "when Magika JSON is null" do
      before { allow(analyzer).to receive(:run_command).and_return(successful_command_result("null")) }

      it "returns nil" do
        expect(content_type).to be_nil
      end
    end

    # Magika prints an Array for several files and may print a single object.
    context "when Magika JSON is a single object instead of an Array" do
      before { allow(analyzer).to receive(:run_command).and_return(successful_command_result(JSON.parse(magika_json).first.to_json)) }

      it "returns the mime type from it" do
        expect(content_type).to eq({ content_type: "image/png", content_type_backend: "magika" })
      end
    end

    context "when Magika reports a status other than ok" do
      before do
        payload = JSON.parse(magika_json)
        payload.first["result"]["status"] = "file_not_found_error"
        allow(analyzer).to receive(:run_command).and_return(successful_command_result(payload.to_json))
      end

      it "returns nil" do
        expect(content_type).to be_nil
      end
    end

    context "when Magika reports a blank mime type" do
      before do
        payload = JSON.parse(magika_json)
        payload.first["result"]["value"]["output"]["mime_type"] = ""
        allow(analyzer).to receive(:run_command).and_return(successful_command_result(payload.to_json))
      end

      it "returns nil" do
        expect(content_type).to be_nil
      end
    end

    context "when the magika command-line tool is not found" do
      before { allow(Process).to receive(:spawn).and_raise(Errno::ENOENT) }

      it "raises an explicit error" do
        expect(described_class::CommandLineToolNotInstalledError).to eq(
          ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::CommandLineToolNotInstalledError
        )
        expect { content_type }.to raise_error(
          described_class::CommandLineToolNotInstalledError,
          "magika command-line tool is not installed"
        )
      end
    end

    # a-chacon / #404: leading space before %PDF — Magika still sees PDF (unlike file/libmagic)
    describe "PDF with leading whitespace before %PDF", if: magika_cli_available? do
      let(:attachable) { pdf_leading_space_file }

      it "detects application/pdf" do
        expect(content_type).to eq(
          content_type: "application/pdf",
          content_type_backend: "magika"
        )
      end
    end
  end

  describe "ActiveStorage.paths[:magika]" do
    let(:attachable) { { io: open_fixture(Rails.root.join("public", "image_150x150.png")), filename: "image_150x150.png", content_type: "image/png" } }

    around do |example|
      previous = ActiveStorage.paths[:magika]
      ActiveStorage.paths[:magika] = "/nonexistent/asv/magika"
      example.run
    ensure
      ActiveStorage.paths[:magika] = previous
    end

    it "runs the configured binary" do
      expect { described_class.new(attachable).content_type }.to raise_error(
        ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::CommandLineToolNotInstalledError,
        "magika command-line tool is not installed"
      )
    end
  end

  describe "timeouts" do
    let(:path) { Rails.root.join("public", "image_150x150.png").to_s }
    let(:analyzer) { described_class.new(attachable, timeout: 5.seconds) }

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
