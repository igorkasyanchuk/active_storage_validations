# frozen_string_literal: true

require "rails_helper"

RSpec.describe ActiveStorageValidations::Analyzer::ImageAnalyzer do
  # An app can set variant_processor to :vips without the ruby-vips gem (or
  # :mini_magick without mini_magick): analysis fails closed instead of
  # raising LoadError from valid?.
  describe "when the image library gem is not installed" do
    subject(:metadata) { analyzer.metadata }

    let(:attachable) do
      { io: open_fixture(Rails.root.join("public", "image_150x150.png")), filename: "image_150x150.png", content_type: "image/png" }
    end

    around do |example|
      described_class.reset_supported_analyzers_cache!
      example.run
    ensure
      described_class.reset_supported_analyzers_cache!
    end

    {
      ActiveStorageValidations::Analyzer::ImageAnalyzer::ImageMagick => "mini_magick",
      ActiveStorageValidations::Analyzer::ImageAnalyzer::Vips => "vips"
    }.each do |analyzer_class, gem_name|
      context "with #{analyzer_class.name.demodulize} (#{gem_name})" do
        let(:analyzer) { analyzer_class.new(attachable) }

        before { allow(analyzer).to receive(:require).with(gem_name).and_raise(LoadError) }

        it { is_expected.to eq({}) }

        it "logs why the image is not analyzed" do
          allow(Rails.logger).to receive(:info)
          metadata
          expect(Rails.logger).to have_received(:info).with(/isn't installed/)
        end
      end
    end
  end

  describe "support cache" do
    let(:analyzer_class) do
      Class.new(described_class) do
        def supported?
          true
        end
      end
    end
    let(:attachable) { "unused" }

    around do |example|
      described_class.reset_supported_analyzers_cache!
      example.run
      described_class.reset_supported_analyzers_cache!
    end

    it "calls supported? once per analyzer class" do
      first = analyzer_class.new(attachable)
      second = analyzer_class.new(attachable)

      allow(first).to receive(:supported?).and_call_original
      allow(second).to receive(:supported?).and_call_original

      first.send(:analyzer_supported?)
      second.send(:analyzer_supported?)

      expect(first).to have_received(:supported?).once
      expect(second).not_to have_received(:supported?)
    end

    it "does not share the cached result across analyzer classes" do
      other_class = Class.new(described_class) do
        def supported?
          false
        end
      end

      expect(analyzer_class.new(attachable).send(:analyzer_supported?)).to be(true)
      expect(other_class.new(attachable).send(:analyzer_supported?)).to be(false)
    end
  end
end
