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
    def validate_dimensions_of(attribute_name)
      DimensionValidatorMatcher.new(attribute_name)
    end

    class DimensionValidatorMatcher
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
        @width_min = @width_max = @height_min = @height_max = nil
      end

      def description
        "validate the image dimensions of :#{@attribute_name}"
      end

      def failure_message
        message = [ "is expected to validate dimensions of :#{@attribute_name}" ]
        build_failure_message(message)
        message.join("\n")
      end

      def width(width)
        @width_min = @width_max = width
        self
      end

      def width_min(width)
        @width_min = width
        self
      end

      def width_max(width)
        @width_max = width
        self
      end

      def width_between(range)
        @width_min, @width_max = range_bounds(range)
        self
      end

      def height(height)
        @height_min = @height_max = height
        self
      end

      def height_min(height)
        @height_min = height
        self
      end

      def height_max(height)
        @height_max = height
        self
      end

      def height_between(range)
        @height_min, @height_max = range_bounds(range)
        self
      end

      def matches?(subject)
        @subject = subject.is_a?(Class) ? subject.new : subject
        @failure_message_artefacts = [] # a reused matcher listed earlier runs' probes too

        is_a_valid_active_storage_attribute? &&
          is_context_valid? &&
          is_except_on_valid? &&
          is_allowing_blank? &&
          is_timeout_valid? &&
          is_custom_message_valid? &&
          width_not_smaller_than_min? &&
          width_larger_than_min? &&
          width_smaller_than_max? &&
          width_not_larger_than_max? &&
          width_equals? &&
          height_not_smaller_than_min? &&
          height_larger_than_min? &&
          height_smaller_than_max? &&
          height_not_larger_than_max? &&
          height_equals?
      end

      protected

      def build_failure_message(message)
        return unless @failure_message_artefacts.present?

        message << "  but there seem to have issues with the matcher methods you used, since:"
        @failure_message_artefacts.each do |error_case|
          message << "  validation failed when provided with a #{error_case[:width]}x#{error_case[:height]}px test image"
        end
        message << "  whereas it should have passed"
      end

      # Exclusive ranges (`80...100`) reject the end bound. Probe the last
      # included value so `#width_between(80...100)` does not match an inclusive
      # `80..100`.
      def range_bounds(range)
        [ range.begin, last_included_dimension(range) ]
      end

      def last_included_dimension(range)
        range.end && range.exclude_end? ? range.end - 1 : range.end
      end

      def valid_width
        neutral_dimension(*axis_bounds(:width, @width_min, @width_max))
      end

      def valid_height
        neutral_dimension(*axis_bounds(:height, @height_min, @height_max))
      end

      # Bounds of the axis a probe does not test: the chained ones, else the
      # validator's own. A fixed fallback (1000px) fell outside e.g.
      # `height: { max: 300 }`, so `width_min(200)` failed on a validator that
      # also bounds the height.
      def axis_bounds(axis, chained_min, chained_max)
        return [ chained_min, chained_max ] if chained_min || chained_max

        bounds = attribute_validators.map { |validator| declared_axis_bounds(validator.options, axis) }
        [ bounds.filter_map(&:first).max, bounds.filter_map(&:last).min ]
      end

      def declared_axis_bounds(options, axis)
        option = resolve_option(options[axis])

        case option
        when Numeric then [ option, option ]
        when Hash then declared_hash_bounds(option)
        else [ declared_side(options[:min], axis), declared_side(options[:max], axis) ]
        end
      end

      def declared_hash_bounds(option)
        range = resolve_option(option[:in])
        return [ range.begin, last_included_dimension(range) ] if range.is_a?(Range)

        [ resolve_option(option[:min]), resolve_option(option[:max]) ]
      end

      # Top-level `min: { width:, height: }` / `max: { width:, height: }`, or the
      # deprecated `min: width..height`.
      def declared_side(option, axis)
        size = resolve_option(option)
        return axis == :width ? size.begin : size.end if size.is_a?(Range)

        resolve_option(size[axis]) if size
      end

      def resolve_option(option)
        return option unless option.is_a?(Proc)

        option.arity.zero? ? option.call : option.call(@subject)
      end

      # A value satisfying the bounds of one axis, used while probing the
      # other axis. A fixed ceiling (the former 2000px default) fell below any
      # larger min and made e.g. `width_min(2048).height_min(100)` fail its
      # height probes.
      def neutral_dimension(min, max)
        return (min + max) / 2 if min && max
        return min + 1 if min
        return [ max - 1, 1 ].max if max

        1000
      end

      def width_not_smaller_than_min?
        @width_min.nil? || @width_min < 1 || !passes_validation_with_dimensions(@width_min - 1, valid_height)
      end

      # Probe the inclusive bound itself *and* min+1. Checking only min+1 lets
      # an exclusive min (`>` instead of `>=`) satisfy #width_min; checking only
      # the bound lets an exact `width: n` satisfy #width_min(n). Skip a 0px
      # bound probe (media_metadata_missing) and require the validator option.
      def width_larger_than_min?
        return true if @width_min.nil? || @width_min == @width_max

        passes_min_probes?(:width, @width_min, valid_height)
      end

      def width_smaller_than_max?
        return true if @width_max.nil? || @width_min == @width_max

        passes_validation_with_dimensions(@width_max, valid_height) &&
          passes_interior_max?(@width_max, valid_height, :width)
      end

      def width_not_larger_than_max?
        @width_max.nil? || !passes_validation_with_dimensions(@width_max + 1, valid_height)
      end

      def width_equals?
        @width_min.nil? || @width_min != @width_max || passes_validation_with_dimensions(@width_min, valid_height)
      end

      def height_not_smaller_than_min?
        @height_min.nil? || @height_min < 1 || !passes_validation_with_dimensions(valid_width, @height_min - 1)
      end

      def height_larger_than_min?
        return true if @height_min.nil? || @height_min == @height_max

        passes_min_probes?(:height, @height_min, valid_width)
      end

      def height_smaller_than_max?
        return true if @height_max.nil? || @height_min == @height_max

        passes_validation_with_dimensions(valid_width, @height_max) &&
          passes_interior_max?(@height_max, valid_width, :height)
      end

      def height_not_larger_than_max?
        @height_max.nil? || !passes_validation_with_dimensions(valid_width, @height_max + 1)
      end

      def height_equals?
        @height_min.nil? || @height_min != @height_max || passes_validation_with_dimensions(valid_width, @height_min)
      end

      def passes_min_probes?(axis, min, other)
        if min < 1
          passes_axis?(axis, 1, other) && dimension_min_zero?(axis)
        else
          passes_axis?(axis, min, other) && passes_axis?(axis, min + 1, other)
        end
      end

      def passes_axis?(axis, value, other)
        if axis == :width
          passes_validation_with_dimensions(value, other)
        else
          passes_validation_with_dimensions(other, value)
        end
      end

      # The 1px probe passed: a `width` / `height` without a declared lower
      # bound accepts the smallest size too (as in 4.1), `min: 1` must not match.
      def dimension_min_zero?(axis)
        opt = attribute_validator&.options&.[](axis)
        return true unless opt.is_a?(Hash) && opt.key?(:min)

        opt[:min] == 0
      end

      # 0px probes are media_metadata_missing, not a bound miss. Skip max-1
      # when it would be below 1px so #width_max(1) can match a correct validator.
      def passes_interior_max?(max, other, axis)
        interior = max - 1
        return true unless interior.positive?

        if axis == :width
          passes_validation_with_dimensions(interior, other)
        else
          passes_validation_with_dimensions(other, interior)
        end
      end

      def passes_validation_with_dimensions(width, height)
        mock_dimensions_for(width, height) do
          validate
          detach_file
          is_valid? || add_failure_message_artefact(width, height)
        end
      end

      def add_failure_message_artefact(width, height)
        @failure_message_artefacts << { width: width, height: height }
        false
      end

      def is_custom_message_valid?
        return true unless @custom_message

        custom_message_probe_dimensions.any? do |width, height|
          mock_dimensions_for(width, height) do
            validate
            detach_file
            has_an_error_message_which_is_custom_message?
          end
        end
      end

      # An unanalyzable file gets the validator's custom `message:`, shared by
      # every error type. Without one, a size just out of the chained bounds
      # renders the bound's message (`with_message(/width must be equal to 150/)`).
      def custom_message_probe_dimensions
        out_of_bounds = [
          ([ @width_max + 1, valid_height ] if @width_max),
          ([ @width_min - 1, valid_height ] if @width_min && @width_min > 1),
          ([ valid_width, @height_max + 1 ] if @height_max),
          ([ valid_width, @height_min - 1 ] if @height_min && @height_min > 1)
        ]
        [ [ -1, -1 ], *out_of_bounds.compact ]
      end

      def mock_dimensions_for(width, height)
        Matchers.mock_metadata(io, { width: width, height: height }) do
          attach_file
          yield
        end
      end
    end
  end
end
