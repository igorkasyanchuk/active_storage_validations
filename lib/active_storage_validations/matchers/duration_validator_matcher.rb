# frozen_string_literal: true

require_relative "base_comparison_validator_matcher"
require_relative "shared/asv_timeoutable"

module ActiveStorageValidations
  module Matchers
    def validate_duration_of(attribute_name)
      DurationValidatorMatcher.new(attribute_name)
    end

    class DurationValidatorMatcher < BaseComparisonValidatorMatcher
      include ASVTimeoutable

      def precision(value)
        @precision = value
        self
      end

      private

      def base_description
        "validate file duration of :#{@attribute_name}"
      end

      def describe_value(value)
        value.is_a?(ActiveSupport::Duration) ? value.inspect : "#{value} seconds"
      end

      def failure_message_unit
        "seconds"
      end

      # One unit of the precision (1ms by default): with `precision: 1` a 1.999s
      # probe is compared as 2.0. A 1-second step made `less_than(1.second)`
      # probe duration 0, which DurationValidator treats as missing metadata.
      #
      # Without #precision, the coarsest one of the attribute's validators: under
      # `precision: 0`, a probe 1ms off a bound is compared as the bound itself.
      def smallest_measurement
        (10.0**-(@precision || validator_precisions.min || DurationValidator::DEFAULT_PRECISION)).seconds
      end

      def lowest_comparable_value
        smallest_measurement
      end

      def precision_description
        "with precision #{@precision}" if @precision
      end

      def is_precision_valid?
        @precision.nil? || validator_precisions.include?(@precision)
      end

      def validator_precisions
        attribute_validators.map { |validator| validator.options.fetch(:precision, DurationValidator::DEFAULT_PRECISION) }
      end

      def mock_value(duration, &block)
        Matchers.mock_metadata(io, { duration: duration }, &block)
      end
    end
  end
end
