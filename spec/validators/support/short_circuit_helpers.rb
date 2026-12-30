# frozen_string_literal: true

# Models and measures of the short-circuit specs.
module ShortCircuitHelpers
  # Available in the examples, to build them, and in the validations of the models.
  module Options
    def too_big = { less_than: 10.bytes }
    def small_enough = { less_than: 10.megabytes }
    def too_narrow = { width: { min: 9_999 } }
    def spoofing_protected = { with: :png, spoofing_protection: true }

    def size_error = :file_size_not_less_than
    def dimension_error = :dimension_width_not_greater_than_or_equal_to
  end

  # Random validations, the same for a given seed.
  class RandomModel
    include Options

    READS_ERRORS = -> { errors.empty? }

    # How a file is attached, and the content type the client declares. Not for a
    # signed id: see the direct uploads of short_circuit_spec.rb.
    ATTACHABLES = %i[hash uploaded_file blob signed_id].freeze
    CONTENT_TYPES = [ nil, nil, "image/png", "application/pdf", "application/octet-stream" ].freeze

    attr_reader :declarations, :files, :title, :context

    def initialize(seed)
      @random = Random.new(seed)
      @declarations = Array.new(@random.rand(2..6)) { declaration }
      @files = %i[image_150x150_file image_500x500_file file_7ko pdf_150x150_file].sample(@random.rand(1..3), random: @random)
        .map { |name| [ name, pick(ATTACHABLES), pick(CONTENT_TYPES) ] }
        .map { |name, kind, type| [ name, kind, (type unless kind == :signed_id) ] }
      @title = pick(%w[a b])
      @context = pick([ nil, :publish ])
    end

    def reads_errors?
      declarations.any? { |_, options| options[:if].equal?(READS_ERRORS) }
    end

    private

    def pick(list) = list.sample(random: @random)

    def declaration
      name, options = pick((@random.rand < 0.5 ? cheap : costly).to_a)
      [ name, pick(options).merge(pick(conditions)) ]
    end

    def cheap
      {
        size: [ too_big, small_enough ], content_type: [ { with: :png }, { with: :pdf } ],
        limit: [ { max: 1 }, { max: 5 }, { min: 4 } ], total_size: [ too_big, small_enough ]
      }
    end

    def costly
      {
        dimension: [ too_narrow, { width: { min: 100 } } ], aspect_ratio: [ { with: :square }, { with: :landscape } ],
        processable_file: [ { with: true } ], content_type: [ spoofing_protected ]
      }
    end

    def conditions
      list = [
        {}, {}, { if: -> { title == "a" } }, { unless: -> { title == "a" } }, { on: :create }, { on: :publish },
        { if: READS_ERRORS }, { prepend: true }, { allow_blank: true }
      ]
      list << { except_on: :publish } if ActiveModel.version >= Gem::Version.new("8.0")
      list
    end
  end

  READS = [ /\Aservice_(streaming_)?download(_chunk)?\.active_storage\z/, "analyze.active_storage_validations" ].freeze

  # A model with the given validations, on a has_one_attached :file, another one
  # :other, and a has_many_attached :files.
  def model_class(parent = nil, &validations)
    Class.new(parent || ApplicationRecord) do
      extend Options

      unless parent
        self.table_name = "projects"
        has_one_attached :file
        has_one_attached :other
        has_many_attached :files
      end

      def self.name = "Project"
      def yes? = true
      def no? = false
      class_eval(&validations) if validations
    end
  end

  # The errors of the record, and whether validating it read a file.
  def validation(record, context = nil)
    reads = 0
    subscribers = READS.map { |event| ActiveSupport::Notifications.subscribe(event) { reads += 1 } }
    record.valid?(context)
    { errors: record.errors.map(&:type), read: reads.positive? }
  ensure
    subscribers.each { |subscriber| ActiveSupport::Notifications.unsubscribe(subscriber) }
  end

  def validate_file(context: nil, **files, &validations)
    files = { file: image_150x150_file } if files.empty?
    validation(model_class(&validations).new(**files), context)
  end

  def attachable(name, kind, content_type)
    file = public_send(name)
    file = file.merge(content_type: content_type) if content_type

    case kind
    when :hash then file
    when :uploaded_file then register_uploaded_file(Rack::Test::UploadedFile.new(file[:io].path, file[:content_type], original_filename: file[:filename]))
    else
      blob = direct_upload(file)
      kind == :blob ? blob : blob.signed_id
    end
  end

  # As the browser does: Rails has not read the file yet when it is attached.
  def direct_upload(file)
    io = file[:io]
    blob = ActiveStorage::Blob.create_before_direct_upload!(
      filename: file[:filename], byte_size: io.size, checksum: OpenSSL::Digest::MD5.base64digest(io.read), content_type: file[:content_type]
    )
    io.rewind
    blob.upload_without_unfurling(io)
    blob
  end

  def refused_by(*types) = { errors: types, read: false }
  def read_and_refused_by(*types) = { errors: types, read: true }

  def with_short_circuit(value)
    original = ActiveStorageValidations.short_circuit
    ActiveStorageValidations.short_circuit = value
    yield
  ensure
    ActiveStorageValidations.short_circuit = original
  end
end
