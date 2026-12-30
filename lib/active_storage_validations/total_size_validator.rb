# frozen_string_literal: true

require_relative "size_validator"

module ActiveStorageValidations
  class TotalSizeValidator < SizeValidator
    ERROR_TYPES = %i[
      total_file_size_not_less_than
      total_file_size_not_less_than_or_equal_to
      total_file_size_not_greater_than
      total_file_size_not_greater_than_or_equal_to
      total_file_size_not_between
      total_file_size_not_equal_to
    ].freeze

    MEASURE = :total_file_size

    def validate_each(record, attribute, _value)
      custom_check_validity!(record, attribute)

      return if no_attachments?(record, attribute)

      # Files marked for destruction do not count. When none remains, there is
      # nothing to validate, as for a record without files: `greater_than`
      # used to fail it with "current size is 0 Bytes".
      files = attached_files(record, attribute)
      return if files.empty?

      total_file_size = files.sum { |file| file.blob.byte_size }
      validate_value(record, attribute, nil, total_file_size, set_flat_options(record))
    end

    private

    def custom_check_validity!(record, attribute)
      # We can't perform this check in the #check_validity! hook because we do not
      # have enough data (only options & attributes are accessible)
      unless record.send(attribute).is_a?(ActiveStorage::Attached::Many)
        raise ArgumentError, "This validator is only available for has_many_attached relations"
      end
    end
  end
end
