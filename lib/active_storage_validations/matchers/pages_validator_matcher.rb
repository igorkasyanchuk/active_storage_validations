# frozen_string_literal: true

require_relative "base_comparison_validator_matcher"
require_relative "shared/asv_timeoutable"

module ActiveStorageValidations
  module Matchers
    def validate_pages_of(attribute_name)
      PagesValidatorMatcher.new(attribute_name)
    end

    class PagesValidatorMatcher < BaseComparisonValidatorMatcher
      include ASVTimeoutable

      private

      def base_description
        "validate file number of pages of :#{@attribute_name}"
      end

      def describe_value(value)
        "#{value} #{"page".pluralize(value)}"
      end

      def failure_message_unit
        "pages"
      end

      # 0 pages is media_metadata_missing.
      def lowest_comparable_value
        1
      end

      def mock_value(pages, &block)
        Matchers.mock_metadata(io, { pages: pages }, &block)
      end
    end
  end
end
