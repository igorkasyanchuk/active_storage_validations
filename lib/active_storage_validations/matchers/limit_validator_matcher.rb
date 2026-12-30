# frozen_string_literal: true

require_relative "base_validator_matcher"
require_relative "shared/asv_allow_blankable"

module ActiveStorageValidations
  module Matchers
    def validate_limits_of(name)
      LimitValidatorMatcher.new(name)
    end

    class LimitValidatorMatcher < BaseValidatorMatcher
      include ASVAllowBlankable

      def min(count)
        @min = count
        self
      end

      def max(count)
        @max = count
        self
      end

      private

      def base_description
        "validate the limit files of :#{@attribute_name}"
      end

      def failure_description
        "validate limit file of :#{@attribute_name}"
      end

      def chain_descriptions
        [
          ("at least #{describe_count(@min)}" if @min),
          ("at most #{describe_count(@max)}" if @max)
        ].compact
      end

      def describe_count(count)
        "#{count} #{"file".pluralize(count)}"
      end

      def probes_match?
        min_matches? && max_matches?
      end

      # Under `allow_blank`, 0 files skip the validator instead of failing it.
      def min_matches?
        return true if @min.nil?

        (@min.zero? || (@allow_blank && @min == 1) || rejects_count?(@min - 1)) &&
          accepts_count?(@min) &&
          (@min.positive? || validator_accepts_no_file?) &&
          (@min == @max || accepts_count?(@min + 1))
      end

      # No count below `max(0)` to probe.
      def max_matches?
        return true if @max.nil?

        (@max.zero? || @min == @max || accepts_count?(@max - 1)) &&
          accepts_count?(@max) &&
          rejects_count?(@max + 1)
      end

      # A validator without a lower bound accepts 0 files too; `min: 1` under
      # `allow_blank` passes the 0-file probe and must not match.
      def validator_accepts_no_file?
        options = attribute_validator.options
        !options.key?(:min) || options[:min] == 0
      end

      def accepts_count?(count)
        expect_accepted("#{count} file(s)") { accepts?(probe_files(count)) }
      end

      def rejects_count?(count)
        expect_rejected("#{count} file(s)") { accepts?(probe_files(count)) }
      end

      def probe_files(count)
        Array.new(count, dummy_file)
      end

      def custom_message_rendered?
        raise ArgumentError, "#with_message needs #min or #max to build a file count the validator rejects" if @min.nil? && @max.nil?

        # No file count the validator rejects (`min(0)`, or `min(1)` under
        # `allow_blank`): check the declared message rather than pass unchecked.
        count = rejected_count
        return renders_custom_message?(probe_files(count)) if count

        attribute_validators.any? { |validator| custom_message_matches?(validator.options[:message]) }
      end

      # A file count the validator rejects: below min, else above max. 0 files
      # is not a rejected count under allow_blank (the validator is skipped).
      def rejected_count
        below_min = @min - 1 if @min&.positive?
        below_min = nil if below_min&.zero? && @allow_blank

        below_min || (@max + 1 if @max)
      end
    end
  end
end
