# frozen_string_literal: true

# Big thank you to the paperclip validation matchers:
# https://github.com/thoughtbot/paperclip/blob/v6.1.0/lib/paperclip/matchers/validate_attachment_content_type_matcher.rb

require_relative "base_validator_matcher"
require_relative "shared/asv_allow_blankable"
require_relative "shared/asv_listable"
require_relative "shared/asv_spoofing_protectable"
require_relative "shared/asv_timeoutable"

module ActiveStorageValidations
  module Matchers
    def validate_content_type_of(attribute_name)
      ContentTypeValidatorMatcher.new(attribute_name)
    end

    class ContentTypeValidatorMatcher < BaseValidatorMatcher
      include ASVAllowBlankable
      include ASVListable
      include ASVSpoofingProtectable
      include ASVTimeoutable

      # Errors added by the spoofing analysis, see #validator_errors
      SPOOFING_ERRORS = %i[content_type_spoofed content_type_analysis_failed].freeze

      private

      def base_description
        "validate the content types allowed on :#{@attribute_name}"
      end

      def failure_description
        "validate the content types of :#{@attribute_name}"
      end

      def list_label
        "content type"
      end

      # A type Marcel knows as written is kept: Marcel resolves the
      # parameterized ones (`application/dita+xml;format=map`) without their
      # parameters, which their validator does not authorize.
      def normalize_values(content_types)
        content_types.map do |content_type|
          type = content_type.to_s
          next type if Marcel::TYPE_EXTS.key?(type) || wildcard?(type)

          Marcel::MimeType.for(declared_type: type, extension: type)
        end
      end

      def wildcard?(type)
        type.match?(ActiveStorageValidations::ContentTypeValidator::WILDCARD_CONTENT_TYPE)
      end

      # A wildcard ("image/*") is allowed when every type Marcel knows of that
      # media type is, and rejected when none of them is.
      def value_allowed?(type)
        probes_for(type).all? { |probe| accepts_type?(probe) }
      end

      def value_rejected?(type)
        probes_for(type).none? { |probe| accepts_type?(probe) }
      end

      def probes_for(type)
        return [ type ] unless wildcard?(type)

        media_type = type.delete_suffix("*")
        Marcel::TYPE_EXTS.keys.select { |marcel_type| marcel_type.start_with?(media_type) }
      end

      # The probe file is empty, so spoofing_protection would only run the
      # `file` / `magika` CLI to have its verdict ignored (see
      # #validator_errors), and raise when the CLI is missing.
      # Mock the sniffer like the metadata matchers mock their analyzers.
      def accepts_type?(content_type)
        file = probe_file(content_type)

        Matchers.mock_metadata(file, { content_type: content_type }) { accepts?([ file ]) }
      end

      def custom_message_rendered?
        renders_custom_message?([ probe_file("fake/fake") ])
      end

      def probe_file(content_type)
        type = content_type
        type = Marcel::TYPE_ALIASES.fetch(type, type) if defined?(Marcel::TYPE_ALIASES)
        extension = Marcel::TYPE_EXTS[type]&.first || "fake"

        probe_attachable(io: StringIO.new, filename: "test.#{extension}", content_type: content_type)
      end

      # The probe files are empty, i.e. spoofed: ignore what the spoofing
      # analysis says about them.
      def validator_errors
        super.reject { |error| SPOOFING_ERRORS.include?(error.type) }
      end
    end
  end
end
