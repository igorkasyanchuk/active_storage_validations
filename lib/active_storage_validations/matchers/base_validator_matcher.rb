# frozen_string_literal: true

require_relative "shared/asv_attachable"
require_relative "shared/asv_contextable"
require_relative "shared/asv_messageable"
require_relative "shared/asv_rspecable"
require_relative "shared/asv_validatable"

module ActiveStorageValidations
  module Matchers
    # What every matcher shares: the subject, the options any validator accepts
    # (`#on`, `#except_on`, `#with_message`) and the checks run before the
    # probes. A concrete matcher declares:
    #
    # * +base_description+, and +failure_description+ when the wording differs
    # * +probes_match?+, the probes themselves (see ASVValidatable#accepts?)
    # * +custom_message_rendered?+, probes whose errors render the message
    # * optionally +chain_descriptions+, for its own chained methods
    #
    # Options only some validators accept (`#allow_blank`, `#timeout`, …) are
    # concerns included by the matchers that support them.
    class BaseValidatorMatcher
      include ASVAttachable
      include ASVContextable
      include ASVMessageable
      include ASVRspecable
      include ASVValidatable

      # Checks contributed by the option concerns, in this order.
      OPTION_CHECKS = %i[
        is_context_valid?
        is_except_on_valid?
        is_allowing_blank?
        is_timeout_valid?
        is_precision_valid?
        is_spoofing_protection_valid?
        is_custom_message_valid?
      ].freeze

      def initialize(attribute_name)
        @attribute_name = attribute_name
        @failure_message_artefacts = []
      end

      def matches?(subject)
        initialize_subject(subject)

        is_a_valid_active_storage_attribute? &&
          has_validator? &&
          OPTION_CHECKS.all? { |check| !respond_to?(check, true) || send(check) } &&
          probes_match?
      end

      private

      def is_a_valid_active_storage_attribute?
        @subject.respond_to?(@attribute_name) &&
          @subject.public_send(@attribute_name).respond_to?(:attach) &&
          @subject.public_send(@attribute_name).respond_to?(:detach)
      end

      def probes_match?
        raise NotImplementedError, "#{self.class} did not define #{__method__}"
      end
    end
  end
end
