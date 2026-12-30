# frozen_string_literal: true

require "active_support/concern"

module ActiveStorageValidations
  module Matchers
    # `#allowing` / `#rejecting`, for the validators given a list of values
    # (content types, aspect ratios). The matcher defines +list_label+ and
    # +value_allowed?+ / +value_rejected?+, and may normalize the values.
    module ASVListable
      extend ActiveSupport::Concern

      def allowing(*values)
        @allowed_values = normalize_values(values.flatten)
        self
      end

      def rejecting(*values)
        @rejected_values = normalize_values(values.flatten)
        self
      end

      private

      def initialize_subject(subject)
        super
        @values_not_allowed = @values_not_rejected = []
      end

      def normalize_values(values)
        values
      end

      def describe_values(values)
        values.to_sentence(locale: false)
      end

      def chain_descriptions
        [
          ("allowing #{describe_values(@allowed_values)}" if @allowed_values.present?),
          ("rejecting #{describe_values(@rejected_values)}" if @rejected_values.present?)
        ].compact
      end

      def probes_match?
        @values_not_allowed = Array(@allowed_values).reject { |value| value_allowed?(value) }
        return false if @values_not_allowed.any?

        @values_not_rejected = Array(@rejected_values).reject { |value| value_rejected?(value) }
        @values_not_rejected.empty?
      end

      def failure_message_details
        [
          *list_failure_message(@allowed_values, "allowed", @values_not_allowed, "rejected"),
          *list_failure_message(@rejected_values, "rejected", @values_not_rejected, "accepted")
        ]
      end

      def list_failure_message(values, expectation, unexpected_values, outcome)
        return if unexpected_values.blank?

        [
          "  the following #{list_label}#{"s" if values.many?} should be #{expectation}: :#{values.join(", :")}",
          "  but :#{unexpected_values.join(", :")} #{unexpected_values.one? ? "was" : "were"} #{outcome}"
        ]
      end
    end
  end
end
