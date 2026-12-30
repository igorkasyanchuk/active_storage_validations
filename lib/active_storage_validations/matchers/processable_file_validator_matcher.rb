# frozen_string_literal: true

require_relative "base_validator_matcher"
require_relative "shared/asv_allow_blankable"
require_relative "shared/asv_timeoutable"

module ActiveStorageValidations
  module Matchers
    def validate_processable_file_of(name)
      ProcessableFileValidatorMatcher.new(name)
    end

    class ProcessableFileValidatorMatcher < BaseValidatorMatcher
      include ASVAllowBlankable
      include ASVTimeoutable

      private

      def base_description
        "validate that :#{@attribute_name} is a processable file"
      end

      def failure_description
        "validate the processable file of :#{@attribute_name}"
      end

      def probes_match?
        expect_accepted("a processable file") { accepts?([ processable_image ]) } &&
          expect_rejected("a non-processable file") { accepts?([ not_processable_image ]) }
      end

      def custom_message_rendered?
        renders_custom_message?([ not_processable_image ])
      end
    end
  end
end
