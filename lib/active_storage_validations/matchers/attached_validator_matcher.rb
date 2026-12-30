# frozen_string_literal: true

require_relative "base_validator_matcher"

module ActiveStorageValidations
  module Matchers
    def validate_attached_of(attribute_name)
      AttachedValidatorMatcher.new(attribute_name)
    end

    class AttachedValidatorMatcher < BaseValidatorMatcher
      private

      def base_description
        "validate that :#{@attribute_name} must be attached"
      end

      def failure_description
        "validate attachment of :#{@attribute_name}"
      end

      def probes_match?
        expect_accepted("a file attached") { accepts? } &&
          expect_rejected("no file attached") { accepts?([]) }
      end

      def custom_message_rendered?
        renders_custom_message?([])
      end
    end
  end
end
