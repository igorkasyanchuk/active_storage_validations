# frozen_string_literal: true

# Big thank you to the paperclip validation matchers:
# https://github.com/thoughtbot/paperclip/blob/v6.1.0/lib/paperclip/matchers/validate_attachment_size_matcher.rb

require_relative "base_validator_matcher"
require_relative "shared/asv_allow_blankable"

module ActiveStorageValidations
  module Matchers
    # Abstract class of the size / total_size / duration / pages matchers. A
    # concrete matcher defines +describe_value+, +failure_message_unit+ and
    # +mock_value+ (a probe file measuring that value).
    class BaseComparisonValidatorMatcher < BaseValidatorMatcher
      include ASVAllowBlankable

      def initialize(attribute_name)
        super
        @chain_descriptions = {}
        @bound_chains = []
      end

      def less_than(value)
        chain_bound(:less_than, "less than #{describe_value(value)}") { @max = value - smallest_measurement }
      end

      def less_than_or_equal_to(value)
        chain_bound(:less_than_or_equal_to, "less than or equal to #{describe_value(value)}") { @max = value }
      end

      def greater_than(value)
        chain_bound(:greater_than, "greater than #{describe_value(value)}") { @min = value + smallest_measurement }
      end

      def greater_than_or_equal_to(value)
        chain_bound(:greater_than_or_equal_to, "greater than or equal to #{describe_value(value)}") { @min = value }
      end

      # Exclusive ranges (`1...5`) reject the end bound. Probe the last included
      # value so `#between(80...100)` does not match an inclusive `80..100`.
      def between(range)
        description = "between #{describe_value(range.begin)} and #{describe_value(range.end)}#{" (excluded)" if range.exclude_end?}"
        chain_bound(:between, description) do
          @min = range.begin
          @max = range.exclude_end? ? range.end - smallest_measurement : range.end
        end
      end

      def equal_to(value)
        chain_bound(:equal_to, "equal to #{describe_value(value)}") { @exact = value }
      end

      private

      # Bounds are resolved once the subject is known: the probe step
      # (#smallest_measurement) may depend on the validator (duration
      # `precision:`).
      def chain_bound(name, description, &block)
        @chain_descriptions[name] = description
        @bound_chains << block
        self
      end

      def initialize_subject(subject)
        super
        @min = @max = @exact = nil
        @bound_chains.each(&:call)
        @max = nil if @max == Float::INFINITY
      end

      def chain_descriptions
        @chain_descriptions.values
      end

      def describe_value(value)
        raise NotImplementedError
      end

      def failure_message_unit
        raise NotImplementedError
      end

      def mock_value(value)
        raise NotImplementedError
      end

      def smallest_measurement
        1
      end

      # Size / total_size can probe 0 bytes. Duration / pages override: 0 is
      # media_metadata_missing rather than an in-range comparison.
      def lowest_comparable_value
        0
      end

      def probes_match?
        min_matches? && max_matches? && exact_matches?
      end

      # Probe the inclusive bound itself. Checking only min+1 / max-1 lets
      # less_than(n) satisfy less_than_or_equal_to(n) (and greater_than
      # satisfy greater_than_or_equal_to). A 0 that cannot be probed
      # (#lowest_comparable_value) is checked on the validator options.
      def min_matches?
        return true if @min.nil?

        rejects_value?(@min - smallest_measurement) &&
          accepts_value?([ @min, lowest_comparable_value ].max) &&
          (!unprobeable_zero?(@min) || validator_declares_zero_min?)
      end

      def max_matches?
        @max.nil? || (accepts_value?(@max) && rejects_value?(@max + smallest_measurement))
      end

      def exact_matches?
        return true if @exact.nil?
        return zero?(attribute_validator.options[:equal_to]) if unprobeable_zero?(@exact)

        accepts_value?(@exact) &&
          rejects_value?(@exact - smallest_measurement) &&
          rejects_value?(@exact + smallest_measurement)
      end

      def unprobeable_zero?(value)
        zero?(value) && value < lowest_comparable_value
      end

      def validator_declares_zero_min?
        options = attribute_validator.options
        zero?(options[:greater_than_or_equal_to]) || (options[:between].is_a?(Range) && zero?(options[:between].begin))
      end

      def zero?(value)
        value.is_a?(Numeric) && value.zero?
      end

      def accepts_value?(value)
        expect_accepted(describe_probe(value)) { mock_value(value) { accepts? } }
      end

      def rejects_value?(value)
        expect_rejected(describe_probe(value)) { mock_value(value) { accepts? } }
      end

      def describe_probe(value)
        "a #{value} #{failure_message_unit} test file"
      end

      # A value below every bound (an unanalyzable file for duration / pages)
      # gets the validator's custom `message:`, which every error type shares.
      # Without one, the message an error renders depends on its type: a value
      # just out of the chained bounds renders the comparison message, so
      # `with_message(/must be less than 2 seconds/)` matches a duration validator.
      def custom_message_rendered?
        below_min = @min - smallest_measurement if @min
        out_of_bounds = [
          (@max + smallest_measurement if @max),
          (below_min if below_min && below_min >= lowest_comparable_value),
          (@exact + smallest_measurement if @exact)
        ]

        [ -smallest_measurement, *out_of_bounds.compact ].any? { |value| mock_value(value) { renders_custom_message? } }
      end
    end
  end
end
