# frozen_string_literal: true

require_relative "base_validator_matcher"
require_relative "shared/asv_allow_blankable"
require_relative "shared/asv_timeoutable"

module ActiveStorageValidations
  module Matchers
    def validate_dimensions_of(attribute_name)
      DimensionValidatorMatcher.new(attribute_name)
    end

    class DimensionValidatorMatcher < BaseValidatorMatcher
      include ASVAllowBlankable
      include ASVTimeoutable

      AXES = %i[width height].freeze

      def initialize(attribute_name)
        super
        @min = {}
        @max = {}
      end

      # #width, #width_min, #width_max, #width_between, and the same for height.
      AXES.each do |axis|
        define_method(axis) do |value|
          @min[axis] = @max[axis] = value
          self
        end

        define_method(:"#{axis}_min") do |value|
          @min[axis] = value
          self
        end

        define_method(:"#{axis}_max") do |value|
          @max[axis] = value
          self
        end

        # Exclusive ranges (`80...100`) reject the end bound. Probe the last
        # included value so `#width_between(80...100)` does not match an
        # inclusive `80..100`.
        define_method(:"#{axis}_between") do |range|
          @min[axis] = range.begin
          @max[axis] = last_included_dimension(range)
          self
        end
      end

      private

      def base_description
        "validate the image dimensions of :#{@attribute_name}"
      end

      def failure_description
        "validate dimensions of :#{@attribute_name}"
      end

      def chain_descriptions
        AXES.filter_map { |axis| describe_axis(axis, @min[axis], @max[axis]) }
      end

      def describe_axis(axis, min, max)
        if min && min == max then "#{axis} #{min}px"
        elsif min && max then "#{axis} between #{min}px and #{max}px"
        elsif min then "#{axis} at least #{min}px"
        elsif max then "#{axis} at most #{max}px"
        end
      end

      def probes_match?
        AXES.all? { |axis| axis_matches?(axis, @min[axis], @max[axis]) }
      end

      # Probe the inclusive bound itself *and* the value inside it. Checking
      # only min+1 lets an exclusive min (`>` instead of `>=`) satisfy
      # #width_min; checking only the bound lets an exact `width: n` satisfy
      # #width_min(n). A 0px probe is media_metadata_missing, not a bound miss:
      # it is never made.
      def axis_matches?(axis, min, max)
        exact = min == max

        (min.nil? || min < 1 || rejects?(axis, min - 1)) &&
          (min.nil? || exact || accepts_from_min?(axis, min)) &&
          (max.nil? || exact || (accepts_axis?(axis, max) && (max <= 1 || accepts_axis?(axis, max - 1)))) &&
          (max.nil? || rejects?(axis, max + 1)) &&
          (min.nil? || !exact || accepts_axis?(axis, min))
      end

      def accepts_from_min?(axis, min)
        return accepts_axis?(axis, 1) && axis_unbounded_below?(axis) if min < 1

        accepts_axis?(axis, min) && accepts_axis?(axis, min + 1)
      end

      # The 1px probe passed: a `width` / `height` without a declared lower
      # bound accepts the smallest size too, `min: 1` must not match.
      def axis_unbounded_below?(axis)
        option = attribute_validator.options[axis]
        !option.is_a?(Hash) || !option.key?(:min) || option[:min] == 0
      end

      def accepts_axis?(axis, value)
        width, height = dimensions_for(axis, value)
        expect_accepted("a #{width}x#{height}px test image") { with_dimensions(width, height) { accepts? } }
      end

      def rejects?(axis, value)
        width, height = dimensions_for(axis, value)
        expect_rejected("a #{width}x#{height}px test image") { with_dimensions(width, height) { accepts? } }
      end

      # An unanalyzable file gets the validator's custom `message:`, shared by
      # every error type. Without one, a size just out of the chained bounds
      # renders the bound's message (`with_message(/width must be equal to 150/)`).
      def custom_message_rendered?
        out_of_bounds = AXES.flat_map do |axis|
          [
            (dimensions_for(axis, @max[axis] + 1) if @max[axis]),
            (dimensions_for(axis, @min[axis] - 1) if @min[axis] && @min[axis] > 1)
          ]
        end

        [ [ -1, -1 ], *out_of_bounds.compact ].any? { |width, height| with_dimensions(width, height) { renders_custom_message? } }
      end

      def with_dimensions(width, height, &block)
        Matchers.mock_metadata(io, { width: width, height: height }, &block)
      end

      # The probed value on its axis, and a value the validator accepts on the
      # other one.
      def dimensions_for(axis, value)
        AXES.map { |other| other == axis ? value : neutral_dimension(*axis_bounds(other)) }
      end

      # Bounds of the axis a probe does not test: the chained ones, else the
      # validator's own. A fixed fallback (1000px) fell outside e.g.
      # `height: { max: 300 }`, so `width_min(200)` failed on a validator that
      # also bounds the height.
      def axis_bounds(axis)
        return [ @min[axis], @max[axis] ] if @min[axis] || @max[axis]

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

      def last_included_dimension(range)
        range.end && range.exclude_end? ? range.end - 1 : range.end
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
    end
  end
end
