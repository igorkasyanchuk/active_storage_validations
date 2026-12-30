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

    def check_validity!
      ensure_at_least_one_validator_option
      ensure_dimension_in_option_validity
      ensure_min_max_option_validity
      ensure_sizes_not_combined_with_dimension
    end

    def validate_each(record, attribute, _value)
      return if no_attachments_to_validate?(record, attribute)

      validate_changed_files_from_metadata(record, attribute, METADATA_KEYS, process_options(record))
    end

    private

    def ensure_at_least_one_validator_option
      unless AVAILABLE_CHECKS.any? { |argument| options.key?(argument) }
        raise ArgumentError, "You must pass either :width, :height, :min or :max to the validator"
      end
    end

    def ensure_dimension_in_option_validity
      %i[width height].each do |dimension|
        if options[dimension]&.is_a?(Hash) && options[dimension][:in].present?
          raise ArgumentError, "{ #{dimension}: { in: value } } value must be a Range (min..max)" if !options[dimension][:in].is_a?(Range) && !options[dimension][:in].is_a?(Proc)
        end
      end
    end

    def ensure_min_max_option_validity
      %i[min max].each do |bound|
        next if options[bound].nil? || options[bound].is_a?(Proc)

        ensure_size_validity(bound, options[bound])
      end
    end

    # `min: { width: 800, height: 600 }`, both sides required, or the deprecated
    # Range (`min: 800..600`), which reads as "between 800 and 600".
    # A side returned by a Proc may be nil: no bound.
    def ensure_size_validity(bound, value, from_proc: false)
      return deprecate_range(bound, value) if value.is_a?(Range)
      return if value.is_a?(Hash) && value.size == 2 && value.key?(:width) && value.key?(:height) &&
        value.values.all? { |side| side.is_a?(Numeric) || side.is_a?(Proc) || (side.nil? && from_proc) }

      raise ArgumentError, "{ #{bound}: value } value must be a Hash with :width and :height, Integers or Procs (e.g. #{bound}: { width: 800, height: 600 }), got #{value.inspect}"
    end

    # The bounds of :min / :max overwrite the :width / :height ones. The
    # deprecated Range form keeps loading with both, as in 4.1.
    def ensure_sizes_not_combined_with_dimension
      return unless %i[min max].any? { |bound| options[bound].is_a?(Hash) }
      return unless %i[width height].any? { |dimension| options.key?(dimension) }

      raise ArgumentError, "{ min: } / { max: } cannot be combined with :width / :height (use width: { min:, max: } and height: { min:, max: } instead)"
    end

    def deprecate_range(bound, range)
      ActiveStorageValidations.deprecator.warn(
        "The Range form of the dimension :#{bound} option (#{attributes.map(&:inspect).join(", ")}) is deprecated and will be removed in active_storage_validations 5.0. " \
        "Use #{bound}: { width: #{range.begin.inspect}, height: #{range.end.inspect} } instead."
      )
    end

    def is_valid?(record, attribute, file, metadata, flat_options)
      errors_options = initialize_error_options(options, file)

      return add_media_metadata_missing_error(record, attribute, file, errors_options) unless valid_metadata?(metadata)

      if min_max_validation?(flat_options)
        validate_min_max(record, attribute, metadata, flat_options, errors_options)
      else
        validate_width_height(record, attribute, metadata, flat_options, errors_options)
      end
    end

    def valid_metadata?(metadata)
      metadata[:width].to_i > 0 && metadata[:height].to_i > 0
    end

    def min_max_validation?(flat_options)
      bound_present?(flat_options, :min) || bound_present?(flat_options, :max)
    end

    # { min: { width:, height: }, max: { … } } options: one error per violated bound,
    # reported on both dimensions (:width / :height) at once.
    def validate_min_max(record, attribute, metadata, flat_options, errors_options)
      %i[min max].map { |bound| validate_bound(bound, record, attribute, metadata, flat_options, errors_options) }.all?
    end

    def validate_bound(bound, record, attribute, metadata, flat_options, errors_options)
      return true unless invalid_bound?(bound, flat_options, metadata)

      add_error(record, attribute, :"dimension_#{bound}_not_included_in",
        **errors_options, width: flat_options[:width][bound], height: flat_options[:height][bound])
      false
    end

    def invalid_bound?(bound, flat_options, metadata)
      return false unless bound_present?(flat_options, bound)

      %i[width height].any? { |dimension| invalid_dimension_bound?(bound, dimension, flat_options, metadata) }
    end

    # { width: { min:, max: } } options: the error names the dimension and
    # carries the violated bound as :length.
    def validate_dimension_min_max(record, attribute, dimension, metadata, flat_options, errors_options)
      %i[min max].each do |bound|
        validate_dimension_bound(bound, record, attribute, dimension, metadata, flat_options, errors_options)
      end
    end

    def validate_dimension_bound(bound, record, attribute, dimension, metadata, flat_options, errors_options)
      return true unless invalid_dimension_bound?(bound, dimension, flat_options, metadata)

      error_type = bound == :min ? :not_greater_than_or_equal_to : :not_less_than_or_equal_to
      add_error(record, attribute, :"dimension_#{dimension}_#{error_type}", **errors_options, length: flat_options[dimension][bound])
      false
    end

    def invalid_dimension_bound?(bound, dimension, flat_options, metadata)
      limit = dimension_limit(flat_options, dimension, bound)
      return false if limit.nil?

      bound == :min ? metadata[dimension] < limit : metadata[dimension] > limit
    end

    # Integer 0 is a real bound (`width: { max: 0 }`). Truthiness would skip it.
    def dimension_limit(flat_options, dimension, bound)
      limits = flat_options[dimension]
      return unless limits.is_a?(Hash) && bound_present?(limits, bound)

      limits[bound]
    end

    def validate_width_height(record, attribute, metadata, flat_options, errors_options)
      %i[width height].each do |dimension|
        next unless bound_present?(flat_options, dimension)

        if flat_options[dimension].is_a?(Hash)
          validate_range(record, attribute, dimension, metadata, flat_options, errors_options)
        else
          validate_exact(record, attribute, dimension, metadata, flat_options, errors_options)
        end
      end
    end

    def validate_range(record, attribute, dimension, metadata, flat_options, errors_options)
      if in_option_used?(flat_options, dimension)
        return false unless validate_in(record, attribute, dimension, metadata, flat_options, errors_options)
      else
        return false unless validate_dimension_min_max(record, attribute, dimension, metadata, flat_options, errors_options)
      end

      true
    end

    def validate_in(record, attribute, dimension, metadata, flat_options, errors_options)
      if outside_range?(metadata[dimension], flat_options[dimension])
        add_range_error(record, attribute, dimension, flat_options, errors_options)
        false
      else
        true
      end
    end

    def in_option_used?(flat_options, dimension)
      bound_present?(flat_options[dimension], :in)
    end

    def outside_range?(value, options)
      value < options[:min] || value > options[:max]
    end

    def add_range_error(record, attribute, dimension, flat_options, errors_options)
      add_error(record, attribute, :"dimension_#{dimension}_not_included_in",
        **errors_options, min: flat_options[dimension][:min], max: flat_options[dimension][:max])
    end

    def validate_exact(record, attribute, dimension, metadata, flat_options, errors_options)
      if metadata[dimension] != flat_options[dimension]
        add_error(record, attribute, :"dimension_#{dimension}_not_equal_to", **errors_options, length: flat_options[dimension])
        false
      else
        true
      end
    end

    def process_options(record)
      flat_options = set_flat_options(record)

      %i[width height].each do |dimension|
        if flat_options[dimension].is_a?(Hash)
          # A width / height Proc returns the caller's own Hash (maybe a frozen
          # constant): copy it before adding the flattened :min / :max bounds.
          flat_options[dimension] = flat_options[dimension].dup
          if bound_present?(flat_options[dimension], :in)
            range = flat_options[dimension][:in]
            flat_options[dimension][:min], flat_options[dimension][:max] = range.min, range.max
          end
        end
      end

      %i[min max].each do |bound|
        if bound_present?(flat_options, bound)
          size = flat_options[bound]
          # Static options are checked at boot, a Proc's result is not.
          ensure_size_validity(bound, size, from_proc: true) if options[bound].is_a?(Proc)
          width, height = size.is_a?(Range) ? [ size.first, size.last ] : size.values_at(:width, :height)
          flat_options[:width] ||= {}
          flat_options[:height] ||= {}
          flat_options[:width][bound] = width
          flat_options[:height][bound] = height
        end
      end

      flat_options
    end
  end
end
