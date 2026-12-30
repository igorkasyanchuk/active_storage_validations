# frozen_string_literal: true

require "active_support/concern"

module ActiveStorageValidations
  module Matchers
    module ASVSpoofingProtectable
      extend ActiveSupport::Concern

      def spoofing_protection(value = true)
        @spoofing_protection = value
        self
      end

      private

      def spoofing_protection_description
        return unless defined?(@spoofing_protection)

        case @spoofing_protection
        when false then "without spoofing protection"
        when true then "with spoofing protection"
        else "with #{@spoofing_protection.inspect} spoofing protection"
        end
      end

      def is_spoofing_protection_valid?
        return true unless defined?(@spoofing_protection)

        # The validator option defaults to false.
        attribute_validators.any? do |validator|
          normalize_spoofing_protection(validator.options.fetch(:spoofing_protection, false)) == normalize_spoofing_protection(@spoofing_protection)
        end
      end

      # `true` selects the `file` backend.
      def normalize_spoofing_protection(value)
        value == true ? :file : value
      end
    end
  end
end
