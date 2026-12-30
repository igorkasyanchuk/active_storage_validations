# frozen_string_literal: true

require "active_support/concern"

module ActiveStorageValidations
  module Matchers
    module ASVRspecable
      extend ActiveSupport::Concern

      # Qualifiers contributed by the shared option concerns, in this order.
      OPTION_DESCRIPTIONS = %i[
        allow_blank_description
        custom_message_description
        context_description
        except_on_description
        timeout_description
        precision_description
        spoofing_protection_description
      ].freeze

      # The chained qualifiers are part of the description, so RSpec one-liners
      # and shoulda-context test names tell two chains on one attribute apart.
      def description
        [ base_description, *chain_descriptions, *option_descriptions ].join(", ")
      end

      def failure_message
        [ "is expected to #{failure_description}", *failure_message_details ].join("\n")
      end

      def failure_message_when_negated
        failure_message.sub(/is expected to validate/, "is expected not to validate")
      end

      private

      def base_description
        raise NotImplementedError, "#{self.class} did not define #{__method__}"
      end

      def failure_description
        base_description
      end

      def chain_descriptions
        []
      end

      def option_descriptions
        OPTION_DESCRIPTIONS.filter_map { |method| send(method) if respond_to?(method, true) }
      end

      # Probes whose outcome is the expected one, or else recorded for the
      # failure message: a file the validator is expected to accept, or to
      # reject. The block tells whether the validator accepted it.
      def expect_accepted(probe)
        yield || add_failure_message_artefact(probe, passed: false)
      end

      def expect_rejected(probe)
        !yield || add_failure_message_artefact(probe, passed: true)
      end

      def add_failure_message_artefact(probe, passed:)
        @failure_message_artefacts << { probe: probe, passed: passed }
        false
      end

      def failure_message_details
        rejected, accepted = @failure_message_artefacts.partition { |artefact| !artefact[:passed] }
        return [] if rejected.empty? && accepted.empty?

        [
          "  but there seem to have issues with the matcher methods you used, since:",
          *describe_artefacts(rejected, "failed", "passed"),
          *describe_artefacts(accepted, "passed", "failed")
        ]
      end

      def describe_artefacts(artefacts, outcome, expected_outcome)
        return if artefacts.empty?

        [
          *artefacts.map { |artefact| "  validation #{outcome} when provided with #{artefact[:probe]}" },
          "  whereas it should have #{expected_outcome}"
        ]
      end
    end
  end
end
