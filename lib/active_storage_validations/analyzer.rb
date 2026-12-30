# frozen_string_literal: true

require_relative "asv_attachable_adapter"
require_relative "shared/asv_commandable"
require_relative "shared/asv_loggable"

module ActiveStorageValidations
  # = Active Storage Validations \Analyzer
  #
  # This is an abstract base class for analyzers, which extract metadata from attachables.
  # See ActiveStorageValidations::Analyzer::VideoAnalyzer for an example of a concrete subclass.
  #
  # Heavily (not to say 100%) inspired by Rails own ActiveStorage::Analyzer
  class Analyzer
    include ASVCommandable
    include ASVLoggable

    attr_reader :attachable

    def initialize(attachable, timeout: ActiveStorageValidations.command_timeout)
      @attachable = attachable
      @timeout = timeout
    end

    # Override this method in a concrete subclass. Have it return a String content type.
    def content_type
      raise NotImplementedError
    end

    # Override this method in a concrete subclass. Have it return a Hash of metadata.
    def metadata
      raise NotImplementedError
    end

    private

    # Yields the media object read from the file. An analysis that cannot be made
    # is logged and returns #skipped_analysis: it never raises from +valid?+.
    def read_media
      create_media_tempfile do |tempfile|
        result = media(tempfile)
        media_supported?(result) ? yield(result) : skip_analysis(unsupported_reason(result))
      end
    rescue Errno::ENOENT
      handle_missing_tool
    end

    # Override these in a concrete subclass, for the logs: "Skipping
    # #{analysis_name} because #{tool_name} isn't installed".
    def analysis_name
      raise NotImplementedError
    end

    def tool_name
      raise NotImplementedError
    end

    def media_supported?(media)
      media.present?
    end

    def unsupported_reason(_media)
      "#{tool_name} doesn't support the file"
    end

    def handle_missing_tool
      skip_analysis("#{tool_name} isn't installed")
    end

    def skip_analysis(reason)
      logger.info "Skipping #{analysis_name} because #{reason}"
      skipped_analysis
    end

    def skipped_analysis
      {}
    end

    # Memoized even when the command produced nothing (nil): `@media ||=` ran
    # it again on the next call, so a file ffprobe could not read was probed
    # twice (#read_media), a blob downloaded twice, and a command
    # that hangs held the validation for twice its timeout.
    def media(tempfile)
      return @media if defined?(@media)

      @media = media_attachable.with_media_path(tempfile, **media_path_options) do |path|
        media_from_path(path)
      end
    end

    def media_attachable
      @media_attachable ||= ASVAttachableAdapter.wrap(@attachable)
    end

    # Tempfile the attachable is copied to when it has no usable path (blob,
    # StringIO, …). Named after the attachable's extension, like
    # ActiveStorage::Blob#open: ImageMagick needs it to decode formats without
    # a magic number (ICO, TGA), which then pass as an upload but not as a blob.
    #
    # The file is only created when the attachable is copied (MediaTempfile),
    # and deleted when the block returns or raises.
    def create_media_tempfile
      tempfile = MediaTempfile.new([ "ActiveStorageValidations-", media_tempfile_extension ])
      yield tempfile
    ensure
      tempfile&.delete
    end

    def media_tempfile_extension
      extension = File.extname(media_attachable.filename.to_s)
      extension.match?(/\A\.[A-Za-z0-9]{1,16}\z/) ? extension : ""
    end

    # Override in a concrete subclass that only inspects the beginning of the
    # file to avoid downloading / copying all of it: { max_bytes: 1.megabyte }.
    def media_path_options
      {}
    end

    # Override this method in a concrete subclass. Have it return a media object.
    def media_from_path(path)
      raise NotImplementedError
    end

    def timeout_in_seconds
      return nil if @timeout.nil?

      @timeout.to_f
    end

    def instrument(analyzer)
      payload = {
        analyzer: analyzer,
        command: analyzer,
        timeout: timeout_in_seconds,
        timed_out: false,
        **file_payload
      }

      ActiveSupport::Notifications.instrument("analyze.active_storage_validations", payload) do
        started_at = monotonic_time
        result = yield payload
        payload[:duration] = monotonic_time - started_at
        result
      end
    end

    def mark_timed_out!(payload, command)
      payload[:timed_out] = true if payload
      ActiveSupport::Notifications.instrument(
        "timeout.active_storage_validations",
        analyzer: payload&.[](:analyzer) || command,
        command: command,
        timeout: timeout_in_seconds,
        **file_payload
      )
      logger.info "Skipping file analysis because #{command} timed out after #{timeout_in_seconds} seconds"
    end

    # The analyzed file, so a slow or timed out analysis can be traced back to
    # its upload. +blob_key+ is only known for a blob (+byte_size+ may be nil
    # for an IO that cannot tell). Instrumentation never fails the analysis.
    def file_payload
      @file_payload ||= begin
        file = media_attachable
        { filename: file.filename&.to_s, content_type: file.content_type, byte_size: file.byte_size, blob_key: file.blob_key }
      rescue StandardError
        { filename: nil, content_type: nil, byte_size: nil, blob_key: nil }
      end
    end
  end
end

require_relative "analyzer/media_tempfile"
