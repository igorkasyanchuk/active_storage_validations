# frozen_string_literal: true

require_relative "shared/asv_active_storageable"
require_relative "shared/asv_analyzable"
require_relative "shared/asv_attachable"
require_relative "shared/asv_errorable"
require_relative "shared/asv_optionable"
require_relative "shared/asv_symbolizable"

module ActiveStorageValidations
  class DimensionValidator < ActiveModel::EachValidator # :nodoc
    include ASVActiveStorageable
    include ASVAnalyzable
    include ASVAttachable
    include ASVErrorable
    include ASVOptionable
    include ASVSymbolizable

    AVAILABLE_CHECKS = %i[width height min max].freeze
    ERROR_TYPES = %i[
      dimension_min_not_included_in
      dimension_max_not_included_in
      dimension_width_not_included_in
      dimension_height_not_included_in
      dimension_width_not_greater_than_or_equal_to
      dimension_height_not_greater_than_or_equal_to
      dimension_width_not_less_than_or_equal_to
      dimension_height_not_less_than_or_equal_to
      dimension_width_not_equal_to
      dimension_height_not_equal_to
      media_metadata_missing
      attachment_missing
    ].freeze
    METADATA_KEYS = %i[width height].freeze
    DIMENSION_HASH_KEYS = %i[min max in].freeze

    def check_validity!
      ensure_at_least_one_validator_option
      ensure_options_validity(options)
      ensure_min_max_not_combined_with_dimension
    end

    def validate_each(record, attribute, _value)
      return if no_attachments_to_validate?(record, attribute)

      validate_files_from_metadata(record, attribute, METADATA_KEYS, process_options(record))
    end

    private

    def ensure_at_least_one_validator_option
      unless AVAILABLE_CHECKS.any? { |argument| options.key?(argument) }
        raise ArgumentError, "You must pass either :width, :height, :min or :max to the validator"
      end
    end

    # Static options are checked at boot. Procs escape check_validity!, so what
    # they return is checked the same way when they are evaluated. A Proc
    # returning nil sets no bound.
    def ensure_options_validity(options, from_proc: false)
      ensure_dimension_option_validity(options, from_proc)
      ensure_dimension_in_option_validity(options, from_proc)
      ensure_min_max_option_validity(options, from_proc)
    end

    def proc_options?(value = options.slice(*AVAILABLE_CHECKS))
      case value
      when Proc then true
      when Hash then value.values.any? { |nested| proc_options?(nested) }
      else false
      end
    end

    # A misspelled or empty width / height Hash (`{ minimum: 1000 }`, `{}`) would
    # validate nothing, and a bare Range (`width: 100..200`) be compared as an
    # exact width.
    def ensure_dimension_option_validity(options, from_proc)
      %i[width height].each do |dimension|
        next unless options.key?(dimension)

        value = options[dimension]
        next if pixels?(value, from_proc)

        unless value.is_a?(Hash)
          raise ArgumentError, "{ #{dimension}: value } value must be an Integer, a Proc or a Hash with :min, :max or :in (e.g. #{dimension}: { in: 100..200 })#{proc_result_message(value, from_proc)}"
        end

        ensure_dimension_hash_validity(dimension, value, from_proc)
      end
    end

    def proc_result_message(value, from_proc)
      " (got #{value.inspect} from a Proc)" if from_proc
    end

    def ensure_dimension_hash_validity(dimension, value, from_proc = false)
      if value.empty? || (hash_option_keys(value) - DIMENSION_HASH_KEYS).any?
        raise ArgumentError, "{ #{dimension}: { … } } only accepts :min, :max and :in (got #{value.keys.inspect})"
      end

      if value.key?(:in) && (value.key?(:min) || value.key?(:max))
        raise ArgumentError, "{ #{dimension}: { in: } } cannot be combined with :min / :max"
      end

      %i[min max].each do |bound|
        next if !value.key?(bound) || pixels?(value[bound], from_proc)

        raise ArgumentError, "{ #{dimension}: { #{bound}: value } } value must be an Integer or a Proc#{proc_result_message(value[bound], from_proc)}"
      end
    end

    # A HashWithIndifferentAccess stores String keys but answers [:min]; a plain
    # Hash with String keys does not, so it must keep raising.
    def hash_option_keys(value)
      value.is_a?(ActiveSupport::HashWithIndifferentAccess) ? value.keys.map(&:to_sym) : value.keys
    end

    def pixels?(value, from_proc)
      value.is_a?(Numeric) || value.is_a?(Proc) || (value.nil? && from_proc)
    end

    def ensure_dimension_in_option_validity(options, from_proc)
      %i[width height].each do |dimension|
        next unless options[dimension].is_a?(Hash) && options[dimension].key?(:in)

        in_option = options[dimension][:in]
        next if in_option.nil? && from_proc

        unless numeric_range?(in_option) || in_option.is_a?(Proc)
          raise ArgumentError, "{ #{dimension}: { in: value } } value must be a Range (min..max)#{proc_result_message(in_option, from_proc)}"
        end

        # A Proc may return a one-sided range, as for comparison validators.
        next if from_proc || in_option.is_a?(Proc) || (in_option.begin && in_option.end)

        raise ArgumentError, "{ #{dimension}: { in: } } value must be a Range with both bounds (use #{dimension}: { min: } or #{dimension}: { max: } for a single bound)"
      end
    end

    # `min: { width: 800, height: 600 }`: a size, both sides required. A Range
    # (`min: 800..600`) was the 4.x form.
    def ensure_min_max_option_validity(options, from_proc)
      %i[min max].each do |bound|
        next unless options.key?(bound)

        value = options[bound]
        next if value.is_a?(Proc) || (value.nil? && from_proc)

        if value.is_a?(Range) && value.begin && value.end
          raise ArgumentError, "The Range form of the dimension :#{bound} option (#{attributes.map(&:inspect).join(", ")}) was removed in active_storage_validations 5.0. " \
            "Use #{bound}: { width: #{value.begin}, height: #{value.end} } instead."
        end

        next if value.is_a?(Hash) && value.size == 2 && (METADATA_KEYS - hash_option_keys(value)).empty? && value.values.all? { |side| pixels?(side, from_proc) }

        raise ArgumentError, "{ #{bound}: value } value must be a Hash with :width and :height, Integers or Procs (e.g. #{bound}: { width: 800, height: 600 })#{proc_result_message(value, from_proc)}"
      end
    end

    # One rule on the whole image, or one on each dimension. 4.x silently dropped
    # a bound when a validator had both.
    def ensure_min_max_not_combined_with_dimension
      return unless %i[min max].any? { |bound| options.key?(bound) }
      return unless %i[width height].any? { |dimension| options.key?(dimension) }

      raise ArgumentError, "{ min: } / { max: } cannot be combined with :width / :height (use width: { min:, max: } and height: { min:, max: } instead)"
    end

    # Pixel bounds only: a String range (`"100".."200"`) compared nothing.
    def numeric_range?(value)
      value.is_a?(Range) && [ value.begin, value.end ].compact.all?(Numeric)
    end

    def validate_file(record, attribute, file, metadata, flat_options)
      return add_media_metadata_missing_error(record, attribute, file) unless valid_metadata?(metadata)

      errors_options = initialize_error_options(options, file)
      validate_sizes(record, attribute, metadata, flat_options, errors_options)
      validate_dimensions(record, attribute, metadata, flat_options, errors_options)
    end

    def valid_metadata?(metadata)
      metadata[:width].to_i > 0 && metadata[:height].to_i > 0
    end

    # { min: { width:, height: } } options: one error for the image, whichever
    # side breaks the bound. It carries both sides as :width / :height.
    def validate_sizes(record, attribute, metadata, flat_options, errors_options)
      %i[min max].each do |bound|
        next unless bound_present?(flat_options, bound)

        size = flat_options[bound]
        next if %i[width height].none? { |dimension| out_of_bound?(bound, metadata[dimension], size[dimension]) }

        add_error(record, attribute, :"dimension_#{bound}_not_included_in", **errors_options, width: size[:width], height: size[:height])
      end
    end

    def validate_dimensions(record, attribute, metadata, flat_options, errors_options)
      %i[width height].each do |dimension|
        next unless bound_present?(flat_options, dimension)

        option = flat_options[dimension]
        if !option.is_a?(Hash)
          validate_exact(record, attribute, dimension, metadata[dimension], option, errors_options)
        elsif bound_present?(option, :in)
          validate_in(record, attribute, dimension, metadata[dimension], option[:in], errors_options)
        else
          validate_min_max(record, attribute, dimension, metadata[dimension], option, errors_options)
        end
      end
    end

    def validate_exact(record, attribute, dimension, value, expected, errors_options)
      return if value == expected

      add_error(record, attribute, :"dimension_#{dimension}_not_equal_to", **errors_options, length: expected)
    end

    # A Proc may return a one-sided range: Range#min / #max would raise.
    def validate_in(record, attribute, dimension, value, range, errors_options)
      return if range.include?(value)

      add_error(record, attribute, :"dimension_#{dimension}_not_included_in",
        **errors_options, min: range.begin, max: last_included_range_end(range))
    end

    # { width: { min:, max: } } options: the error names the dimension and
    # carries the violated bound as :length.
    def validate_min_max(record, attribute, dimension, value, bounds, errors_options)
      { min: :not_greater_than_or_equal_to, max: :not_less_than_or_equal_to }.each do |bound, error_type|
        next unless out_of_bound?(bound, value, bounds[bound])

        add_error(record, attribute, :"dimension_#{dimension}_#{error_type}", **errors_options, length: bounds[bound])
      end
    end

    # Integer 0 is a real bound (`width: { max: 0 }`). Truthiness would skip it.
    def out_of_bound?(bound, value, limit)
      return false if limit.nil?

      bound == :min ? value < limit : value > limit
    end

    # `%{width}` / `%{height}` / `%{min}` / `%{max}` are also the values of
    # some dimension errors: blank them in a custom message, like any other
    # value an error does not carry.
    def raw_option_placeholders
      CONFIGURATION_OPTIONS
    end

    def process_options(record)
      set_flat_options(record).tap do |flat_options|
        ensure_options_validity(flat_options, from_proc: true) if proc_options?
      end
    end
  end
end
