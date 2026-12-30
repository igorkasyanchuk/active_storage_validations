# frozen_string_literal: true

module ActiveStorageValidations
  # ActiveStorageValidations::ASVSpoofingProtectable
  #
  # The +spoofing_protection:+ option of ContentTypeValidator: compares the type
  # a file declares with the one its content is detected as (+file+ or +magika+
  # command). Relies on ASVAnalyzable for the metadata cached on the blob.
  module ASVSpoofingProtectable
    extend ActiveSupport::Concern

    AVAILABLE_SPOOFING_PROTECTION_VALUES = [ true, false, :file, :magika ].freeze
    # Audio / video flavors of one container that the sniffers cannot tell
    # apart, since they read the container and not the codecs: Magika reports
    # audio/ogg for an Ogg Theora video, and browsers declare MediaRecorder
    # recordings as audio/webm while both sniffers report video/webm. Spoofing
    # compares each group as one type (Marcel itself is left untouched).
    SAME_CONTAINER_CONTENT_TYPES = [
      %w[audio/ogg video/ogg],
      %w[audio/webm video/webm]
    ].freeze

    private

    def validate_not_spoofed(record, attribute, attachable, blob, context)
      detected_content_type = content_type_metadata_for(blob, attachable)[:content_type]

      # A blank detected type means the sniffer produced nothing (command timed
      # out, file the backend cannot read, invalid CLI output). That is not
      # evidence of spoofing, so fail closed with a dedicated error instead.
      if detected_content_type.blank?
        add_error(record, attribute, :content_type_analysis_failed, **file_error_options(attachable, context))
      elsif content_type_mismatch?(marcel_attachable_content_type(context), detected_content_type)
        add_error(record, attribute, :content_type_spoofed, **file_error_options(attachable, context),
          detected_content_type: detected_content_type,
          detected_human_content_type: content_type_to_human_format(detected_content_type))
      end
    rescue ActiveStorage::FileNotFoundError
      add_attachment_missing_error(record, attribute, attachable, context)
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
        !content_types_related?(attachable_content_type, detected_content_type)
    end

    # The declared and detected types match when they are the same type (or
    # Marcel aliases of it), or when one is an ancestor of the other: the
    # sniffer may be less specific than the claim (`text/plain` for a CSV,
    # `application/zip` for a DOCX) or more specific (`text/csv` for a declared
    # `text/plain`). Two siblings never match: comparing both types' parents
    # let a PHP script (`text/x-php`) pass as `text/csv`, since both are
    # `text/plain` children, or a JAR pass as a DOCX (both under zip).
    def content_types_related?(attachable_content_type, detected_content_type)
      declared = content_type_family(content_type_without_parameters(attachable_content_type))
      detected = content_type_family(content_type_without_parameters(detected_content_type))

      declared.intersect?(detected) ||
        ancestor_content_types(declared).intersect?(detected) ||
        ancestor_content_types(detected).intersect?(declared)
    end

    # The type with its Marcel canonical type and aliases, and the other
    # flavors of its container (SAME_CONTAINER_CONTENT_TYPES).
    def content_type_family(content_type)
      family = [ content_type, *related_marcel_content_types(content_type) ].compact
      same_container = SAME_CONTAINER_CONTENT_TYPES.select { |group| family.intersect?(group) }

      (family + same_container.flatten).uniq
    end

    # Every type up the Marcel parent chain of the given types (and the aliases
    # of each ancestor), e.g. xlsm → x-tika-ooxml → zip.
    def ancestor_content_types(content_types)
      ancestors = []
      pending = content_types.flat_map { |type| parent_content_types(type) }

      while (type = pending.shift)
        next if ancestors.include?(type)

        ancestors << type
        pending.concat(content_type_family(type), parent_content_types(type))
      end

      ancestors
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

    # Same cache semantics as ASVAnalyzable#metadata_for, plus backend matching.
    # Legacy blobs that only have +asv_content_type+ (no backend key) are treated
    # as +:file+ — so existing file-backend analyses keep hitting the cache and
    # are not re-analyzed / rewritten.
    def content_type_metadata_for(blob, attachable)
      backend = spoofing_protection_backend
      cached = blob.active_storage_validations_metadata
      return cached if content_type_cache_hit?(cached, backend)

      new_metadata = sniff_content_type(attachable)
      return failed_content_type_metadata(backend) if content_type_analysis_failed?(new_metadata)

      blob.merge_into_active_storage_validations_metadata(new_metadata)
      persist_asv_metadata(blob)

      blob.active_storage_validations_metadata
    end

    def content_type_analysis_failed?(new_metadata)
      new_metadata.blank? || new_metadata[:content_type].blank?
    end

    # Do not return / persist another backend's cached type after a failed sniff
    # (timeout, unsupported file, invalid Magika JSON, …). Fail closed for this
    # request; leave blob metadata unchanged so a later attempt can retry.
    def failed_content_type_metadata(backend)
      { content_type: nil, content_type_backend: backend.to_s }
    end

    def content_type_cache_hit?(cached, backend)
      return false unless cached.present? && cached[:content_type].present?

      # Missing / blank backend => legacy file analysis (pre-Magika support).
      # Those blobs keep hitting the cache for +:file+ and are not rewritten.
      stored_backend = (cached[:content_type_backend].presence || "file").to_s
      stored_backend == backend.to_s
    end

    def sniff_content_type(attachable)
      analyzer = spoofing_protection_backend == :magika ? Analyzer::ContentTypeAnalyzer::Magika : Analyzer::ContentTypeAnalyzer::File
      analyzer.new(attachable, **analyzer_timeout_options).content_type
    end
  end
end
