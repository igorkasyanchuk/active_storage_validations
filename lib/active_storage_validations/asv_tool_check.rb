# frozen_string_literal: true

require "open3"

module ActiveStorageValidations
  # ActiveStorageValidations::ASVToolCheck
  #
  # Lists the tools (command-line tools, image gem) the validators declared by
  # the app's models need, and reports the missing ones. Without its tool, an
  # analysis yields nothing and every file is rejected as "not a valid media
  # file": nothing else tells a bad install from a bad file.
  #
  # Only loaded by the +active_storage_validations:check+ task.
  class ASVToolCheck
    include ASVAnalyzable

    # The media each validator can measure. A PDF has no duration: +duration+
    # never needs pdfinfo.
    VALIDATOR_MEDIA = {
      AspectRatioValidator => %i[image video pdf],
      DimensionValidator => %i[image video pdf],
      DurationValidator => %i[video audio],
      PagesValidator => %i[pdf],
      ProcessableFileValidator => %i[image video audio pdf],
      WithAudioValidator => %i[video audio]
    }.freeze
    MEDIA_TOOLS = { image: :image, video: :ffprobe, audio: :ffprobe, pdf: :pdfinfo }.freeze
    VERSION_ARGUMENTS = { ffprobe: "-version", pdfinfo: "-v", file: "--version", magika: "--version" }.freeze
    INSTALL_HINTS = {
      ffprobe: "apt-get install ffmpeg / brew install ffmpeg",
      pdfinfo: "apt-get install poppler-utils / brew install poppler",
      file: "apt-get install file",
      magika: "https://securityresearch.google/magika/getting-started/installation/",
      vips: "gem \"ruby-vips\", and apt-get install libvips / brew install vips",
      mini_magick: "gem \"mini_magick\", and apt-get install imagemagick / brew install imagemagick"
    }.freeze
    # Exit status of a command that starts but cannot load its libraries.
    CANNOT_RUN_STATUS = 127

    # +required+: the attachments whose files cannot be validated without the
    # tool. +optional+: those that accept any type of file, and need the tool
    # for some types only.
    Tool = Struct.new(:name, :problem, :required, :optional) do
      def failed?
        problem.present? && required.any?
      end

      def to_s
        return "OK       #{name}: #{(required | optional).join(", ")}" unless problem

        usage = required.any? ? required.join(", ") : "#{optional.join(", ")} (only for the files of this type)"
        hint = "Install: #{INSTALL_HINTS[name]}" if INSTALL_HINTS.key?(name)
        [ "#{failed? ? "MISSING " : "WARNING "} #{name}: #{usage}", problem, hint ].compact.join("\n         ")
      end
    end

    def initialize(models = ActiveRecord::Base.descendants)
      @models = models
    end

    def tools
      @tools ||= begin
        required, optional = attachments_by_tool
        (required.keys | optional.keys).map do |tool|
          name = tool == :image ? image_processor : tool
          Tool.new(name, problem_with(tool), required[tool].uniq, optional[tool].uniq - required[tool])
        end
      end
    end

    def success?
      tools.none?(&:failed?)
    end

    def to_s
      return "No validator needs an external tool." if tools.empty?

      tools.join("\n")
    end

    private

    def attachments_by_tool
      required, optional = Array.new(2) { Hash.new { |hash, tool| hash[tool] = [] } }

      each_attachment do |attachment, validators|
        required_tools, optional_tools = tools_for(validators)
        required_tools.each { |tool| required[tool] << attachment }
        optional_tools.each { |tool| optional[tool] << attachment }
      end

      [ required, optional ]
    end

    # An attachment inherited by an STI subclass is named after the class that
    # declares it.
    def each_attachment
      @models.each do |model|
        model.reflect_on_all_attachments.each do |reflection|
          yield "#{reflection.active_record.name}##{reflection.name}", model.validators_on(reflection.name)
        end
      end
    end

    def tools_for(validators)
      content_type_validators = validators.grep(ContentTypeValidator)
      required = content_type_validators.filter_map { |validator| validator.send(:spoofing_protection_backend) }
      accepted_media, any_media = accepted_media_for(content_type_validators)
      optional = []

      validators.filter_map { |validator| VALIDATOR_MEDIA[validator.class] }.each do |media|
        required.concat(tools_of(media & accepted_media))
        next unless any_media

        # `duration` alone: whatever the file, only ffprobe can measure it.
        tools_of(media).one? ? required.concat(tools_of(media)) : optional.concat(tools_of(media))
      end

      [ required.uniq, optional.uniq - required ]
    end

    def tools_of(media)
      media.map { |medium| MEDIA_TOOLS.fetch(medium) }.uniq
    end

    # The media the content_type rules name, and whether files of any other
    # media may be accepted too: no rule, a Proc (only known at validation
    # time), or rules that do not always apply (`if:`, `on:`).
    def accepted_media_for(content_type_validators)
      always, sometimes = content_type_validators.partition { |validator| unconditional?(validator) }
      static = always.reject { |validator| validator.send(:proc_content_types?) }
      return [ static.map { |validator| media_of(validator) }.reduce(:&), false ] if static.any?

      [ (always + sometimes).flat_map { |validator| media_of(validator) }.uniq, true ]
    end

    def unconditional?(validator)
      !validator.options.keys.intersect?(%i[if unless on except_on])
    end

    def media_of(validator)
      validator.send(:static_content_types).flat_map { |type| media_of_type(type) }.uniq
    end

    def media_of_type(type)
      content_types = case type
      when Regexp then Marcel::TYPE_EXTS.keys.grep(type)
      when Proc then []
      when ContentTypeValidator::WILDCARD_CONTENT_TYPE then [ type.to_s ]
      when %r{/} then [ Marcel::MimeType.for(declared_type: type.to_s) ]
      else [ Marcel::MimeType.for(extension: type.to_s) ]
      end

      content_types.filter_map { |content_type| medium_of(content_type) }.uniq
    end

    # Same choice as ASVAnalyzable#metadata_analyzer_for.
    def medium_of(content_type)
      return :pdf if content_type == "application/pdf"

      medium = content_type.split("/").first.to_sym
      medium if MEDIA_TOOLS.key?(medium)
    end

    # nil when the tool works.
    def problem_with(tool)
      return problem_with_image_processor if tool == :image

      problem_with_command(ActiveStorage.paths[tool] || tool.to_s, VERSION_ARGUMENTS.fetch(tool))
    end

    def problem_with_image_processor
      case image_processor
      when :vips
        require "vips"
        nil
      when :mini_magick
        require "mini_magick"
        problem_with_command(*::MiniMagick::Tool.new("identify").command, "-version")
      else
        "unknown config.active_storage.variant_processor"
      end
    rescue LoadError => error
      error.message.lines.first.strip
    end

    # Runs the command like the analyzers do, instead of looking it up in the
    # PATH: a binary may be there and not start.
    def problem_with_command(*command)
      output, status = Open3.capture2e(*command)
      "#{command.first} cannot run: #{output.lines.first&.strip}" if status.exitstatus == CANNOT_RUN_STATUS
    rescue SystemCallError => error
      "#{command.first} cannot run: #{error.message}"
    end
  end
end
