# frozen_string_literal: true

require "rails_helper"

RSpec.describe ActiveStorageValidations::ASVAttachable do
  let(:validator) { ActiveStorageValidations::ContentTypeValidator.new(attributes: :avatar, with: "image/png") }
  let(:png_path) { Rails.root.join("public", "image_150x150.png") }
  let(:png_filename) { "image_150x150.png" }
  let(:blob) do
    ActiveStorage::Blob.create_and_upload!(
      io: open_fixture(png_path),
      filename: png_filename,
      content_type: "image/png"
    )
  end

  def uploaded_file
    tempfile = register_fixture_io(Tempfile.new([ "image_150x150", ".png" ]))
    IO.copy_stream(open_fixture(png_path), tempfile)
    tempfile.rewind

    ActionDispatch::Http::UploadedFile.new(
      tempfile: tempfile,
      filename: png_filename,
      type: "image/png"
    )
  end

  def hash_attachable
    {
      io: open_fixture(png_path, "rb"),
      filename: png_filename,
      content_type: "image/png"
    }
  end

  def close_io(io)
    io.close unless io.closed?
  end

  shared_examples "rejects an unknown attachable" do
    describe "something else" do
      let(:attachable) { 42 }

      it "raises ArgumentError" do
        expect { result }.to raise_error(ArgumentError, /Could not find or build blob/)
      end
    end
  end

  describe "#full_attachable_content_type" do
    subject(:result) { validator.send(:full_attachable_content_type, attachable) }

    shared_examples "returns the png content type" do
      it "returns the declared content type" do
        expect(result).to eq("image/png")
      end
    end

    describe "ActiveStorage::Blob object" do
      let(:attachable) { blob }

      it_behaves_like "returns the png content type"
    end

    describe "ActionDispatch::Http::UploadedFile object" do
      let(:attachable) { uploaded_file }

      it_behaves_like "returns the png content type"
    end

    describe "Rack::Test::UploadedFile object" do
      let(:attachable) { register_uploaded_file(Rack::Test::UploadedFile.new(png_path, "image/png")) }

      it_behaves_like "returns the png content type"
    end

    describe "String object representing the signed reference to blob" do
      let(:attachable) { blob.signed_id }

      it_behaves_like "returns the png content type"
    end

    describe "Hash object representing the io / filename / content_type" do
      let(:attachable) { hash_attachable }

      after { close_io(attachable[:io]) }

      it_behaves_like "returns the png content type"
    end

    describe "File object" do
      let(:attachable) { open_fixture(png_path, "rb") }

      after { close_io(attachable) }

      it_behaves_like "returns the png content type"
    end

    describe "Pathname object" do
      let(:attachable) { Pathname.new(png_path) }

      it_behaves_like "returns the png content type"
    end

    it_behaves_like "rejects an unknown attachable"
  end

  describe "#attachable_content_type" do
    subject(:result) { validator.send(:attachable_content_type, attachable) }

    shared_examples "returns the png content type without parameters" do
      it "returns the declared content type" do
        expect(result).to eq("image/png")
      end
    end

    describe "ActiveStorage::Blob object" do
      let(:attachable) { blob }

      it_behaves_like "returns the png content type without parameters"
    end

    describe "ActionDispatch::Http::UploadedFile object" do
      let(:attachable) { uploaded_file }

      it_behaves_like "returns the png content type without parameters"
    end

    describe "Rack::Test::UploadedFile object" do
      let(:attachable) { register_uploaded_file(Rack::Test::UploadedFile.new(png_path, "image/png")) }

      it_behaves_like "returns the png content type without parameters"
    end

    describe "String object representing the signed reference to blob" do
      let(:attachable) { blob.signed_id }

      it_behaves_like "returns the png content type without parameters"
    end

    describe "Hash object representing the io / filename / content_type" do
      let(:attachable) { hash_attachable }

      after { close_io(attachable[:io]) }

      it_behaves_like "returns the png content type without parameters"

      context "when the declared content type has mime parameters" do
        let(:attachable) { hash_attachable.merge(content_type: "application/x-rar-compressed;version=5") }

        it "strips the parameters" do
          expect(result).to eq("application/x-rar-compressed")
        end
      end

      context "when the declared content type is blank" do
        let(:attachable) { hash_attachable.merge(content_type: nil) }

        it "falls back to the Marcel type from the filename" do
          expect(result).to eq("image/png")
        end
      end
    end

    describe "File object" do
      let(:attachable) { open_fixture(png_path, "rb") }

      after { close_io(attachable) }

      it_behaves_like "returns the png content type without parameters"
    end

    describe "Pathname object" do
      let(:attachable) { Pathname.new(png_path) }

      it_behaves_like "returns the png content type without parameters"
    end

    it_behaves_like "rejects an unknown attachable"
  end

  describe "#content_type_without_parameters" do
    subject(:result) { validator.send(:content_type_without_parameters, content_type) }

    context "when the content type is nil" do
      let(:content_type) { nil }

      it "returns nil" do
        expect(result).to be_nil
      end
    end

    context "when the content type has no parameters" do
      let(:content_type) { "image/png" }

      it "returns the content type" do
        expect(result).to eq("image/png")
      end
    end

    context "when the content type is mixed case" do
      let(:content_type) { "IMAGE/PNG" }

      it "downcases the content type" do
        expect(result).to eq("image/png")
      end
    end

    context "when the content type has a semicolon parameter" do
      let(:content_type) { "application/x-rar-compressed;version=5" }

      it "strips the parameter" do
        expect(result).to eq("application/x-rar-compressed")
      end
    end

    context "when the content type has a comma" do
      let(:content_type) { "image/png, application/octet-stream" }

      it "keeps the first type" do
        expect(result).to eq("image/png")
      end
    end

    context "when the content type has trailing whitespace" do
      let(:content_type) { "image/png charset=utf-8" }

      it "strips from the first whitespace" do
        expect(result).to eq("image/png")
      end
    end
  end

  describe "#attachable_filename" do
    subject(:result) { validator.send(:attachable_filename, attachable) }

    shared_examples "returns the png filename" do
      it "returns the declared filename" do
        expect(result.to_s).to eq(png_filename)
      end
    end

    describe "ActiveStorage::Blob object" do
      let(:attachable) { blob }

      it_behaves_like "returns the png filename"
    end

    describe "ActionDispatch::Http::UploadedFile object" do
      let(:attachable) { uploaded_file }

      it_behaves_like "returns the png filename"
    end

    describe "Rack::Test::UploadedFile object" do
      let(:attachable) { register_uploaded_file(Rack::Test::UploadedFile.new(png_path, "image/png")) }

      it_behaves_like "returns the png filename"
    end

    describe "String object representing the signed reference to blob" do
      let(:attachable) { blob.signed_id }

      it_behaves_like "returns the png filename"
    end

    describe "Hash object representing the io / filename / content_type" do
      let(:attachable) { hash_attachable }

      after { close_io(attachable[:io]) }

      it_behaves_like "returns the png filename"
    end

    describe "File object" do
      let(:attachable) { open_fixture(png_path, "rb") }

      after { close_io(attachable) }

      it_behaves_like "returns the png filename"
    end

    describe "Pathname object" do
      let(:attachable) { Pathname.new(png_path) }

      it_behaves_like "returns the png filename"
    end

    it_behaves_like "rejects an unknown attachable"
  end
end
