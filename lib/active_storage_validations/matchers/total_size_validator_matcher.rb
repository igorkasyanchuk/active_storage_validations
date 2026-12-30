# frozen_string_literal: true

require_relative "size_validator_matcher"

module ActiveStorageValidations
  module Matchers
    def validate_total_size_of(attribute_name)
      TotalSizeValidatorMatcher.new(attribute_name)
    end

    class TotalSizeValidatorMatcher < SizeValidatorMatcher
      private

      def base_description
        "validate total file size of :#{@attribute_name}"
      end

      # Attaching the probe files to a has_one_attached raises Rails' unclear
      # "Could not find or build blob: expected attachable, got [...]".
      def initialize_subject(subject)
        super
        return unless is_a_valid_active_storage_attribute? && !many_attached?

        raise ArgumentError, "validate_total_size_of is only available for has_many_attached relations (:#{@attribute_name} is a has_one_attached)"
      end
    end
  end
end
