# frozen_string_literal: true

require "active_support/concern"

module ActiveStorageValidations
  module Matchers
    module ASVValidatable
      extend ActiveSupport::Concern

      # A context Rails never uses, for probes whose default context (:create /
      # :update) is listed in the validator :except_on option.
      PROBE_CONTEXT = :active_storage_validations_matcher_probe

      included do
        prepend SubjectRestoration
      end

      # Puts the caller's record back as it was, whatever the probes did or
      # raised.
      module SubjectRestoration
        def matches?(subject)
          super
        ensure
          restore_subject
        end
      end

      # Matchers read the errors of each probe, but a `strict: true` validator
      # (on this attribute or any other) raises ActiveModel::StrictValidationFailed
      # instead of adding its error. During a probe, strict errors are added as
      # plain ones; validations outside the matcher still raise.
      module NonStrictProbeErrors
        KEY = :active_storage_validations_non_strict_probe

        def add(attribute, type = :invalid, **options)
          options = options.except(:strict) if ActiveSupport::IsolatedExecutionState[KEY]
          super
        end
      end

      private

      # Probes assign, validate and unassign files over and over on the record
      # the caller passed: its persistence state, id and loaded associations are
      # what the validator's `if:` conditions and Procs read (a `dup` is a new
      # record with an empty association cache). Files are assigned through the
      # attribute writer, which never saves (unlike `attach` on a persisted
      # record), and the record's own pending attachment change and errors are
      # restored once the matcher is done.
      def initialize_subject(subject)
        @subject = subject.is_a?(Class) ? subject.new : subject
        @subject_snapshot = snapshot_subject unless subject.is_a?(Class)
        @default_context = @subject.new_record? ? :create : :update
        @failure_message_artefacts = []
      end

      def snapshot_subject
        changes = @subject.attachment_changes
        {
          change_present: changes.key?(@attribute_name.to_s),
          change: changes[@attribute_name.to_s],
          errors: @subject.errors.dup
        }
      end

      def restore_subject
        return unless @subject_snapshot

        changes = @subject.attachment_changes
        if @subject_snapshot[:change_present]
          changes[@attribute_name.to_s] = @subject_snapshot[:change]
        else
          changes.delete(@attribute_name.to_s)
        end
        @subject.errors.copy!(@subject_snapshot[:errors])
        @subject_snapshot = nil
      end

      # Whether the validator accepts +files+ (`[]` for no file).
      def accepts?(files = [ dummy_file ])
        validate_with(files)
        validator_errors.none?
      end

      # Whether validating +files+ renders the `#with_message` message.
      def renders_custom_message?(files = [ dummy_file ])
        validate_with(files)
        has_an_error_message_which_is_custom_message?
      end

      def validate_with(files)
        assign_files(files)
        validate
        assign_files([])
      end

      def validate
        ActiveModel::Errors.prepend(NonStrictProbeErrors) unless ActiveModel::Errors.include?(NonStrictProbeErrors)
        previous = ActiveSupport::IsolatedExecutionState[NonStrictProbeErrors::KEY]
        ActiveSupport::IsolatedExecutionState[NonStrictProbeErrors::KEY] = true
        ASVShortCircuitable.suspend { @subject.validate(validation_context) }
      ensure
        ActiveSupport::IsolatedExecutionState[NonStrictProbeErrors::KEY] = previous
      end

      # Without #on, validate in the record default context, unless the
      # validator skips it (e.g. `except_on: :create`): no probe would ever run
      # the validator then.
      def validation_context
        return @context if @context
        return PROBE_CONTEXT if validator_contexts(:except_on).include?(@default_context.to_s)

        @default_context
      end

      def has_validator?
        attribute_validators.any?
      end

      def validator_errors
        @subject.errors.objects.select do |error|
          error.attribute == @attribute_name.to_sym && error.options[:validator_type] == validator_class.to_sym
        end
      end

      def validator_class
        self.class.name.gsub(/::Matchers|Matcher/, "").constantize
      end

      def attribute_validator
        attribute_validators.first
      end

      def attribute_validators
        @subject.class.validators_on(@attribute_name).select do |validator|
          validator.class == validator_class
        end
      end
    end
  end
end
