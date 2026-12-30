# frozen_string_literal: true

require "rails_helper"
require "rake"
require "active_storage_validations/asv_tool_check"

# A missing tool rejects every file as "not a valid media file", with an info
# log line as the only clue.
RSpec.describe ActiveStorageValidations::ASVToolCheck do
  subject(:check) { described_class.new([ model ]) }

  let(:model) { build_model }
  let(:missing_path) { "/missing/#{Process.pid}" }
  let(:tools) { check.tools.index_by(&:name) }
  let(:image_tool) { ENV["IMAGE_PROCESSOR"] == "vips" ? :vips : :mini_magick }

  def build_model(parent = ActiveRecord::Base, name = "Document", &block)
    stub_const(name, Class.new(parent) do
      self.table_name = "users"
      define_singleton_method(:name) { name }
      has_one_attached :file
      class_eval(&block) if block
    end)
  end

  def required_tools(&block)
    described_class.new([ build_model(&block) ]).tools.select { |tool| tool.required.any? }.map(&:name)
  end

  def optional_tools(&block)
    described_class.new([ build_model(&block) ]).tools.select { |tool| tool.optional.any? }.map(&:name)
  end

  # The commands are only looked up in ActiveStorage.paths when set there.
  def with_path(tool, path)
    original = ActiveStorage.paths
    ActiveStorage.paths = original.merge(tool => path)
    yield
  ensure
    ActiveStorage.paths = original
  end

  describe "the tools of each validator" do
    it "needs nothing for the validators that do not analyze files" do
      expect(required_tools { validates :file, attached: true, content_type: :png, size: { less_than: 1.megabyte } }).to be_empty
    end

    it "needs pdfinfo for pages" do
      expect(required_tools { validates :file, pages: { less_than: 5 } }).to eq([ :pdfinfo ])
    end

    it "needs ffprobe for duration and with_audio" do
      expect(required_tools { validates :file, duration: { less_than: 5.seconds } }).to eq([ :ffprobe ])
      expect(required_tools { validates :file, with_audio: true }).to eq([ :ffprobe ])
    end

    it "needs the spoofing_protection backend" do
      expect(required_tools { validates :file, content_type: { with: :csv, spoofing_protection: true } }).to eq([ :file ])
      expect(required_tools { validates :file, content_type: { with: :csv, spoofing_protection: :magika } }).to eq([ :magika ])
    end

    it "does not need pdfinfo for the duration of a file that may be a PDF" do
      expect(required_tools { validates :file, content_type: %i[pdf mp4], duration: { less_than: 5.seconds } }).to eq([ :ffprobe ])
    end
  end

  describe "the tools of the accepted content types" do
    {
      ":png" => [ :png, [ :image ] ],
      "\"application/pdf\"" => [ "application/pdf", [ :pdfinfo ] ],
      "a wildcard" => [ "video/*", [ :ffprobe ] ],
      "a Regexp" => [ %r{\A(image|audio)/.*\z}, %i[image ffprobe] ],
      "a nested list" => [ [ %i[png gif], :pdf ], %i[image pdfinfo] ],
      "a type no tool measures" => [ :csv, [] ]
    }.each do |description, (content_type, expected)|
      it "follows #{description}" do
        required = required_tools { validates :file, content_type: content_type, processable_file: true }

        expect(required).to match_array(expected.map { |tool| tool == :image ? image_tool : tool })
        expect(optional_tools { validates :file, content_type: content_type, processable_file: true }).to be_empty
      end
    end

    it "only keeps the media every content_type validator accepts" do
      required = required_tools do
        validates :file, content_type: %i[pdf png]
        validates :file, content_type: %i[pdf mp4], processable_file: true
      end

      expect(required).to eq([ :pdfinfo ])
    end
  end

  describe "attachments that may accept any type of file" do
    it "makes every tool optional without a content_type validator" do
      expect(required_tools { validates :file, dimension: { width: 100 } }).to be_empty
      expect(optional_tools { validates :file, dimension: { width: 100 } }).to contain_exactly(image_tool, :ffprobe, :pdfinfo)
    end

    it "requires the types listed next to a Proc" do
      rules = proc { validates :file, content_type: [ :pdf, -> { :png } ], processable_file: true }

      expect(required_tools(&rules)).to eq([ :pdfinfo ])
      expect(optional_tools(&rules)).to contain_exactly(image_tool, :ffprobe)
    end

    it "requires the types of a conditional content_type validator" do
      rules = proc do
        validates :file, content_type: :pdf, if: -> { true }
        validates :file, processable_file: true
      end

      expect(required_tools(&rules)).to eq([ :pdfinfo ])
      expect(optional_tools(&rules)).to contain_exactly(image_tool, :ffprobe)
    end
  end

  describe "missing tools" do
    let(:model) { build_model { validates :file, content_type: :pdf, pages: { less_than: 5 } } }

    it "succeeds when the tool runs" do
      expect(check).to be_success
      expect(check.to_s).to eq("OK       pdfinfo: Document#file")
    end

    it "fails and says how to install a missing command" do
      with_path(:pdfinfo, missing_path) do
        expect(check).not_to be_success
        expect(check.to_s).to match(/\AMISSING  pdfinfo: Document#file\n.*#{missing_path} cannot run.*\n.*poppler-utils/)
      end
    end

    it "fails for a command that cannot load its libraries" do
      Tempfile.create("pdfinfo") do |script|
        script.write("#!/bin/sh\necho 'error while loading shared libraries' >&2\nexit 127\n")
        script.close
        File.chmod(0o755, script.path)

        with_path(:pdfinfo, script.path) { expect(tools[:pdfinfo].problem).to include("error while loading shared libraries") }
      end
    end

    context "when the tool is optional" do
      let(:model) { build_model { validates :file, dimension: { width: 100 } } }

      it "warns without failing" do
        with_path(:pdfinfo, missing_path) do
          expect(check).to be_success
          expect(check.to_s).to include("WARNING  pdfinfo: Document#file (only for the files of this type)")
        end
      end
    end

    context "with images" do
      let(:model) { build_model { validates :file, content_type: :png, dimension: { width: 100 } } }

      it "finds the image processor" do
        expect(tools[image_tool].problem).to be_nil
      end

      it "fails when the gem or its library cannot be loaded" do
        check_class = Class.new(described_class) { define_method(:require) { |_| raise LoadError, "cannot load such file" } }
        failed_check = check_class.new([ model ])

        expect(failed_check).not_to be_success
        expect(failed_check.to_s).to include("MISSING  #{image_tool}: Document#file", "cannot load such file")
      end

      it "fails with an unknown image processor" do
        allow(ActiveStorage).to receive(:variant_processor).and_return(:unknown)

        expect(check).not_to be_success
        expect(check.to_s).to end_with("unknown config.active_storage.variant_processor")
      end
    end
  end

  describe "#to_s" do
    it "says when no tool is needed" do
      expect(check.to_s).to eq("No validator needs an external tool.")
    end

    it "lists an attachment inherited by a subclass once" do
      parent = build_model { validates :file, pages: { less_than: 5 } }
      child = Class.new(parent)

      expect(described_class.new([ parent, child ]).to_s).to eq("OK       pdfinfo: Document#file")
    end
  end

  describe "rake active_storage_validations:check" do
    subject(:run_task) { rake_application["active_storage_validations:check"].invoke }

    let(:model) { build_model { validates :file, content_type: :pdf, pages: { less_than: 5 } } }
    let(:rake_application) do
      Rake::Application.new.tap do |application|
        Rake.application = application
        Rails.application.load_tasks
      end
    end

    before do
      allow(described_class).to receive(:new).and_return(check)
      # The dummy app has models with invalid validators, which raise when loaded.
      allow(Rails.application).to receive(:eager_load!)
    end

    around do |example|
      original_application = Rake.application
      example.run
    ensure
      Rake.application = original_application
    end

    it "prints the tools" do
      expect { run_task }.to output("OK       pdfinfo: Document#file\n").to_stdout
      expect(Rails.application).to have_received(:eager_load!)
    end

    it "exits with an error when one is missing" do
      with_path(:pdfinfo, missing_path) do
        expect { expect { run_task }.to raise_error(SystemExit) { |error| expect(error.status).to eq(1) } }
          .to output(/MISSING  pdfinfo/).to_stdout.and output(/will be rejected/).to_stderr
      end
    end
  end
end
