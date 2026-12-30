# frozen_string_literal: true

module ActiveStorageValidations
  # ActiveStorageValidations::ASVShortCircuitable
  #
  # A file refused by a cheap validator (size, limit, content type…) is not
  # downloaded and analyzed by the costlier ones. See
  # ActiveStorageValidations.short_circuit.
  #
  # A file is skipped only when a cheaper validator has added an error on it:
  # whether that validator applies (+if:+, +on:+, …) is Rails' decision, never
  # guessed here. ValidationOrder makes the cheap ones run first.
  module ASVShortCircuitable
    # Reads the blob's columns only.
    COLUMNS_COST = 0
    # Reads the first bytes of the file (spoofing protection).
    SNIFFING_COST = 1
    # Reads and decodes the file.
    ANALYSIS_COST = 2

    # Set on the errors of the validators. A nil +blob+ refuses every file of
    # the attribute (limit, total size).
    Refusal = Struct.new(:cost, :blob)
    REFUSAL = :@active_storage_validations_refusal
    SUSPENDED_KEY = :active_storage_validations_short_circuit_suspended

    # Every validator runs on every file in the block. The matchers probe one
    # validator with a file that the others may refuse.
    def self.suspend
      previous = ActiveSupport::IsolatedExecutionState[SUSPENDED_KEY]
      ActiveSupport::IsolatedExecutionState[SUSPENDED_KEY] = true
      yield
    ensure
      ActiveSupport::IsolatedExecutionState[SUSPENDED_KEY] = previous
    end

    def validation_cost
      is_a?(ASVAnalyzable) ? ANALYSIS_COST : COLUMNS_COST
    end

    private

    def refuse(error, blob = nil)
      error&.instance_variable_set(REFUSAL, Refusal.new(validation_cost, blob))
    end

    def already_refused?(record, attribute, blob)
      return false if record.errors.empty?
      return false if !ActiveStorageValidations.short_circuit || ActiveSupport::IsolatedExecutionState[SUSPENDED_KEY]

      record.errors.objects.any? do |error|
        refusal = error.instance_variable_get(REFUSAL)
        refusal && error.attribute == attribute.to_sym && refusal.cost < validation_cost &&
          (refusal.blob.nil? || refusal.blob == blob)
      end
    end

    # Extends ActiveRecord::Base. Rails runs validations in their declaration
    # order: the costlier validators declared before a cheaper one on the same
    # attribute are declared again after it, with the same options. Only public
    # Rails methods are used (+validate+, +skip_callback+), so conditions and
    # contexts stay Rails' business.
    module ValidationOrder
      Declaration = Struct.new(:validator, :options) do
        def cost = validator.validation_cost
        def prepended? = options[:prepend].present?
        def shares_attribute_with?(other) = validator.attributes.intersect?(other.validator.attributes)
      end

      # Every validation goes through here: +validates+ and +validates_with+
      # call it once per validator.
      def validate(*args, &block)
        super.tap do
          options = args.last.is_a?(Hash) ? args.last : {}

          args.grep(ASVShortCircuitable) do |validator|
            declaration = Declaration.new(validator, options.dup)
            asv_track_declaration(declaration)

            asv_misplaced_declarations(declaration).each do |misplaced|
              next unless asv_withdraw_declaration(misplaced)

              super(misplaced.validator, misplaced.options)
              asv_track_declaration(misplaced)
            end
          end
        end
      end

      # A validator the application skips, always or under a condition, is not
      # ours to declare again.
      def skip_callback(name, *filters, &block)
        if name.to_sym == :validate
          asv_update_declarations { |declarations| declarations.reject! { |declaration| filters.include?(declaration.validator) } }
        end
        super
      end

      private

      # The gem's validators, in the order Rails runs them.
      def asv_declarations
        @asv_declarations ||= superclass.respond_to?(:asv_declarations, true) ? superclass.send(:asv_declarations).dup : []
      end

      def asv_track_declaration(declaration)
        asv_update_declarations do |declarations|
          declaration.prepended? ? declarations.unshift(declaration) : declarations.push(declaration)
        end
      end

      # Like Rails' callbacks, a change applies to the loaded subclasses too. Each
      # class first gets its own list, before the one it copies changes.
      def asv_update_declarations(&block)
        [ self, *descendants ].map { |klass| klass.send(:asv_declarations) }.each(&block)
      end

      # In the order to declare them again. +prepend: true+ validators are
      # sorted among themselves, and stay before the others.
      #
      # Declaring again on a class that has subclasses would also bring back a
      # validator that one of them removed: its order is left as it is, which
      # only costs an analysis.
      def asv_misplaced_declarations(declaration)
        return [] if !ActiveStorageValidations.short_circuit || subclasses.any?

        related = asv_related_declarations(declaration)
        if declaration.prepended?
          related.select { |other| other.cost < declaration.cost }.sort_by.with_index { |other, index| [ other.cost, index ] }.reverse
        else
          related.select { |other| other.cost > declaration.cost }.sort_by.with_index { |other, index| [ other.cost, index ] }
        end
      end

      # Validators linked by their attributes, directly or not (`validates :a,
      # :b` links those of :a and :b), so that they stay sorted by cost.
      def asv_related_declarations(declaration)
        candidates = asv_declarations.select { |other| other.prepended? == declaration.prepended? }
        related = [ declaration ]
        related.each { |known| related.concat(candidates.select { |other| other.shares_attribute_with?(known) } - related) }

        candidates & related
      end

      # False when the application already removed the validator.
      def asv_withdraw_declaration(declaration)
        skip_callback(:validate, declaration.validator)
        true
      rescue ArgumentError
        false
      end
    end
  end
end
