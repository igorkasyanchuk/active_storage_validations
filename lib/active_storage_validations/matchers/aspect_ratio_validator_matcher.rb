# frozen_string_literal: true

require_relative "shared/asv_active_storageable"
require_relative "shared/asv_allow_blankable"
require_relative "shared/asv_attachable"
require_relative "shared/asv_contextable"
require_relative "shared/asv_except_onable"
require_relative "shared/asv_messageable"
require_relative "shared/asv_rspecable"
require_relative "shared/asv_timeoutable"
require_relative "shared/asv_validatable"

module ActiveStorageValidations
  module Matchers
    def validate_aspect_ratio_of(attribute_name)
      AspectRatioValidatorMatcher.new(attribute_name)
    end

    class AspectRatioValidatorMatcher
      include ASVActiveStorageable
      include ASVAllowBlankable
      include ASVAttachable
      include ASVContextable
      include ASVExceptOnable
      include ASVMessageable
      include ASVRspecable
      include ASVTimeoutable
      include ASVValidatable

      def initialize(attribute_name)
        initialize_allow_blankable
        initialize_contextable
        initialize_except_onable
        initialize_messageable
        initialize_rspecable
        initialize_timeoutable
        @attribute_name = attribute_name
        @allowed_aspect_ratios = @rejected_aspect_ratios = []
      end

      def base_description
        "validate the aspect ratios allowed on :#{@attribute_name}"
      end

      def failure_message
        message = [ "is expected to validate aspect ratio of :#{@attribute_name}" ]
        build_failure_message(message)
        message.join("\n")
      end

      def allowing(*aspect_ratios)
        @allowed_aspect_ratios = aspect_ratios.flatten
        self
      end

      def rejecting(*aspect_ratios)
        @rejected_aspect_ratios = aspect_ratios.flatten
        self
      end

      def matches?(subject)
        initialize_subject(subject)
        @allowed_aspect_ratios_not_allowed = @rejected_aspect_ratios_not_rejected = nil

        is_a_valid_active_storage_attribute? &&
          has_validator? &&
          is_context_valid? &&
          is_except_on_valid? &&
          is_allowing_blank? &&
          is_timeout_valid? &&
          is_custom_message_valid? &&
          all_allowed_aspect_ratios_allowed? &&
          all_rejected_aspect_ratios_rejected?
      end

      protected

      def chain_descriptions
        [
          ("allowing #{describe_aspect_ratios(@allowed_aspect_ratios)}" if @allowed_aspect_ratios.any?),
          ("rejecting #{describe_aspect_ratios(@rejected_aspect_ratios)}" if @rejected_aspect_ratios.any?)
        ].compact
      end

      def describe_aspect_ratios(aspect_ratios)
        aspect_ratios.map(&:inspect).to_sentence(locale: false)
      end

      def build_failure_message(message)
        if @allowed_aspect_ratios_not_allowed.present?
          message << "  the following aspect ratio#{'s' if @allowed_aspect_ratios.count > 1} should be allowed: :#{@allowed_aspect_ratios.join(", :")}"
          message << "  but #{pluralize(@allowed_aspect_ratios_not_allowed)} rejected"
        end

        if @rejected_aspect_ratios_not_rejected.present?
          message << "  the following aspect ratio#{'s' if @rejected_aspect_ratios.count > 1} should be rejected: :#{@rejected_aspect_ratios.join(", :")}"
          message << "  but #{pluralize(@rejected_aspect_ratios_not_rejected)} accepted"
        end
      end

      def pluralize(aspect_ratios)
        if aspect_ratios.count == 1
          ":#{aspect_ratios[0]} was"
        else
          ":#{aspect_ratios.join(", :")} were"
        end
      end

      def all_allowed_aspect_ratios_allowed?
        @allowed_aspect_ratios_not_allowed = @allowed_aspect_ratios.reject { |aspect_ratio| aspect_ratio_allowed?(aspect_ratio) }
        @allowed_aspect_ratios_not_allowed.empty?
      end

      def all_rejected_aspect_ratios_rejected?
        @rejected_aspect_ratios_not_rejected = @rejected_aspect_ratios.reject { |aspect_ratio| aspect_ratio_rejected?(aspect_ratio) }
        @rejected_aspect_ratios_not_rejected.empty?
      end

      # A named ratio covers many shapes: allowed when every probe passes,
      # rejected when none does. A single 200x100 probe let
      # `rejecting(:landscape)` match `aspect_ratio: :is_16_9`.
      def aspect_ratio_allowed?(aspect_ratio)
        widths_and_heights_for(aspect_ratio).all? { |width, height| dimensions_valid?(width, height) }
      end

      def aspect_ratio_rejected?(aspect_ratio)
        widths_and_heights_for(aspect_ratio).none? { |width, height| dimensions_valid?(width, height) }
      end

      def dimensions_valid?(width, height)
        mock_dimensions_for(width, height) do
          validate
          detach_file
          is_valid?
        end
      end

      def is_custom_message_valid?
        return true unless @custom_message

        CUSTOM_MESSAGE_PROBES.any? do |width, height|
          mock_dimensions_for(width, height) do
            validate
            detach_file
            has_an_error_message_which_is_custom_message?
          end
        end
      end

      # An unanalyzable file gets the validator's custom `message:`, shared by
      # every error type. Without one, a shape the validator rejects renders the
      # ratio's message (`with_message(/must be square/)`): any validator rejects
      # one of a square, a portrait and a landscape image.
      CUSTOM_MESSAGE_PROBES = [ [ -1, -1 ], [ 100, 100 ], [ 100, 200 ], [ 200, 100 ] ].freeze

      def mock_dimensions_for(width, height)
        Matchers.mock_metadata(io, { width: width, height: height }) do
          attach_file
          yield
        end
      end

      PORTRAIT_PROBES = [ [ 100, 200 ], [ 900, 1600 ], [ 300, 400 ], [ 1000, 1414 ] ].freeze
      # A4 at 72 and 300 dpi.
      A_SERIES_PROBES = [ [ 595, 842 ], [ 2480, 3508 ] ].freeze

      def widths_and_heights_for(aspect_ratio)
        case aspect_ratio
        when :square then [ [ 100, 100 ] ]
        when :portrait then PORTRAIT_PROBES
        when :landscape then PORTRAIT_PROBES.map(&:reverse)
        when :a_series_portrait then A_SERIES_PROBES
        when :a_series_landscape then A_SERIES_PROBES.map(&:reverse)
        when :a_series then A_SERIES_PROBES + A_SERIES_PROBES.map(&:reverse)
        when validator_class::ASPECT_RATIO_REGEX
          aspect_ratio =~ validator_class::ASPECT_RATIO_REGEX
          x = Regexp.last_match(1).to_i
          y = Regexp.last_match(2).to_i

          [ [ 100 * x, 100 * y ] ]
        else
          [ [ -1, -1 ] ]
        end
      end
    end
  end
end
