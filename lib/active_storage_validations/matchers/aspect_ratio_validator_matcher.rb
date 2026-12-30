# frozen_string_literal: true

require_relative "base_validator_matcher"
require_relative "shared/asv_allow_blankable"
require_relative "shared/asv_listable"
require_relative "shared/asv_timeoutable"

module ActiveStorageValidations
  module Matchers
    def validate_aspect_ratio_of(attribute_name)
      AspectRatioValidatorMatcher.new(attribute_name)
    end

    class AspectRatioValidatorMatcher < BaseValidatorMatcher
      include ASVAllowBlankable
      include ASVListable
      include ASVTimeoutable

      PORTRAIT_PROBES = [ [ 100, 200 ], [ 900, 1600 ], [ 300, 400 ], [ 1000, 1414 ] ].freeze
      # A4 at 72 and 300 dpi.
      A_SERIES_PROBES = [ [ 595, 842 ], [ 2480, 3508 ] ].freeze
      # An unanalyzable file gets the validator's custom `message:`, shared by
      # every error type. Without one, a shape the validator rejects renders the
      # ratio's message (`with_message(/must be square/)`): any validator rejects
      # one of a square, a portrait and a landscape image.
      CUSTOM_MESSAGE_PROBES = [ [ -1, -1 ], [ 100, 100 ], [ 100, 200 ], [ 200, 100 ] ].freeze

      private

      def base_description
        "validate the aspect ratios allowed on :#{@attribute_name}"
      end

      def failure_description
        "validate aspect ratio of :#{@attribute_name}"
      end

      def list_label
        "aspect ratio"
      end

      def describe_values(aspect_ratios)
        super(aspect_ratios.map(&:inspect))
      end

      # A named ratio covers many shapes: allowed when every probe passes, rejected
      # when none does. With a single 200x100 probe, `rejecting(:landscape)` would
      # match `aspect_ratio: :is_16_9`.
      def value_allowed?(aspect_ratio)
        probes_for(aspect_ratio).all? { |width, height| with_dimensions(width, height) { accepts? } }
      end

      def value_rejected?(aspect_ratio)
        probes_for(aspect_ratio).none? { |width, height| with_dimensions(width, height) { accepts? } }
      end

      def custom_message_rendered?
        CUSTOM_MESSAGE_PROBES.any? { |width, height| with_dimensions(width, height) { renders_custom_message? } }
      end

      def with_dimensions(width, height, &block)
        Matchers.mock_metadata(io, { width: width, height: height }, &block)
      end

      def probes_for(aspect_ratio)
        case aspect_ratio
        when :square then [ [ 100, 100 ] ]
        when :portrait then PORTRAIT_PROBES
        when :landscape then PORTRAIT_PROBES.map(&:reverse)
        when :a_series_portrait then A_SERIES_PROBES
        when :a_series_landscape then A_SERIES_PROBES.map(&:reverse)
        when :a_series then A_SERIES_PROBES + A_SERIES_PROBES.map(&:reverse)
        when validator_class::ASPECT_RATIO_REGEX
          x, y = aspect_ratio.match(validator_class::ASPECT_RATIO_REGEX).captures.map(&:to_i)
          [ [ 100 * x, 100 * y ] ]
        else
          [ [ -1, -1 ] ]
        end
      end
    end
  end
end
