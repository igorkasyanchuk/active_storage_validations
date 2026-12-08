# frozen_string_literal: true

require_relative "shared/asv_active_storageable"
require_relative "shared/asv_analyzable"
require_relative "shared/asv_attachable"
require_relative "shared/asv_errorable"
require_relative "shared/asv_optionable"
require_relative "shared/asv_symbolizable"

module ActiveStorageValidations
  class ContentTypeValidator < ActiveModel::EachValidator # :nodoc:
    include ASVActiveStorageable
    include ASVAnalyzable
    include ASVAttachable
    include ASVErrorable
    include ASVOptionable
    include ASVSymbolizable

    AVAILABLE_CHECKS = %i[with in].freeze
    AVAILABLE_SPOOFING_PROTECTION_VALUES = [ true, false, :file, :magika ].freeze
    ERROR_TYPES = %i[
      content_type_invalid
      content_type_spoofed
      attachment_missing
    ].freeze
    METADATA_KEYS = %i[content_type].freeze

    # Marcel lists a rarer extension first for some common types: messages
    # read "MPGA" for an MP3, "QT" for a MOV, "MP4A" for an M4A.
    HUMAN_EXTENSIONS = {
      "audio/mpeg" => "mp3",
      "audio/mp4" => "m4a",
      "video/quicktime" => "mov",
      "video/mpeg" => "mpg"
    }.freeze
    # State for a single attachable check. Active Model builds one validator per
    # class and reuses it for every record and every thread, so this must travel
    # through arguments rather than instance variables.
    # +written_content_types+: the MIME rules as written, also accepted as is
    # (see #authorized_content_type?).
    Context = Struct.new(:authorized_content_types, :content_type, :filename, :written_content_types)
    # "image/*", as in the HTML accept attribute: any type of that media type.
    WILDCARD_CONTENT_TYPE = %r{\A[a-z][a-z-]*/\*\z}

    def check_validity!
      ensure_exactly_one_validator_option
      unless options[:with].is_a?(Proc) || options[:in].is_a?(Proc)
        ensure_content_types_validity(static_content_types.grep_v(Proc))
      end
      ensure_spoofing_protection_validity
    end

    def validate_each(record, attribute, _value)
      return if no_attachments_to_validate?(record, attribute)

      authorized_content_types, written_content_types = authorized_content_types_from_options(record)
      return if authorized_content_types.empty?

      attachables_and_blobs(record, attribute).each do |attachable, blob|
        context = Context.new(authorized_content_types, blob.content_type, blob.filename.to_s, written_content_types)
        is_valid?(record, attribute, attachable, blob, context)
      end
    end

    private

    def authorized_content_types_from_options(record)
      flat_options = set_flat_options(record)
      # A Proc nested in the list may return an Array of its own.
      content_types = (Array.wrap(flat_options[:with]) + Array.wrap(flat_options[:in])).flatten.compact

      # Procs escape check_validity!, nested ones included; an unknown type they
      # return (e.g. "image/jpg") would otherwise reject every file with a blank
      # message.
      ensure_content_types_validity(content_types) if proc_content_types?

      # `[:jpg, :jpeg]` is one type: the message listed it twice ("JPG, JPG"),
      # and counted two, so it read "types are".
      authorized = content_types.map do |type|
        case type
        when WILDCARD_CONTENT_TYPE then type.to_s
        when String, Symbol then authorized_marcel_content_type(type.to_s)
        when Regexp then type
        end
      end.uniq

      [ authorized, written_mime_content_types(content_types) ]
    end

    # An alias rule ("audio/x-aac") resolves to its canonical type
    # ("audio/aac"), which an upload declared with the alias and no extension
    # (JS FormData, MediaRecorder) still does not resolve to: 4.1 compared the
    # rule as written, so it is accepted as written too.
    def written_mime_content_types(content_types)
      content_types.filter_map do |type|
        next unless type.is_a?(String) || type.is_a?(Symbol)

        type = type.to_s
        type if type.include?("/") && !type.match?(WILDCARD_CONTENT_TYPE)
      end.uniq
    end

    # Resolve a type as Marcel resolves an upload of it (declared type +
    # extension), or the two never compare equal: a .flac file declared as
    # the "audio/x-flac" alias resolves to "audio/flac", and the declared type
    # alone drops the parameters of "application/dita+xml;format=map".
    def authorized_marcel_content_type(type)
      extension = type.include?("/") ? marcel_extension(type) : type
      Marcel::MimeType.for(declared_type: type, extension: extension)
    end

    def marcel_extension(content_type)
      (Marcel::TYPE_EXTS[content_type] || Marcel::TYPE_EXTS[canonical_marcel_content_type(content_type)])&.first
    end

    # Check if the provided content_type is authorized and not spoofed against
    # the file io.
    def is_valid?(record, attribute, attachable, blob, context)
      authorized_content_type?(record, attribute, attachable, context) &&
        not_spoofing_content_type?(record, attribute, attachable, blob, context)
    end

    def authorized_content_type?(record, attribute, attachable, context)
      attachable_content_type_is_authorized = context.authorized_content_types.any? do |authorized_content_type|
        case authorized_content_type
        when WILDCARD_CONTENT_TYPE
          marcel_attachable_content_type(context).to_s.start_with?(authorized_content_type.delete_suffix("*"))
        when String then authorized_content_type == marcel_attachable_content_type(context)
        when Regexp then authorized_content_type.match?(marcel_attachable_content_type(context).to_s)
        end
      end
      attachable_content_type_is_authorized ||= Array(context.written_content_types).include?(marcel_attachable_content_type(context))

      return true if attachable_content_type_is_authorized

      add_content_type_invalid_error(record, attribute, attachable, context)
    end

    def marcel_attachable_content_type(context)
      Marcel::MimeType.for(declared_type: context.content_type, name: context.filename)
    end

    def not_spoofing_content_type?(record, attribute, attachable, blob, context)
      return true unless enable_spoofing_protection?

      detected_content_type = begin
        metadata_for(blob, attachable, METADATA_KEYS)&.fetch(:content_type, nil)
      rescue ActiveStorage::FileNotFoundError
        add_attachment_missing_error(record, attribute, attachable)
        return false
      end

      if content_type_mismatch?(marcel_attachable_content_type(context), detected_content_type)
        add_content_type_spoofed_error(record, attribute, attachable, context, detected_content_type)
      else
        true
      end
    end

    def enable_spoofing_protection?
      spoofing_protection_backend.present?
    end

    # +true+ and +:file+ both select the UNIX +file+ CLI; +:magika+ selects Magika.
    def spoofing_protection_backend
      case options[:spoofing_protection]
      when true, :file then :file
      when :magika then :magika
      end
    end

    def ensure_spoofing_protection_validity
      return unless options.key?(:spoofing_protection)
      return if AVAILABLE_SPOOFING_PROTECTION_VALUES.include?(options[:spoofing_protection])

      raise ArgumentError, <<~ERROR_MESSAGE
        Unknown spoofing_protection option: #{options[:spoofing_protection].inspect}.
        Allowed values: #{AVAILABLE_SPOOFING_PROTECTION_VALUES.map(&:inspect).join(", ")}
      ERROR_MESSAGE
    end

    # Compare the Marcel-resolved type (declared type + filename fallback), not
    # the raw blob content_type. A blank declared type still authorizes via
    # filename; spoofing must use the same resolved type or it would skip the
    # sniffer comparison.
    def content_type_mismatch?(attachable_content_type, detected_content_type)
      attachable_content_type.present? &&
        !content_types_intersect?(attachable_content_type, detected_content_type)
    end

    def content_types_intersect?(attachable_content_type, detected_content_type)
      enlarged_content_type(content_type_without_parameters(attachable_content_type)).intersect?(
        enlarged_content_type(content_type_without_parameters(detected_content_type))
      )
    end

    def enlarged_content_type(content_type)
      related = related_marcel_content_types(content_type)
      [
        content_type,
        *related,
        *parent_content_types(content_type),
        *related.flat_map { |type| parent_content_types(type) }
      ].compact.uniq
    end

    # Marcel 2 (Rails 8.2+) stores `text/xml`, `audio/x-m4a`, `audio/x-aac`, …
    # as aliases of a canonical type. `MimeType.extend` on an alias updates the
    # canonical entry, so spoofing must treat alias and canonical as the same
    # family. Marcel 1 has no TYPE_ALIASES; parent links in asv_marcelable cover it.
    def related_marcel_content_types(content_type)
      return [] unless defined?(Marcel::TYPE_ALIASES)

      canonical = canonical_marcel_content_type(content_type)
      aliases = Marcel::TYPE_ALIASES.each_key.select { |type| Marcel::TYPE_ALIASES[type] == canonical }
      [ canonical, *aliases ]
    end

    def canonical_marcel_content_type(content_type)
      type = content_type_without_parameters(content_type)
      return type unless defined?(Marcel::TYPE_ALIASES)

      Marcel::TYPE_ALIASES.fetch(type, type)
    end

    def parent_content_types(content_type)
      Marcel::TYPE_PARENTS[content_type] || []
    end

    def add_content_type_invalid_error(record, attribute, attachable, context)
      errors_options = initialize_and_populate_error_options(options, attachable, context)
      add_error(record, attribute, ERROR_TYPES.first, **errors_options)
      false
    end

    def add_content_type_spoofed_error(record, attribute, attachable, context, detected_content_type)
      errors_options = initialize_and_populate_error_options(options, attachable, context)
      errors_options[:detected_content_type] = detected_content_type
      errors_options[:detected_human_content_type] = content_type_to_human_format(detected_content_type)
      add_error(record, attribute, ERROR_TYPES.second, **errors_options)
      false
    end

    def initialize_and_populate_error_options(options, attachable, context)
      errors_options = initialize_error_options(options, attachable)
      errors_options[:content_type] = context.content_type
      errors_options[:human_content_type] = content_type_to_human_format(context.content_type)
      errors_options[:authorized_human_content_types] = content_type_to_human_format(context.authorized_content_types)
      errors_options[:count] = context.authorized_content_types.size
      errors_options
    end

    def content_type_to_human_format(content_type)
      Array(content_type)
        .map do |content_type|
          case content_type
          when String, Symbol then human_content_type(content_type.to_s)
          when Regexp then content_type.source
          end
        end
        .flatten
        .compact
        .uniq
        .join(", ")
    end

    # "image/png" => "PNG", "png" => "PNG". Types Marcel knows no extension for
    # (e.g. "inode/x-empty" detected on an empty file) fall back to the type
    # itself rather than disappearing from the message.
    def human_content_type(content_type)
      return content_type if content_type.match?(WILDCARD_CONTENT_TYPE)
      return content_type.upcase unless content_type.match?(/\//)

      canonical = canonical_marcel_content_type(content_type)
      (HUMAN_EXTENSIONS[canonical] || Marcel::TYPE_EXTS[canonical]&.first)&.upcase || content_type
    end

    def ensure_exactly_one_validator_option
      unless AVAILABLE_CHECKS.one? { |argument| options.key?(argument) }
        raise ArgumentError, "You must pass either :with or :in to the validator"
      end
    end

    # Procs are resolved per record, so their result is checked at validation
    # time (see #authorized_content_types_from_options) instead of at boot.
    def proc_content_types?
      static_content_types.any?(Proc)
    end

    # Flattened like the authorized list (#authorized_content_types_from_options):
    # an entry of a nested static list (`[%i[png gif], :pdf]`) escaped the boot
    # check, so a typo in it loaded and was silently never matched.
    def static_content_types
      (Array(options[:with]) + Array(options[:in])).flatten
    end

    def ensure_content_types_validity(content_types)
      content_types.each do |content_type|
        raise ArgumentError, invalid_content_type_option_message(content_type) if invalid_option?(content_type)
      end
    end

    def invalid_content_type_option_message(content_type)
      if content_type.to_s.match?(/\//)
        <<~ERROR_MESSAGE
          You must pass valid content types to the validator
          '#{content_type}' is not found in Marcel content types (Marcel::TYPE_EXTS + Marcel::MAGIC)
        ERROR_MESSAGE
      else
        <<~ERROR_MESSAGE
          You must pass valid content types extensions to the validator
          '#{content_type}' is not found in Marcel::EXTENSIONS
        ERROR_MESSAGE
      end
    end

    def invalid_option?(content_type)
      case content_type
      when String, Symbol
        content_type.to_s.match?(/\//) ? invalid_content_type?(content_type) : invalid_extension?(content_type)
      when Regexp
        false # We always validate regexes
      end
    end

    def invalid_content_type?(content_type)
      return invalid_media_type?(content_type) if content_type.to_s.match?(WILDCARD_CONTENT_TYPE)

      type = content_type_without_parameters(content_type.to_s)
      if type == "image/jpg"
        raise ArgumentError, "'image/jpg' is not a valid content type, you should use 'image/jpeg' instead"
      end

      # Some Marcel types only exist with their parameters or capitals
      # ("application/dita+xml;format=map", "…macroEnabled.12").
      all_available_marcel_content_types.exclude?(type) &&
        all_available_marcel_content_types.none? { |marcel_type| marcel_type.casecmp?(content_type.to_s) }
    end

    # "imag/*" would reject every file.
    def invalid_media_type?(content_type)
      media_type = content_type.to_s.delete_suffix("*")
      all_available_marcel_content_types.none? { |marcel_type| marcel_type.start_with?(media_type) }
    end

    def all_available_marcel_content_types
      @all_available_marcel_content_types ||= begin
        types = Marcel::TYPE_EXTS.keys
        types.concat(Marcel::MAGIC.map(&:first))
        types.concat(Marcel::TYPE_ALIASES.keys) if defined?(Marcel::TYPE_ALIASES)
        types.uniq
      end
    end

    def invalid_extension?(content_type)
      Marcel::MimeType.for(extension: content_type.to_s) == "application/octet-stream"
    end
  end
end
