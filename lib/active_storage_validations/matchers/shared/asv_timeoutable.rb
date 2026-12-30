# frozen_string_literal: true

require "active_support/concern"

module ActiveStorageValidations
  module Matchers
    # `#timeout(nil)` is a real expectation (the validator disables the
    # deadline), hence +defined?+ rather than a nil check.
    module ASVTimeoutable
      extend ActiveSupport::Concern

      def timeout(value)
        @timeout = value
        self
      end

      private

      def timeout_description
        "with timeout #{@timeout.inspect}" if defined?(@timeout)
      end

      def is_timeout_valid?
        return true unless defined?(@timeout)

        attribute_validators.any? do |validator|
          validator.options.key?(:timeout) && validator.options[:timeout] == @timeout
        end
      end
    end
  end
end
