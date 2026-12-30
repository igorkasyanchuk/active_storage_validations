# frozen_string_literal: true

require_relative "base_comparison_validator"
require_relative "shared/asv_analyzable"
require_relative "shared/asv_attachable"

module ActiveStorageValidations
  class PagesValidator < BaseComparisonValidator
    include ASVAnalyzable
    include ASVAttachable

    ERROR_TYPES = %i[
      pages_not_less_than
      pages_not_less_than_or_equal_to
      pages_not_greater_than
      pages_not_greater_than_or_equal_to
      pages_not_between
      pages_not_equal_to
      media_metadata_missing
      attachment_missing
    ].freeze
    MEASURE = :pages
    METADATA_KEYS = %i[pages].freeze

    delegate :number_to_delimited, to: ActiveSupport::NumberHelper

    def validate_each(record, attribute, _value)
      return if no_attachments_to_validate?(record, attribute)

      validate_files_from_metadata(record, attribute, METADATA_KEYS, set_flat_options(record))
    end

    private

    def validate_file(record, attribute, file, metadata, flat_options)
      return add_media_metadata_missing_error(record, attribute, file, flat_options) unless metadata[:pages].to_i > 0

      validate_value(record, attribute, file, metadata[:pages], flat_options)
    end

    def format_bound_value(value)
      number_to_delimited(value)
    end
  end
end
