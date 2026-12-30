# frozen_string_literal: true

require "active_support/concern"

module ActiveStorageValidations
  module Matchers
    # `#on` and `#except_on`: the contexts the validator is declared with.
    module ASVContextable
      extend ActiveSupport::Concern

      def on(context)
        @context = context
        self
      end

      def except_on(context)
        @except_on = context
        self
      end

      private

      def context_description
        "on #{@context.inspect}" if @context
      end

      def except_on_description
        "except on #{@except_on.inspect}" if @except_on
      end

      def is_context_valid?
        declared_with_context?(:on, @context)
      end

      def is_except_on_valid?
        declared_with_context?(:except_on, @except_on)
      end

      def declared_with_context?(option, context)
        unless context
          return true unless attribute_validators.all? { |validator| validator.options[option] }

          raise ArgumentError, "This validator matcher needs the ##{option} option to work since its validator has one"
        end

        unless context.is_a?(Symbol) || context.is_a?(Array)
          raise ArgumentError, "This validator matcher option only allows a symbol or an array"
        end

        declared = validator_contexts(option)
        expected = Array(context).map(&:to_s)
        # Each expected context is declared by a validator, or an Array covers
        # all the declared ones.
        return true if (expected - declared).empty? || (context.is_a?(Array) && (declared - expected).empty?)

        raise ArgumentError, "One of the provided contexts to the ##{option} method is not found in any of the listed contexts for this attribute"
      end

      def validator_contexts(option)
        attribute_validators.flat_map { |validator| Array(validator.options[option]) }.map(&:to_s)
      end
    end
  end
end
