# frozen_string_literal: true

require "rails_helper"

# A file refused by a cheap validator (limit, size, total_size, content_type) is
# not read by the costlier ones, whatever the declaration order and the Rails
# options of each validator.
RSpec.describe "Short-circuit of the costly validators" do
  include ShortCircuitHelpers
  include ShortCircuitHelpers::Options
  extend ShortCircuitHelpers::Options

  describe "the declaration order" do
    it "does not matter in one call" do
      expect(validate_file { validates :file, size: too_big, dimension: too_narrow }).to eq(refused_by(size_error))
      expect(validate_file { validates :file, dimension: too_narrow, size: too_big }).to eq(refused_by(size_error))
    end

    it "does not matter in separate calls" do
      result = validate_file do
        validates :file, dimension: too_narrow
        validates :other, size: small_enough
        validates :file, size: too_big
      end

      expect(result).to eq(refused_by(size_error))
    end

    it "does not matter with validates_with and the Rails helpers" do
      result = validate_file do
        validates_with ActiveStorageValidations::DimensionValidator, attributes: [ :file ], **too_narrow
        validates_with ActiveStorageValidations::SizeValidator, attributes: [ :file ], **too_big
      end

      expect(result).to eq(refused_by(size_error))
    end

    it "does not matter with validates_with on an instance" do
      record = model_class { validates :file, size: too_big }.new(file: image_150x150_file)
      record.valid?
      record.validates_with(ActiveStorageValidations::DimensionValidator, attributes: [ :file ], **too_narrow)

      expect(record.errors.map(&:type)).to eq([ size_error ])
    end

    %w[dimension size content_type spoofing].permutation.each do |order|
      it "gives the same result for #{order.join(', ')}" do
        result = validate_file do
          order.each do |validator|
            case validator
            when "dimension" then validates :file, dimension: too_narrow
            when "size" then validates :file, size: too_big
            when "content_type" then validates :file, content_type: :png
            when "spoofing" then validates :file, content_type: { with: :png, spoofing_protection: true }
            end
          end
        end

        expect(result).to eq(refused_by(size_error))
      end
    end

    it "sorts the validators by cost, and keeps the declared order within a cost" do
      klass = model_class do
        validates :file, dimension: too_narrow, content_type: { with: :png, spoofing_protection: true }
        validates :file, aspect_ratio: :square
        validates :file, size: too_big, content_type: :png
        validates :file, processable_file: true
      end
      names = []
      klass.validators.each do |validator|
        allow(validator).to receive(:validate_each) { names << [ validator.class.name.demodulize, validator.validation_cost ] }
      end
      klass.new.valid?

      expect(names).to eq([
        [ "SizeValidator", 0 ], [ "ContentTypeValidator", 0 ], [ "ContentTypeValidator", 1 ],
        [ "DimensionValidator", 2 ], [ "AspectRatioValidator", 2 ], [ "ProcessableFileValidator", 2 ]
      ])
    end

    it "runs each validator once" do
      klass = model_class do
        validates :file, dimension: too_narrow
        validates :file, size: small_enough
        validates :file, content_type: :png
        validates :file, content_type: { with: :png, spoofing_protection: true }
      end
      calls = Hash.new(0)
      klass.validators.each { |validator| allow(validator).to receive(:validate_each) { calls[validator] += 1 } }
      klass.new.valid?

      expect(calls.values).to eq([ 1, 1, 1, 1 ])
    end

    it "leaves the other validations of the model in place" do
      calls = []
      klass = model_class do
        validate { calls << :first }
        validates :file, dimension: too_narrow
        validate { calls << :second }
        validates :title, presence: true
        validates :file, size: too_big
        validate { calls << :third }
      end
      record = klass.new(file: image_150x150_file)
      record.valid?

      expect(calls).to eq(%i[first second third])
      expect(record.errors.map(&:type)).to eq([ :blank, size_error ])
    end

    it "does not change what validators and validators_on return" do
      klass = model_class { validates :file, dimension: too_narrow, size: too_big }

      expect(klass.validators_on(:file).map(&:class)).to eq([ ActiveStorageValidations::DimensionValidator, ActiveStorageValidations::SizeValidator ])
      expect(klass.validators).to eq(klass.validators_on(:file))
    end
  end

  describe "which validators refuse a file" do
    it "covers size, content_type, limit and total_size" do
      two = [ image_150x150_file, image_500x500_file ]

      expect(validate_file { validates :file, dimension: too_narrow, content_type: :pdf }).to eq(refused_by(:content_type_invalid))
      expect(validate_file(files: two) { validates :files, dimension: too_narrow, limit: { max: 1 } }).to eq(refused_by(:limit_max_exceeded))
      expect(validate_file(files: two) { validates :files, dimension: too_narrow, limit: { min: 3 } }).to eq(refused_by(:limit_min_not_reached))
      expect(validate_file(files: two) { validates :files, dimension: too_narrow, total_size: too_big }).to eq(refused_by(:total_file_size_not_less_than))
    end

    it "reports every cheap error" do
      result = validate_file { validates :file, dimension: too_narrow, size: too_big, content_type: :pdf }

      expect(result).to eq(refused_by(size_error, :content_type_invalid))
    end

    it "does not sniff a refused file for spoofing" do
      result = validate_file { validates :file, content_type: { with: :png, spoofing_protection: true }, size: too_big }

      expect(result).to eq(refused_by(size_error))
    end

    it "does not decode a spoofed file" do
      result = validate_file(file: spoofed_jpeg) do
        validates :file, dimension: too_narrow, processable_file: true, content_type: { with: :jpg, spoofing_protection: true }
      end

      expect(result).to eq(read_and_refused_by(:content_type_spoofed))
    end

    it "covers every validator that reads the file" do
      { dimension: too_narrow, aspect_ratio: :landscape, processable_file: true, duration: { less_than: 1 },
        with_audio: true, pages: { less_than: 1 } }.each do |validator, options|
        result = validate_file(file: image_file_0ko) { validates :file, validator => options, size: { greater_than: 1.kilobyte } }

        expect(result).to eq(refused_by(:file_size_not_greater_than)), "#{validator}: #{result}"
      end
    end

    it "reports every error of the costly validators together" do
      result = validate_file { validates :file, dimension: too_narrow, aspect_ratio: :landscape, size: small_enough }

      expect(result).to eq(read_and_refused_by(dimension_error, :aspect_ratio_not_landscape))
    end

    it "does not skip a costly validator after the error of another one" do
      result = validate_file(file: audio_2s) { validates :file, duration: { less_than: 1.second }, with_audio: { with: false } }

      expect(result).to eq(read_and_refused_by(:duration_not_less_than, :audio_present))
    end
  end

  describe "Rails options" do
    # The cheap validator is declared last and applies or not: the costly one
    # must run exactly when the cheap one did not refuse the file.
    {
      "if: Proc" => [ { if: -> { true } }, { if: -> { false } } ],
      "if: Proc with the record" => [ { if: ->(record) { record.new_record? } }, { if: ->(record) { record.persisted? } } ],
      "if: Symbol" => [ { if: :yes? }, { if: :no? } ],
      "if: Array" => [ { if: [ :yes?, -> { true } ] }, { if: [ :yes?, -> { false } ] } ],
      "unless: Proc" => [ { unless: -> { false } }, { unless: -> { true } } ],
      "unless: Symbol" => [ { unless: :no? }, { unless: :yes? } ],
      "if: and unless:" => [ { if: :yes?, unless: :no? }, { if: :yes?, unless: :yes? } ],
      "on: Symbol" => [ { on: :create }, { on: :update } ],
      "on: Array" => [ { on: %i[create publish] }, { on: %i[update publish] } ],
      "on: and if:" => [ { on: :create, if: :yes? }, { on: :create, if: :no? } ],
      "allow_nil:" => [ { allow_nil: true }, nil ],
      "allow_blank:" => [ { allow_blank: true }, nil ],
      "message:" => [ { message: "no" }, nil ]
    }.each do |name, (applies, does_not_apply)|
      describe name do
        # On the validator (`size: { if: … }`) or on the whole `validates` call.
        { "the validator" => ->(options) { { size: too_big.merge(options) } }, "validates" => ->(options) { { size: too_big, **options } } }.each do |place, arguments|
          next if place == "validates" && name == "message:"

          it "short-circuits when the option on #{place} lets the cheap validator run" do
            result = validate_file do
              validates :file, dimension: too_narrow
              validates :file, **arguments.call(applies)
            end

            expect(result).to eq(refused_by(size_error))
          end

          next unless does_not_apply

          it "runs the costly validator when the option on #{place} skips the cheap one" do
            result = validate_file do
              validates :file, dimension: too_narrow
              validates :file, **arguments.call(does_not_apply)
            end

            expect(result).to eq(read_and_refused_by(dimension_error))
          end
        end

        next unless does_not_apply

        it "keeps the options of a costly validator that moves" do
          result = validate_file do
            validates :file, dimension: too_narrow, **does_not_apply
            validates :file, size: small_enough
          end

          expect(result).to eq(refused_by)
        end

        it "keeps running a costly validator that moves" do
          result = validate_file do
            validates :file, dimension: too_narrow, **applies
            validates :file, size: small_enough
          end

          expect(result).to eq(read_and_refused_by(dimension_error))
        end
      end
    end

    it "supports custom contexts on either validator" do
      validations = proc do
        validates :file, dimension: too_narrow, on: %i[publish archive]
        validates :file, size: too_big, on: :publish
      end

      expect(validate_file(context: :publish, &validations)).to eq(refused_by(size_error))
      expect(validate_file(context: :archive, &validations)).to eq(read_and_refused_by(dimension_error))
      expect(validate_file(&validations)).to eq(refused_by)
      expect(validate_file(context: %i[publish archive], &validations)).to eq(refused_by(size_error))
    end

    if ActiveModel.version >= Gem::Version.new("8.0")
      it "supports except_on: on either validator" do
        validations = proc do
          validates :file, dimension: too_narrow, except_on: :draft
          validates :file, size: too_big, except_on: %i[publish draft]
        end

        expect(validate_file(context: :archive, &validations)).to eq(refused_by(size_error))
        expect(validate_file(context: :publish, &validations)).to eq(read_and_refused_by(dimension_error))
        expect(validate_file(context: :draft, &validations)).to eq(refused_by)
      end
    end

    it "supports with_options, nested too" do
      result = validate_file do
        validates :file, dimension: too_narrow
        with_options if: -> { true } do
          with_options unless: -> { true } do
            validates :file, size: { less_than: 10.bytes }
          end
        end
      end

      expect(result).to eq(read_and_refused_by(dimension_error))
    end

    it "evaluates each condition once" do
      calls = []
      validate_file do
        validates :file, dimension: too_narrow, if: -> { calls << :dimension }
        validates :file, size: small_enough, if: -> { calls << :size }
        validates :file, content_type: :png, if: -> { calls << :content_type }
      end

      expect(calls).to eq(%i[size content_type dimension])
    end

    it "supports a condition that reads the errors" do
      result = validate_file do
        validates :file, dimension: too_narrow
        validates :title, presence: true
        validates :file, size: too_big, if: -> { errors.empty? }
      end

      expect(result).to eq(read_and_refused_by(:blank, dimension_error))
    end

    it "supports a condition that changes between two validations" do
      record = model_class do
        validates :file, dimension: too_narrow
        validates :file, size: too_big, if: -> { title == "Published" }
      end.new(file: image_150x150_file)

      expect(validation(record)[:errors]).to eq([ dimension_error ])
      record.title = "Published"
      expect(validation(record)).to eq(refused_by(size_error))
      record.title = "Draft"
      expect(validation(record)[:errors]).to eq([ dimension_error ])
    end

    it "supports bounds given by a Proc" do
      validations = ->(bound) { proc { validates :file, dimension: too_narrow, size: { less_than: ->(_record) { bound } } } }

      expect(validate_file(&validations.call(10))).to eq(refused_by(size_error))
      expect(validate_file(&validations.call(10.megabytes))).to eq(read_and_refused_by(dimension_error))
      expect(validate_file(&validations.call(nil))).to eq(read_and_refused_by(dimension_error))
    end

    describe "strict: true" do
      it "raises the error of the cheap validator, without reading the file" do
        reads = 0
        subscriber = ActiveSupport::Notifications.subscribe("analyze.active_storage_validations") { reads += 1 }

        expect { validate_file { validates :file, dimension: too_narrow, size: { strict: true, **too_big } } }
          .to raise_error(ActiveModel::StrictValidationFailed, /size/)
        expect(reads).to eq(0)
      ensure
        ActiveSupport::Notifications.unsubscribe(subscriber)
      end

      it "raises the error of a costly validator that moved" do
        expect { validate_file { validates :file, dimension: { strict: true, **too_narrow }, size: small_enough } }
          .to raise_error(ActiveModel::StrictValidationFailed)
      end

      it "supports validates! and a custom exception" do
        expect { validate_file { validates!(:file, dimension: too_narrow, size: too_big) } }.to raise_error(ActiveModel::StrictValidationFailed, /size/)
        expect { validate_file { validates :file, dimension: too_narrow, size: { strict: IOError, **too_big } } }.to raise_error(IOError, /size/)
      end

      it "adds the plain error of the cheap validator instead of raising the costly one" do
        expect(validate_file { validates :file, dimension: { strict: true, **too_narrow }, size: too_big }).to eq(refused_by(size_error))
      end
    end

    describe "prepend: true" do
      it "sorts the prepended validators among themselves" do
        [ %i[dimension size], %i[size dimension] ].each do |order|
          result = validate_file do
            order.each { |name| validates :file, name => { prepend: true, **(name == :size ? too_big : too_narrow) } }
          end

          expect(result).to eq(refused_by(size_error))
        end
      end

      it "leaves a prepended costly validator first, as asked" do
        result = validate_file { validates :file, dimension: { prepend: true, **too_narrow }, size: too_big }

        expect(result).to eq(read_and_refused_by(dimension_error, size_error))
      end

      it "short-circuits after a prepended cheap validator" do
        result = validate_file { validates :file, dimension: too_narrow, size: { prepend: true, **too_big } }

        expect(result).to eq(refused_by(size_error))
      end
    end
  end

  describe "several files" do
    it "still reads the files that are not refused" do
      result = validate_file(files: [ image_150x150_file, file_7ko, image_500x500_file ]) do
        validates :files, dimension: too_narrow, content_type: :png
      end

      expect(result).to eq(read_and_refused_by(:content_type_invalid, dimension_error, dimension_error))
    end

    it "reads none when each one is refused" do
      result = validate_file(files: [ image_150x150_file, image_500x500_file ]) do
        validates :files, dimension: too_narrow, size: too_big
      end

      expect(result).to eq(refused_by(size_error, size_error))
    end

    it "accepts the valid files" do
      record = model_class { validates :files, dimension: { width: { min: 100 } }, size: small_enough, limit: { max: 2 }, content_type: :png }
        .new(files: [ image_150x150_file, image_500x500_file ])

      expect(validation(record)).to eq(errors: [], read: true)
      expect(record.save).to be(true)
    end
  end

  describe "several attributes" do
    it "only considers the errors of the same attribute" do
      result = validate_file(file: image_150x150_file, other: image_500x500_file) do
        validates :file, :other, dimension: too_narrow
        validates :other, size: too_big
      end

      expect(result).to eq(read_and_refused_by(size_error, dimension_error))
    end

    it "does not mix up attributes holding the same file, or refused as a whole" do
      blob = create_blob_from_file(image_150x150_file)
      result = validate_file(file: blob, other: blob, files: [ blob ]) do
        validates :other, size: too_big
        validates :files, limit: { min: 2 }
        validates :file, dimension: too_narrow
      end

      expect(result).to eq(read_and_refused_by(size_error, :limit_min_not_reached, dimension_error))
    end

    it "keeps the others sorted when a validator of several attributes moves" do
      result = validate_file(file: spoofed_jpeg, other: image_150x150_file) do
        validates :file, :other, content_type: { with: %i[jpg png], spoofing_protection: true }
        validates :file, dimension: too_narrow
        validates :other, size: small_enough
      end

      expect(result).to eq(read_and_refused_by(:content_type_spoofed))
    end

    it "sorts validators linked through another attribute" do
      result = validate_file(file: image_150x150_file, other: image_500x500_file) do
        validates :file, dimension: too_narrow
        validates :file, :other, content_type: { with: :png, spoofing_protection: true }
        validates :other, dimension: too_narrow
        validates :file, :other, size: too_big
      end

      expect(result).to eq(refused_by(size_error, size_error))
    end

    it "ignores the errors that do not come from the gem" do
      result = validate_file do
        validates :file, dimension: too_narrow
        validates :title, presence: true
        validate { errors.add(:file, "refused by the app") }
        validates :file, size: small_enough
      end

      expect(result).to eq(read_and_refused_by(:blank, "refused by the app", dimension_error))
    end

    it "accepts attributes given as Strings" do
      expect(validate_file { validates "file", dimension: too_narrow, size: too_big }).to eq(refused_by(size_error))
    end
  end

  describe "how the file is attached" do
    let(:klass) { model_class { validates :file, dimension: too_narrow, size: too_big, content_type: { with: :png, spoofing_protection: true } } }

    it "supports every attachable" do
      upload = Rack::Test::UploadedFile.new(image_150x150_file[:io].path, "image/png")
      register_fixture_io(upload)
      blob = create_blob_from_file(image_150x150_file)

      { "Hash" => image_150x150_file, "UploadedFile" => upload, "Blob" => blob, "signed id" => blob.signed_id,
        "File" => image_150x150_file[:io], "Pathname" => Pathname(image_150x150_file[:io].path) }.each do |name, attachable|
        expect(validation(klass.new(file: attachable))).to eq(refused_by(size_error)), name
      end
    end

    it "supports attach, and the same record validated again" do
      record = klass.new
      record.file.attach(image_150x150_file)

      2.times { expect(validation(record)).to eq(refused_by(size_error)) }
    end

    it "supports a saved file" do
      record = klass.new(file: image_150x150_file)
      record.save!(validate: false)

      expect(validation(klass.find(record.id))).to eq(refused_by(size_error))
    end

    it "supports saved files with a new one" do
      many = model_class { validates :files, dimension: too_narrow, size: { less_than: 2.kilobytes } }
      record = many.new(files: [ image_150x150_file ])
      record.save!(validate: false)
      record = many.find(record.id)
      record.files.attach(image_1920x1080_file)

      expect(record.errors.map(&:type).tally).to eq(many.new(files: record.files.blobs).tap(&:valid?).errors.map(&:type).tally)
    end

    it "validates a replaced file on its own" do
      record = klass.new(file: image_150x150_file)
      record.valid?
      record.class.clear_validators!
      record.class.validates :file, dimension: { width: 150 }, size: small_enough
      record.file = image_150x150_file

      expect(validation(record)).to eq(errors: [], read: true)
    end

    it "ignores a file marked for destruction" do
      many = model_class { validates :files, dimension: { width: 150 }, size: small_enough, limit: { max: 1 } }
      record = many.new(files: [ image_150x150_file, image_500x500_file ])
      record.save!(validate: false)
      record = many.find(record.id)
      record.files_attachments.max_by(&:id).mark_for_destruction

      expect(validation(record)[:errors]).to eq([])
    end
  end

  describe "direct uploads" do
    it "does not download a refused file" do
      blob = direct_upload(image_150x150_file)
      blob.update!(identified: true) # Rails downloads the first bytes to detect the type

      expect(validate_file(file: blob.signed_id) { validates :file, dimension: too_narrow, size: too_big }).to eq(refused_by(size_error))
    end

    # The one case where the verdict depends on the order: a signed id is
    # analyzed as the type the client declared, until a validator has read the
    # file and stored the type Rails detected.
    it "accepts at once a mislabeled file that passes the spoofing protection" do
      blob = direct_upload(image_150x150_file.merge(content_type: "application/pdf"))
      klass = model_class { validates :file, dimension: { width: 150 }, content_type: { with: :png, spoofing_protection: true } }

      expect(klass.new(file: blob.signed_id)).to be_valid
    end
  end

  describe "inheritance" do
    let(:parent) { model_class { validates :file, dimension: too_narrow } }

    it "sorts a cheap validator of the subclass before those it inherits" do
      child = model_class(parent) { validates :file, size: too_big }

      expect(validation(child.new(file: image_150x150_file))).to eq(refused_by(size_error))
    end

    it "does not change the parent nor the siblings" do
      model_class(parent) { validates :file, size: too_big }
      sibling = model_class(parent)

      [ parent, sibling ].each do |klass|
        expect(validation(klass.new(file: image_150x150_file))).to eq(read_and_refused_by(dimension_error))
      end
    end

    it "supports several levels" do
      child = model_class(parent) { validates :file, content_type: { with: :png, spoofing_protection: true } }
      grandchild = model_class(child) { validates :file, size: too_big }

      expect(validation(grandchild.new(file: image_150x150_file))).to eq(refused_by(size_error))
    end

    it "supports concerns" do
      dimensions = Module.new do
        extend ActiveSupport::Concern
        included { validates :file, dimension: too_narrow }
      end
      sizes = Module.new do
        extend ActiveSupport::Concern
        included { validates :file, size: too_big }
      end

      expect(validate_file { include dimensions, sizes }).to eq(refused_by(size_error))
      expect(validate_file { include sizes, dimensions }).to eq(refused_by(size_error))
    end

    context "when the parent changes after its subclass is loaded" do
      it "runs every validator once, the order of the parent being left as declared" do
        child = model_class(parent)
        parent.validates :file, size: too_big

        [ parent, child ].each do |klass|
          expect(validation(klass.new(file: image_150x150_file))).to eq(read_and_refused_by(dimension_error, size_error))
        end
      end

      it "sorts them in a subclass that then adds its own" do
        child = model_class(parent)
        parent.validates :file, aspect_ratio: :landscape
        child.validates :file, size: too_big

        expect(validation(child.new(file: image_150x150_file))).to eq(refused_by(size_error))
        expect(validation(parent.new(file: image_150x150_file))).to eq(read_and_refused_by(dimension_error, :aspect_ratio_not_landscape))
      end
    end
  end

  describe "validators removed by the application" do
    def dimension_validator(klass) = klass.validators_on(:file).first

    it "does not bring back a skipped validator" do
      klass = model_class { validates :file, dimension: too_narrow }
      klass.skip_callback(:validate, :before, dimension_validator(klass))
      klass.validates :file, size: small_enough

      expect(validation(klass.new(file: image_150x150_file))).to eq(refused_by)
    end

    it "keeps the condition of a validator skipped under a condition" do
      klass = model_class { validates :file, dimension: too_narrow }
      klass.skip_callback(:validate, :before, dimension_validator(klass), if: -> { title == "Draft" })
      klass.validates :file, size: small_enough

      expect(validation(klass.new(title: "Draft", file: image_150x150_file))).to eq(refused_by)
      expect(validation(klass.new(title: "Final", file: image_150x150_file))).to eq(read_and_refused_by(dimension_error))
    end

    it "does not bring back, in a subclass, a validator that its parent skips" do
      parent = model_class { validates :file, dimension: too_narrow }
      child = model_class(parent) { validates :file, content_type: :png }
      parent.skip_callback(:validate, :before, dimension_validator(parent), if: -> { title == "Draft" })
      child.validates :file, size: small_enough

      expect(validation(child.new(title: "Draft", file: image_150x150_file))).to eq(refused_by)
    end

    it "does not bring back, in a subclass, a validator that it skips" do
      parent = model_class { validates :file, dimension: too_narrow }
      child = model_class(parent)
      child.skip_callback(:validate, :before, dimension_validator(parent))
      parent.validates :file, size: small_enough

      expect(validation(child.new(file: image_150x150_file))).to eq(refused_by)
      expect(validation(parent.new(file: image_150x150_file))).to eq(read_and_refused_by(dimension_error))
    end

    it "supports clear_validators!" do
      klass = model_class { validates :file, dimension: too_narrow }
      klass.clear_validators!
      klass.validates :file, size: small_enough

      expect(validation(klass.new(file: image_150x150_file))).to eq(refused_by)
    end

    it "still raises for a validator that was never declared" do
      klass = model_class { validates :file, dimension: too_narrow }

      expect { klass.skip_callback(:validate, :before, Object.new) }.to raise_error(ArgumentError, /has not been defined/)
    end
  end

  describe "errors changed by the application" do
    it "reads the file when the errors were cleared before the costly validator" do
      record = model_class { validates :file, size: too_big }.new(file: image_150x150_file)
      record.valid?
      record.errors.clear
      record.validates_with(ActiveStorageValidations::DimensionValidator, attributes: [ :file ], **too_narrow)

      expect(record.errors.map(&:type)).to eq([ dimension_error ])
    end

    it "does not read the file again when they are deleted afterwards" do
      result = validate_file do
        validates :file, dimension: too_narrow, size: too_big
        validate { errors.delete(:file) }
      end

      expect(result).to eq(refused_by)
    end

    it "leaves the errors readable, copyable and comparable" do
      record = model_class { validates :file, size: too_big }.new(file: image_150x150_file)
      record.valid?
      copy = model_class.new
      copy.errors.merge!(record.errors)

      expect(copy.errors.full_messages).to eq(record.errors.full_messages)
      expect(record.errors.details[:file].first.keys).not_to include(:refusal)
      expect(record.errors.dup.first).to eq(record.errors.first)
    end
  end

  describe "matchers" do
    include ActiveStorageValidations::Matchers

    let(:klass) do
      model_class do
        validates :file, dimension: { width: { min: 5 } }, processable_file: true, size: { less_than: 1.kilobyte },
                         content_type: { with: :pdf, spoofing_protection: true }
      end
    end

    it "still probe a validator whose probe files are refused by another one" do
      expect(klass.new).to validate_dimensions_of(:file).width_min(5)
      expect(klass.new).to validate_processable_file_of(:file)
      expect(klass.new).to validate_content_type_of(:file).allowing(:pdf).rejecting(:png)
      expect(klass.new).not_to validate_dimensions_of(:file).width_min(6)
    end

    it "do not leave the short-circuit off" do
      expect(klass.new).to validate_dimensions_of(:file).width_min(5)
      expect(validation(klass.new(file: image_150x150_file))).to eq(refused_by(:content_type_invalid))
    end
  end

  describe "ActiveStorageValidations.short_circuit" do
    around { |example| with_short_circuit(false) { example.run } }

    it "runs every validator in the declared order when false" do
      result = validate_file { validates :file, dimension: too_narrow, size: too_big }

      expect(result).to eq(read_and_refused_by(dimension_error, size_error))
    end

    it "sniffs a refused file too when false" do
      result = validate_file(file: spoofed_jpeg) { validates :file, size: too_big, content_type: { with: :jpg, spoofing_protection: true } }

      expect(result).to eq(read_and_refused_by(size_error, :content_type_spoofed))
    end

    it "applies to classes already loaded" do
      klass = model_class { validates :file, size: too_big, dimension: too_narrow }

      expect(validation(klass.new(file: image_150x150_file))[:errors]).to eq([ size_error, dimension_error ])
      with_short_circuit(true) do
        expect(validation(klass.new(file: image_150x150_file))).to eq(refused_by(size_error))
      end
    end
  end

  # Whatever the validators, their order and their options, the short-circuit
  # may only remove errors from a record that stays invalid. With a condition
  # that reads the errors, the errors left can also be other ones.
  # More models: SHORT_CIRCUIT_MODELS=2000 SHORT_CIRCUIT_SEED=2.
  describe "compared with every validator running" do
    def verdict_and_errors(model, files, short_circuit)
      with_short_circuit(short_circuit) do
        klass = model_class { model.declarations.each { |name, options| validates :files, name => options } }
        record = klass.new(title: model.title, files: files)
        [ record.valid?(model.context), record.errors.map { |error| [ error.type, error.options[:filename] ] } ]
      end
    end

    models = Integer(ENV.fetch("SHORT_CIRCUIT_MODELS", 60))
    first_seed = Integer(ENV.fetch("SHORT_CIRCUIT_SEED", 1)) * 100_000
    (first_seed...(first_seed + models)).each do |seed|
      it "gives the same verdict (seed #{seed})" do
        model = ShortCircuitHelpers::RandomModel.new(seed)
        # New files each time: an analysis is stored on the blob.
        valid, errors = verdict_and_errors(model, model.files.map { |file| attachable(*file) }, true)
        expected_valid, every_error = verdict_and_errors(model, model.files.map { |file| attachable(*file) }, false)

        expect(valid).to eq(expected_valid), model.inspect
        expect(errors - every_error).to be_empty, model.inspect unless model.reads_errors?
      end
    end
  end
end
