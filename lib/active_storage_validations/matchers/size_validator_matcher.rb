# frozen_string_literal: true

require_relative "base_comparison_validator_matcher"

module ActiveStorageValidations
  module Matchers
    def validate_size_of(attribute_name)
      SizeValidatorMatcher.new(attribute_name)
    end

    class SizeValidatorMatcher < BaseComparisonValidatorMatcher
      private

      def base_description
        "validate file size of :#{@attribute_name}"
      end

      def describe_value(value)
        ActiveSupport::NumberHelper.number_to_human_size(value)
      end

      def failure_message_unit
        "bytes"
      end

      def mock_value(size, &block)
        Matchers.stub_method(io, :size, size, &block)
      end
    end
  end
end
