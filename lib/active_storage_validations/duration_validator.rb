# frozen_string_literal: true

require "delegate"
require_relative "base_comparison_validator"

module ActiveStorageValidations
  class DurationValidator < BaseComparisonValidator
    include ASVAnalyzable
    include ASVAttachable

    ERROR_TYPES = %i[
      duration_not_less_than
      duration_not_less_than_or_equal_to
      duration_not_greater_than
      duration_not_greater_than_or_equal_to
      duration_not_between
      duration_not_equal_to
      media_metadata_missing
      attachment_missing
    ].freeze
    MEASURE = :duration
    METADATA_KEYS = %i[duration].freeze
    # Decimal places of a second durations are rounded to before they are
    # compared and shown. Analyzers measure milliseconds (3); `precision: 1`
    # compares tenths, so a 5.029s file passes `equal_to: 5.seconds`.
    DEFAULT_PRECISION = 3

    # Durations are rendered like ActiveSupport::Duration#inspect
    # ("1 minute and 30 seconds") but through the active_storage_validations.duration
    # I18n keys (units + sentence connectors) shipped in every bundled locale.
    # The English wording is the fallback for locales the gem does not ship.
    DURATION_UNITS = ActiveSupport::Duration::PARTS
    DEFAULT_DURATION_CONNECTORS = {
      words_connector: ", ",
      two_words_connector: " and ",
      last_word_connector: ", and "
    }.freeze

    def check_validity!
      super
      ensure_precision_validity
    end

    def validate_each(record, attribute, _value)
      return if no_attachments_to_validate?(record, attribute)

      validate_files_from_metadata(record, attribute, METADATA_KEYS, set_flat_options(record))
    end

    private

    def validate_file(record, attribute, attachable, metadata, flat_options)
      # to_f, not to_i: durations are floats, and truncating would treat any
      # file shorter than a second as unanalyzable.
      duration = metadata[:duration].to_f
      return add_media_metadata_missing_error(record, attribute, attachable, flat_options) if duration <= 0

      validate_value(record, attribute, attachable, duration.round(precision), flat_options)
    end

    def precision
      options.fetch(:precision, DEFAULT_PRECISION)
    end

    def ensure_precision_validity
      return unless options.key?(:precision)
      return if options[:precision].is_a?(Integer) && options[:precision].between?(0, DEFAULT_PRECISION)

      raise ArgumentError, "You must pass an Integer from 0 to #{DEFAULT_PRECISION} to :precision (decimal places of a second, got #{options[:precision].inspect})"
    end

    # One unit of the precision (1ms by default). `end - 1` on a Duration is
    # 1 second.
    def exclusive_range_step
      (10.0**-precision).seconds
    end

    def format_bound_value(value)
      return nil unless value

      # The precision of the comparison (milliseconds by default). Rounding to
      # tenths while comparing milliseconds read "must be less than or equal
      # to 5 seconds (current duration is 5 seconds)" for a 5.029s file.
      duration_in_words(ActiveSupport::Duration.build(value.to_f.round(precision)))
    end

    def duration_in_words(duration)
      parts = duration.parts.presence || { seconds: duration.value.to_i }

      words = parts.sort_by { |unit, _count| DURATION_UNITS.index(unit) }.map do |unit, count|
        count = whole_or_milliseconds(count)
        count = LocalizedCount.new(count) unless count.is_a?(Integer)
        I18n.t("active_storage_validations.duration.#{unit}", count: count, default: default_unit_translation(unit))
      end

      words.to_sentence(locale: false, **duration_connectors)
    end

    # Duration#parts leaves float noise in the seconds (61.234 is 1 minute and
    # 1.2339999999999236 seconds) and keeps whole floats (5.0).
    def whole_or_milliseconds(count)
      return count if count.is_a?(Integer)

      rounded = count.to_f.round(3)
      rounded == rounded.to_i ? rounded.to_i : rounded
    end

    # A decimal count (1.5 seconds) must still pick the plural form as a
    # number, but its text follows the locale's decimal separator ("1,5" in
    # French), like number_to_human_size does for sizes. I18n interpolates
    # %{count} with #to_s.
    class LocalizedCount < SimpleDelegator
      def to_s
        ActiveSupport::NumberHelper.number_to_delimited(__getobj__)
      end

      # Plural rules (rails-i18n) may check `count.is_a?(Numeric)`.
      def is_a?(klass)
        super || __getobj__.is_a?(klass)
      end
      alias_method :kind_of?, :is_a?
    end
    private_constant :LocalizedCount

    def default_unit_translation(unit)
      { one: "%{count} #{unit.to_s.singularize}", other: "%{count} #{unit}" }
    end

    def duration_connectors
      I18n.t("active_storage_validations.duration.connectors", default: DEFAULT_DURATION_CONNECTORS)
    end
  end
end
