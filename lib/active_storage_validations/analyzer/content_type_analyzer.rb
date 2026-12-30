# frozen_string_literal: true

module ActiveStorageValidations
  # = ActiveStorageValidations ContentType \Analyzer
  #
  # Abstract base for content-type sniffers used by +spoofing_protection+.
  # Concrete backends:
  #
  #   ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::File.new(attachable).content_type
  #   # => { content_type: "image/png", content_type_backend: "file" }
  #
  #   ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::Magika.new(attachable).content_type
  #   # => { content_type: "image/png", content_type_backend: "magika" }
  class Analyzer::ContentTypeAnalyzer < Analyzer
    # Shared by File and Magika backends so consumers can rescue either missing CLI.
    class CommandLineToolNotInstalledError < StandardError; end

    def content_type
      read_media do |media|
        {
          content_type: media,
          content_type_backend: backend.to_s
        }
      end
    end

    private

    def analysis_name
      "content_type analysis"
    end

    def tool_name
      backend.to_s
    end

    def skipped_analysis
      nil
    end

    def handle_missing_tool
      raise CommandLineToolNotInstalledError, "#{tool_name} command-line tool is not installed"
    end

    def backend
      raise NotImplementedError
    end
  end
end
