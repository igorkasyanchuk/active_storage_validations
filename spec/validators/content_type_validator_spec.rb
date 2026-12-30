# frozen_string_literal: true

require "rails_helper"

RSpec.describe ActiveStorageValidations::ContentTypeValidator do
  let(:validator_test_class) { ContentType::Validator }
  let(:params) { {} }

  describe "ASVAttachable shared behavior" do
    it_behaves_like "ASVAttachable"
  end

  describe "#initialize_error_options" do
    it_behaves_like "ASVErrorable"
  end

  describe "#check_validity!" do
    it_behaves_like "checks validator validity"

    describe "content type validity" do
      context "when the passed option is an invalid content type" do
        describe ":with" do
          subject(:model) { validator_test_class::CheckValidityInvalidContentTypeWith.new(params) }

          let(:error_message) do
            <<~ERROR_MESSAGE
              You must pass valid content types to the validator
              '#{invalid_content_type}' is not found in Marcel content types (Marcel::TYPE_EXTS + Marcel::MAGIC)
            ERROR_MESSAGE
          end
          let(:invalid_content_type) { "xxx/invalid" }

          it "raises an error at model initialization" do
            expect { model }.to raise_error(ArgumentError, error_message)
          end
        end

        describe ":in" do
          subject(:model) { validator_test_class::CheckValidityInvalidContentTypeIn.new(params) }

          let(:error_message) do
            <<~ERROR_MESSAGE
              You must pass valid content types to the validator
              '#{invalid_content_type}' is not found in Marcel content types (Marcel::TYPE_EXTS + Marcel::MAGIC)
            ERROR_MESSAGE
          end
          let(:invalid_content_type) { "xxx/invalid1" }

          it "raises an error at model initialization" do
            expect { model }.to raise_error(ArgumentError, error_message)
          end
        end

        describe "Edge cases" do
          context "when the passed option is 'image/jpg'" do
            subject(:model) { validator_test_class::CheckValidityInvalidContentTypeJpg.new(params) }

            let(:error_message) do
              "'image/jpg' is not a valid content type, you should use 'image/jpeg' instead"
            end

            it "raises an error at model initialization" do
              expect { model }.to raise_error(ArgumentError, error_message)
            end
          end

          context "when the passed option is in Marcel::MAGIC (e.g. 'application/x-ole-storage')" do
            subject(:model) { validator_test_class::CheckValidityValidContentTypeOleStorage.new(params) }

            it "does not raise an error at model initialization" do
              expect { model }.not_to raise_error
            end
          end

          [ Mime[:png], 123 ].each do |content_type|
            context "when the passed option is neither a String, a Symbol nor a Regexp (e.g. #{content_type.inspect})" do
              subject(:validator) { described_class.new(attributes: :dummy, in: [ :pdf, content_type ]) }

              it "raises an error at initialization" do
                expect { validator }.to raise_error(ArgumentError, /You must pass content types as Strings, Symbols or Regexps \(got #{Regexp.escape(content_type.inspect)}/)
              end
            end
          end

          context "when the passed option is a media type wildcard (e.g. 'image/*')" do
            subject(:validator) { described_class.new(attributes: :dummy, with: "image/*") }

            it "does not raise an error at initialization" do
              expect { validator }.not_to raise_error
            end
          end

          context "when the passed option is a wildcard of an unknown media type (e.g. 'imag/*')" do
            subject(:validator) { described_class.new(attributes: :dummy, in: [ :png, "imag/*" ]) }

            it "raises an error at initialization" do
              expect { validator }.to raise_error(ArgumentError, /'imag\/\*' is not found in Marcel content types/)
            end
          end

          context "when a nested static list holds an unknown extension ([%i[png gfi], :pdf])" do
            subject(:validator) { described_class.new(attributes: :dummy, in: [ %i[png gfi], :pdf ]) }

            it "raises an error at initialization" do
              expect { validator }.to raise_error(ArgumentError, /'gfi' is not found in Marcel::EXTENSIONS/)
            end
          end

          context "when a nested static list only holds known types ([%i[png gif], :pdf])" do
            subject(:validator) { described_class.new(attributes: :dummy, in: [ %i[png gif], :pdf ]) }

            it "does not raise an error at initialization" do
              expect { validator }.not_to raise_error
            end
          end

          context "when the passed option is a historical type Marcel 2 stores as an alias (e.g. 'audio/x-aac')" do
            # See: https://github.com/rails/marcel/releases#release-v2.0.0
            subject(:validator) { described_class.new(attributes: :dummy, with: "audio/x-aac") }

            it "does not raise an error at initialization" do
              expect { validator }.not_to raise_error
            end
          end
        end
      end

      context "when the passed option is an invalid extension" do
        subject(:model) { validator_test_class::CheckValidityInvalidExtension.new(params) }

        let(:error_message) do
          <<~ERROR_MESSAGE
            You must pass valid content types extensions to the validator
            '#{invalid_extension}' is not found in Marcel::EXTENSIONS
          ERROR_MESSAGE
        end
        let(:invalid_extension) { :invalid }

        it "raises an error at model initialization" do
          expect { model }.to raise_error(ArgumentError, error_message)
        end
      end

      context "when the passed option is a Regex" do
        subject(:model) { validator_test_class::CheckValidityRegexOption.new(params) }

        it "does not perform a check, and therefore is valid" do
          expect { model }.not_to raise_error
        end
      end

      context "when the passed option is a Proc" do
        subject(:model) { validator_test_class::CheckValidityProcOption.new(params) }

        it "does not perform a check, and therefore is valid" do
          expect { model }.not_to raise_error
        end

        # validates :invalid, content_type: ->(record) { :invalid }
        it "checks the content types returned by the Proc at validation time" do
          model.invalid.attach(image_150x150_file)

          expect { model.valid? }.to raise_error(ArgumentError, /'invalid' is not found in Marcel::EXTENSIONS/)
        end

        # validates :nested_invalid, content_type: [ :pdf, ->(record) { :invalid } ]
        it "checks the content types returned by a Proc nested in the list at validation time" do
          model.nested_invalid.attach(image_150x150_file)

          expect { model.valid? }.to raise_error(ArgumentError, /'invalid' is not found in Marcel::EXTENSIONS/)
        end

        # validates :nested_list, content_type: [ :pdf, ->(record) { [ :png, :gif ] } ]
        it "authorizes the content types of a list returned by a nested Proc" do
          model.nested_list.attach(image_150x150_file)

          expect(model).to be_valid
        end
      end

      context "when the authorized list is empty" do
        subject(:validator) { described_class.new(attributes: [ :file ], with: []) }

        it "raises an error at validator initialization" do
          expect { validator }.to raise_error(ArgumentError, "You must pass at least one content type to the validator")
        end
      end
    end

    describe "spoofing_protection validity" do
      context "when provided with an invalid spoofing_protection value" do
        subject(:model) { validator_test_class::CheckValidityInvalidSpoofingProtection.new(params) }

        it "raises an error at model initialization" do
          expect { model }.to raise_error(ArgumentError, /Unknown spoofing_protection option/)
        end
      end
    end
  end

  describe "Validator checks" do
    let(:model) { validator_test_class::Check.new(params) }
    it_behaves_like "works fine with attachables" # when using spoofing_protection

    describe ":with" do
      # validates :with_string, content_type: 'png'
      # validates :with_symbol, content_type: :png
      # validates :with_regex, content_type: /\Aimage\/.*\z/
      # validates :with_string_proc, content_type: -> (record) { 'png' }
      # validates :with_symbol_proc, content_type: -> (record) { :png }
      # validates :with_regex_proc, content_type: -> (record) { /\Aimage\/.*\z/ }
      %w[value proc].each do |value_type|
        describe value_type do
          %w[string symbol regex].each do |type|
            describe type do
              let(:attribute) { :"with_#{type}#{'_proc' if value_type == 'proc'}" }

              context "when provided with an allowed type file" do
                subject(:record) { model.public_send(attribute).attach(allowed_file) and model }

                let(:allowed_file) { png_file }

                it { is_expected_to_be_valid }
              end

              context "when provided with a not allowed type file" do
                subject(:record) { model.public_send(attribute).attach(not_allowed_file) and model }

                let(:not_allowed_file) { numbers_file }
                let(:authorized_human_content_types) { type == "regex" ? '\\Aimage/.*\\z' : "PNG" }
                let(:error_options) do
                  {
                    authorized_human_content_types: authorized_human_content_types,
                    content_type: not_allowed_file[:content_type],
                    count: 1,
                    filename: not_allowed_file[:filename]
                  }
                end

                it { is_expected_not_to_be_valid }
                it { is_expected_to_include_error_message("content_type_invalid", error_options: error_options) }
                it { is_expected_to_have_error_options(error_options) }
              end
            end
          end
        end
      end
    end

    describe ":in" do
      # validates :in_strings, content_type: ['png', 'gif']
      # validates :in_symbols, content_type: [:png, :gif]
      # validates :in_regexes, content_type: [/\Aimage\/.*\z/, /\Afile\/.*\z/]
      # validates :in_strings_proc, content_type: -> (record) { ['png', 'gif'] }
      # validates :in_symbols_proc, content_type: -> (record) { [:png, :gif] }
      # validates :in_regexes_proc, content_type: -> (record) { [/\Aimage\/.*\z/, /\Afile\/.*\z/] }
      %w[value proc].each do |value_type|
        describe value_type do
          %w[string symbol regex].each do |type|
            describe type do
              let(:attribute) { :"in_#{type.pluralize}#{'_proc' if value_type == 'proc'}" }

              context "when provided with an allowed type file" do
                subject(:record) { model.public_send(attribute).attach(allowed_file) and model }

                let(:allowed_file) { [ png_file, gif_file ].sample }

                it { is_expected_to_be_valid }
              end

              context "when provided with a not allowed type file" do
                subject(:record) { model.public_send(attribute).attach(not_allowed_file) and model }

                let(:not_allowed_file) { numbers_file }
                let(:authorized_human_content_types) { type == "regex" ? '\\Aimage/.*\\z, \\Afile/.*\\z' : "PNG, GIF" }
                let(:error_options) do
                  {
                    authorized_human_content_types: authorized_human_content_types,
                    content_type: not_allowed_file[:content_type],
                    count: 2,
                    filename: not_allowed_file[:filename]
                  }
                end

                it { is_expected_not_to_be_valid }
                it { is_expected_to_include_error_message("content_type_invalid", error_options: error_options) }
                it { is_expected_to_have_error_options(error_options) }
              end
            end
          end
        end
      end
    end

    describe "working with most common mime types" do
      most_common_mime_types.each do |common_mime_type|
        describe "'#{common_mime_type[:mime_type]}' file (.#{common_mime_type[:extension]})" do
          subject(:record) { model.public_send(attribute).attach(allowed_file) and model }

          let(:media) { common_mime_type[:mime_type].split("/").first }
          let(:content) { common_mime_type[:extension].underscore }
          let(:attribute) { [ media, content ].join("_") } # e.g. image_jpeg
          let(:allowed_file) do
            {
              io: open_fixture(Rails.root.join("public", "most_common_mime_types", "example.#{common_mime_type[:extension]}")),
              filename: "example.#{common_mime_type[:extension]}",
              content_type: common_mime_type[:mime_type]
            }
          end

          it { is_expected_to_be_valid }
        end
      end
    end

    describe "Edge cases" do
      context "when using a file that has a content_type with a parameter (e.g. 'application/x-rar-compressed;version=5')" do
        subject(:record) { model.public_send(attribute).attach(file_having_content_type_with_parameter) and model }

        let(:attribute) { :content_type_with_parameter }
        let(:file_having_content_type_with_parameter) { rar_file } # 'application/x-rar-compressed;version=5'

        it { is_expected_to_be_valid }
      end

      describe "nested static lists ([%i[png gif], :pdf])" do
        subject(:record) { model.public_send(attribute).attach(file) and model }

        let(:attribute) { :nested_static_list }

        context "with a type of the nested list" do
          let(:file) { png_file }

          it { is_expected_to_be_valid }
        end

        context "with a type of the outer list" do
          let(:file) { pdf_file }

          it { is_expected_to_be_valid }
        end

        context "with a type of neither" do
          let(:file) { video_file }

          it { is_expected_not_to_be_valid }
          it { is_expected_to_have_error_options({ authorized_human_content_types: "PNG, GIF, PDF", count: 3 }) }
        end
      end

      describe "authorized types in error messages" do
        subject(:record) { model.public_send(attribute).attach(png_file) and model }

        context "when several rules name the same type ([:jpg, :jpeg, \"image/jpeg\"])" do
          let(:attribute) { :duplicate_types }

          it { is_expected_to_have_error_options({ authorized_human_content_types: "JPG", count: 1 }) }
        end

        context "when Marcel lists a rarer extension first ([:mp3, :m4a, :mov, :mpg])" do
          let(:attribute) { :media_types }

          it { is_expected_to_have_error_options({ authorized_human_content_types: "MP3, M4A, MOV, MPG" }) }
        end

        context "when Marcel knows no extension for the type ('application/x-ole-storage')" do
          subject(:record) { model.valid.attach(png_file) and model }

          let(:model) { validator_test_class::CheckValidityValidContentTypeOleStorage.new(params) }

          it { is_expected_to_have_error_options({ authorized_human_content_types: "application/x-ole-storage" }) }
        end
      end

      describe "media type wildcards (\"image/*\", as in the accept attribute)" do
        subject(:record) { model.public_send(attribute).attach(file) and model }

        context "with an image on \"image/*\"" do
          let(:attribute) { :wildcard }
          let(:file) { image_150x150_file }

          it { is_expected_to_be_valid }
        end

        context "with a PDF on \"image/*\"" do
          let(:attribute) { :wildcard }
          let(:file) { pdf_file }

          it { is_expected_not_to_be_valid }
          it { is_expected_to_have_error_options({ authorized_human_content_types: "image/*", count: 1 }) }
        end

        context "with a PDF on [\"image/*\", :pdf]" do
          let(:attribute) { :wildcard_and_type }
          let(:file) { pdf_file }

          it { is_expected_to_be_valid }
        end

        context "with a video on [\"image/*\", :pdf]" do
          let(:attribute) { :wildcard_and_type }
          let(:file) { video_file }

          it { is_expected_not_to_be_valid }
          it { is_expected_to_have_error_options({ authorized_human_content_types: "image/*, PDF", count: 2 }) }
        end
      end

      describe "types Marcel resolves differently on upload" do
        subject(:record) { model.public_send(attribute).attach(io: StringIO.new("file"), filename: filename, content_type: declared_type) and model }

        {
          alias_flac: [ "x.flac", %w[audio/flac audio/x-flac] ], # validates :alias_flac, content_type: "audio/x-flac"
          alias_msaccess: [ "x.mdb", %w[application/x-msaccess application/vnd.ms-access] ], # "application/x-msaccess"
          format_parameter: [ "x.ditamap", %w[application/dita+xml] ], # "application/dita+xml;format=map"
          capitalized_type: [ "x.vsdm", %w[application/vnd.ms-visio.drawing.macroEnabled.12] ] # same type
        }.each do |rule_attribute, (rule_filename, declared_types)|
          declared_types.each do |rule_declared_type|
            context "with a #{rule_filename} file declared as #{rule_declared_type} on #{rule_attribute}" do
              let(:attribute) { rule_attribute }
              let(:filename) { rule_filename }
              let(:declared_type) { rule_declared_type }

              it { is_expected_to_be_valid }
            end
          end

          # JS FormData / MediaRecorder uploads often have no extension: the
          # declared alias is all Marcel has, and 4.1 accepted it as written.
          if rule_attribute.start_with?("alias_")
            context "with an extensionless file declared as the rule's own type on #{rule_attribute}" do
              let(:attribute) { rule_attribute }
              let(:filename) { "blob" }
              let(:declared_type) { model.class.validators_on(rule_attribute).first.options[:with] }

              it { is_expected_to_be_valid }
            end
          end

          context "with a PNG file on #{rule_attribute}" do
            let(:attribute) { rule_attribute }
            let(:filename) { "x.png" }
            let(:declared_type) { "image/png" }

            it { is_expected_not_to_be_valid }
          end
        end
      end

      context "when the Proc returns an empty list" do
        subject(:record) { model.public_send(attribute).attach(png_file) and model }

        let(:attribute) { :with_empty_proc }
        let(:error_options) do
          {
            authorized_human_content_types: "",
            content_type: png_file[:content_type],
            count: 0,
            filename: png_file[:filename]
          }
        end

        it { is_expected_not_to_be_valid }
        it { is_expected_to_include_error_message("content_type_invalid", error_options: error_options) }
        it { is_expected_to_have_error_options(error_options) }
      end
    end

    describe ":spoofing_protection" do
      describe "detected vs declared type equivalence" do
        subject(:validator) { described_class.new(attributes: :dummy, with: :png, spoofing_protection: true) }

        it "accepts libmagic names that Marcel considers the same type" do
          expect(validator.send(:content_types_related?, "application/xml", "text/xml")).to be(true)
          expect(validator.send(:content_types_related?, "audio/mp4", "audio/x-m4a")).to be(true)
          expect(validator.send(:content_types_related?, "audio/aac", "audio/x-hx-aac-adts")).to be(true)
        end

        # See spec/support/spoofing.rb for where each pair comes from.
        describe "genuine uploads (same type, alias, or a less specific detected type)" do
          FixtureFiles::SPOOFING_GENUINE_PAIRS.each do |declared, detected|
            it "accepts #{detected} for a declared #{declared}" do
              expect(validator.send(:content_types_related?, declared, detected)).to be(true)
            end
          end
        end

        describe "more specific detected types (accepted on purpose)" do
          FixtureFiles::SPOOFING_DESCENDANT_PAIRS.each do |declared, detected|
            it "accepts #{detected} for a declared #{declared}" do
              expect(validator.send(:content_types_related?, declared, detected)).to be(true)
            end
          end
        end

        describe "siblings sharing a Marcel parent (accepted by 4.x)" do
          FixtureFiles::SPOOFING_SIBLING_PAIRS.each do |declared, detected|
            it "rejects #{detected} for a declared #{declared}" do
              expect(validator.send(:content_types_related?, declared, detected)).to be(false)
            end
          end
        end

        describe "unrelated types" do
          FixtureFiles::SPOOFING_UNRELATED_PAIRS.each do |declared, detected|
            it "rejects #{detected} for a declared #{declared}" do
              expect(validator.send(:content_types_related?, declared, detected)).to be(false)
            end
          end
        end

        it "ignores content type parameters" do
          expect(validator.send(:content_types_related?, "text/csv; charset=utf-8", "text/plain; charset=us-ascii")).to be(true)
          expect(validator.send(:content_types_related?, "text/csv; charset=utf-8", "text/x-php; charset=us-ascii")).to be(false)
        end

        it "resolves Marcel aliases when formatting human content types" do
          expect(validator.send(:content_type_to_human_format, "audio/x-aac")).to eq("AAC")
        end
      end

      context "when the protection is enabled (spoofing_protection: true option)" do
        let(:attribute) { :spoofing_protection }

        context "when the file is spoofed" do
          subject(:record) { model.public_send(attribute).attach(spoofed_file) and model }

          let(:spoofed_file) { spoofed_jpeg }
          let(:error_options) do
            {
              authorized_human_content_types: "JPG",
              content_type: "image/jpeg",
              human_content_type: "JPG",
              count: 1,
              detected_content_type: "text/plain",
              detected_human_content_type: "TXT",
              filename: spoofed_jpeg[:filename]
            }
          end

          it { is_expected_not_to_be_valid }
          it { is_expected_to_include_error_message("content_type_spoofed", error_options: error_options, validator: :content_type) }
          it { is_expected_to_have_error_options(error_options, validator: :content_type) }
        end

        context "when the file is empty" do
          subject(:record) { model.public_send(attribute).attach(empty_file) and model }

          let(:empty_file) { empty_io_file }

          let(:error_options) do
            {
              authorized_human_content_types: "JPG",
              content_type: "image/jpeg",
              human_content_type: "JPG",
              count: 1,
              detected_content_type: "inode/x-empty",
              detected_human_content_type: "EMPTY",
              filename: empty_file[:filename]
            }
          end

          it { is_expected_not_to_be_valid }
          it { is_expected_to_include_error_message("content_type_spoofed", error_options: error_options, validator: :content_type) }
          it { is_expected_to_have_error_options(error_options, validator: :content_type) }
        end

        context "when the file mime type is not identifiable" do
          subject(:record) { model.public_send(attribute).attach(not_identifiable_type) and model }

          let(:not_identifiable_type) { not_identifiable_io_file }

          let(:error_options) do
            {
              authorized_human_content_types: "JPG",
              content_type: "image/jpeg",
              human_content_type: "JPG",
              count: 1,
              detected_content_type: "text/plain",
              detected_human_content_type: "TXT",
              filename: not_identifiable_type[:filename]
            }
          end

          it { is_expected_not_to_be_valid }
          it { is_expected_to_include_error_message("content_type_spoofed", error_options: error_options, validator: :content_type) }
          it { is_expected_to_have_error_options(error_options, validator: :content_type) }
        end

        context "when the declared content_type is blank (identify: false)" do
          context "and the filename extension is authorized but the file is spoofed" do
            subject(:record) { model.public_send(attribute).attach(blank_type_spoofed) and model }

            let(:blank_type_spoofed) { spoofed_jpeg.merge(content_type: "", identify: false) }
            let(:error_options) do
              {
                authorized_human_content_types: "JPG",
                content_type: "",
                human_content_type: "",
                count: 1,
                detected_content_type: "text/plain",
                detected_human_content_type: "TXT",
                filename: spoofed_jpeg[:filename]
              }
            end

            it { is_expected_not_to_be_valid }
            it { is_expected_to_include_error_message("content_type_spoofed", error_options: error_options, validator: :content_type) }
            it { is_expected_to_have_error_options(error_options, validator: :content_type) }
          end

          context "and the file matches the filename-inferred type" do
            subject(:record) { model.public_send(attribute).attach(blank_type_genuine) and model }

            let(:blank_type_genuine) { jpeg_file.merge(content_type: "", identify: false) }

            it { is_expected_to_be_valid }
          end
        end

        # validates :text_csv_spoof, content_type: { with: :csv, spoofing_protection: true }
        context "when a file is a sibling of the declared type (a PHP script uploaded as CSV)" do
          subject(:record) { model.text_csv_spoof.attach(php_as_csv) and model }

          # identify: false keeps the declared type, like a direct upload.
          let(:php_as_csv) do
            { io: StringIO.new("<?php echo 'pwned'; ?>\n"), filename: "data.csv", content_type: "text/csv", identify: false }
          end

          it "reports the file as spoofed" do
            record.valid?

            expect(record.errors.details[:text_csv_spoof]).to include(a_hash_including(error: :content_type_spoofed, detected_content_type: "text/x-php"))
          end
        end

        describe "working with most common mime types" do
          most_common_mime_types.each do |common_mime_type|
            describe "'#{common_mime_type[:mime_type]}' file (.#{common_mime_type[:extension]})" do
              subject(:record) { model.public_send(attribute).attach(okay_file) and model }

              let(:media) { common_mime_type[:mime_type].split("/").first }
              let(:content) { common_mime_type[:extension].underscore }
              let(:attribute) { [ media, content, "spoof" ].join("_") } # e.g. image_jpeg_spoof
              let(:okay_file) do
                {
                  io: open_fixture(Rails.root.join("public", "most_common_mime_types", "example.#{common_mime_type[:extension]}")),
                  filename: "example.#{common_mime_type[:extension]}",
                  content_type: common_mime_type[:mime_type]
                }
              end

              it "identifies the mime type correctly (ie it is valid, an invalid identification will make it invalid)" do
                is_expected_to_be_valid
              end
            end
          end
        end

        # validates :many_spoofing_protection, content_type: :jpg
        context "with has_many_attached relationship" do
          let(:attribute) { :many_spoofing_protection }

          context "when the files are okay" do
            subject(:record) { model.public_send(attribute).attach(okay_files) and model }

            let(:okay_files) { [ okay_jpg_1, okay_jpg_2 ] }
            let(:okay_jpg_1) { create_blob_from_file(jpeg_file) }
            let(:okay_jpg_2) { create_blob_from_file(jpeg_file) }

            it { is_expected_to_be_valid }
          end

          context "when one of the file is spoofed" do
            subject(:record) { model.public_send(attribute).attach(files) and model }

            let(:files) { [ okay_jpg, spoofed_jpeg_file ] }
            let(:okay_jpg) { create_blob_from_file(jpeg_file) }
            let(:spoofed_jpeg_file) { create_blob_from_file(spoofed_jpeg) }
            let(:error_options) do
              {
                authorized_human_content_types: "JPG",
                content_type: "image/jpeg",
                human_content_type: "JPG",
                count: 1,
                detected_content_type: "text/plain",
                detected_human_content_type: "TXT",
                filename: spoofed_jpeg[:filename]
              }
            end

            it { is_expected_not_to_be_valid }
            it { is_expected_to_include_error_message("content_type_spoofed", error_options: error_options, validator: :content_type) }
            it { is_expected_to_have_error_options(error_options, validator: :content_type) }
          end
        end
      end

      context "when the attached file is missing from storage" do
        let(:attribute) { :spoofing_protection }
        let(:file_for_attachment_missing) { file_7ko_and_jpg }

        it_behaves_like "reports attachment_missing"
      end

      context "when the spoofing analysis fails (command timed out or produced no content type)" do
        subject(:record) { model.public_send(attribute).attach(jpeg_file) and model }

        let(:attribute) { :spoofing_protection }
        let(:error_options) do
          {
            authorized_human_content_types: "JPG",
            content_type: "image/jpeg",
            human_content_type: "JPG",
            count: 1,
            filename: jpeg_file[:filename]
          }
        end

        before do
          allow_any_instance_of(ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::File).to receive(:run_command).and_return( # rubocop:disable RSpec/AnyInstance
            ActiveStorageValidations::ASVCommandable::CommandResult.new(stdout: "", stderr: "", status: nil, timed_out: true)
          )
        end

        it { is_expected_not_to_be_valid }
        it { is_expected_to_include_error_message("content_type_analysis_failed", error_options: error_options, validator: :content_type) }
        it { is_expected_to_have_error_options(error_options, validator: :content_type) }

        it "does not report the file as spoofed" do
          record.valid?

          expect(record.errors.details[attribute].pluck(:error)).to eq([ :content_type_analysis_failed ])
        end
      end

      # End to end, with the real `file` / `magika` CLIs on real fixtures. See
      # spec/support/spoofing.rb for the expectations.
      describe "real uploads through each backend" do
        def self.media_for(type)
          ApplicationRecord.most_common_mime_types.find { |content_type| content_type[:type] == type.to_sym }.fetch(:media)
        end

        { file: "spoof", magika: "spoof_magika" }.each do |backend, suffix|
          describe "#{backend} backend", if: backend == :file || magika_cli_available? do
            magika_batch(Dir[Rails.root.join("public", "{most_common_mime_types,spoofed}", "*")]) if backend == :magika

            # validates :image_jpg_spoof(_magika), content_type: { with: :jpg, spoofing_protection: true / :magika }, …
            describe "genuine files of the most common formats" do
              most_common_mime_types.each do |common_mime_type|
                context "when uploading a .#{common_mime_type[:extension]} declared as #{common_mime_type[:mime_type]}" do
                  subject(:record) { model.public_send(attribute).attach(public_send(:"#{extension}_file")) and model }

                  let(:extension) { common_mime_type[:extension] }
                  let(:attribute) { :"#{self.class.media_for(extension)}_#{extension}_#{suffix}" }

                  if backend == :magika && FixtureFiles::MAGIKA_MISDETECTED_FIXTURES.include?(common_mime_type[:extension].to_sym)
                    # Magika 1.0 misidentifies it (prefer :file); newer models may not.
                    it "is valid or rejected as spoofed, never another error" do
                      record.valid?

                      expect(record.errors.details[attribute].pluck(:error)).to eq([]).or eq([ :content_type_spoofed ])
                    end
                  else
                    it { is_expected_to_be_valid }
                  end
                end
              end
            end

            describe "genuine files declared with another browser / OS content type" do
              FixtureFiles::BROWSER_DECLARED_CONTENT_TYPES.each do |extension, declared_types|
                declared_types.each do |declared_type|
                  context "when uploading a .#{extension} declared as #{declared_type}" do
                    subject(:record) { model.public_send(attribute).attach(public_send(:"#{extension}_file").merge(content_type: declared_type)) and model }

                    let(:attribute) { :"#{self.class.media_for(extension)}_#{extension}_#{suffix}" }

                    it { is_expected_to_be_valid }
                  end
                end
              end
            end

            # identify: false keeps the declared type, like a direct upload
            # (the blob is created from the client's content type).
            describe "spoofed files" do
              FixtureFiles::SPOOFED_FIXTURES.each do |fixture, rejected_claims|
                FixtureFiles::ALL_SPOOFING_CLAIMS.each do |claim|
                  context "when uploading #{fixture} as .#{claim}" do
                    subject(:record) { model.public_send(attribute).attach(spoofed_fixture(fixture, claim).merge(identify: false)) and model }

                    let(:attribute) { :"#{self.class.media_for(claim)}_#{claim}_#{suffix}" }

                    if rejected_claims.fetch(backend).include?(claim)
                      it "is rejected as spoofed" do
                        record.valid?

                        expect(record.errors.details[attribute].pluck(:error)).to eq([ :content_type_spoofed ])
                      end
                    else
                      it "is accepted (it really is that format, or a more specific kind of it)" do
                        is_expected_to_be_valid
                      end
                    end
                  end
                end
              end
            end
          end
        end
      end

      context "when the protection is enabled (spoofing_protection: :file option)" do
        let(:attribute) { :spoofing_protection_file }

        context "when the file is spoofed" do
          subject(:record) { model.public_send(attribute).attach(spoofed_file) and model }

          let(:spoofed_file) { spoofed_jpeg }

          it { is_expected_not_to_be_valid }
        end

        # a-chacon / #404
        context "when attaching a PDF with leading whitespace before %PDF" do
          subject(:record) { model.public_send(attribute).attach(pdf_file) and model }

          let(:attribute) { :spoofing_protection_pdf_file }
          let(:pdf_file) { pdf_leading_space_file }

          it { is_expected_not_to_be_valid }
        end
      end

      context "when the protection is enabled (spoofing_protection: :magika option)" do
        let(:attribute) { :spoofing_protection_magika }

        context "when the file is spoofed" do
          subject(:record) { model.public_send(attribute).attach(spoofed_file) and model }

          let(:spoofed_file) { spoofed_jpeg }
          let(:magika_json) do
            [
              {
                "result" => {
                  "status" => "ok",
                  "value" => {
                    "output" => { "mime_type" => "text/plain", "label" => "txt" },
                    "score" => 0.99
                  }
                }
              }
            ].to_json
          end

          before do
            allow_any_instance_of(ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::Magika).to receive(:run_command).and_return( # rubocop:disable RSpec/AnyInstance
              ActiveStorageValidations::ASVCommandable::CommandResult.new(
                stdout: magika_json,
                stderr: "",
                status: instance_double(Process::Status, success?: true),
                timed_out: false
              )
            )
          end

          it { is_expected_not_to_be_valid }
        end

        # a-chacon / #404 — Magika correctly identifies the PDF (unlike file/libmagic)
        context "when attaching a PDF with leading whitespace before %PDF", if: magika_cli_available? do
          subject(:record) { model.public_send(attribute).attach(pdf_file) and model }

          let(:attribute) { :spoofing_protection_pdf_magika }
          let(:pdf_file) { pdf_leading_space_file }

          it { is_expected_to_be_valid }
        end
      end

      describe "backend-aware content_type cache" do
        let(:attribute) { :spoofing_protection }
        let(:okay_file) { jpeg_file }
        let(:blob) { model.public_send(attribute).blob }

        before do
          model.public_send(attribute).attach(okay_file)
          model.save!
        end

        context "when validating again with the file backend" do
          it "reuses the cached analysis" do
            # rubocop:disable RSpec/AnyInstance -- analyzer created internally by the validator
            expect_any_instance_of(ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::File).not_to receive(:content_type)
            # rubocop:enable RSpec/AnyInstance
            expect(model).to be_valid
          end
        end

        context "when the blob only has legacy asv_content_type (no backend key)" do
          before do
            blob.metadata["custom"].delete("asv_content_type_backend")
            blob.save!
          end

          it "reuses the cached analysis for the file backend" do
            expect(blob.active_storage_validations_metadata).not_to have_key(:content_type_backend)
            # rubocop:disable RSpec/AnyInstance -- analyzer created internally by the validator
            expect_any_instance_of(ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::File).not_to receive(:content_type)
            # rubocop:enable RSpec/AnyInstance
            expect(model).to be_valid
          end
        end

        context "when validating the same blob with the magika backend" do
          let(:magika_model) { validator_test_class::Check.new }

          before { magika_model.spoofing_protection_magika.attach(blob) }

          context "and magika analysis succeeds" do
            it "re-analyzes with magika" do
              expect(blob.active_storage_validations_metadata[:content_type_backend]).to eq("file")
              # rubocop:disable RSpec/AnyInstance -- analyzer created internally by the validator
              expect_any_instance_of(ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::Magika).to receive(:content_type).once.and_return(
                { content_type: "image/jpeg", content_type_backend: "magika" }
              )
              # rubocop:enable RSpec/AnyInstance
              expect(magika_model).to be_valid
            end
          end

          context "and the blob was already analyzed with magika" do
            before do
              # rubocop:disable RSpec/AnyInstance -- analyzer created internally by the validator
              allow_any_instance_of(ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::Magika).to receive(:content_type).and_return(
                { content_type: "image/jpeg", content_type_backend: "magika" }
              )
              # rubocop:enable RSpec/AnyInstance
              magika_model.valid?
              magika_model.save!
            end

            it "reuses the cached magika analysis" do
              reloaded = validator_test_class::Check.find(magika_model.id)
              reloaded.spoofing_protection_magika.attach(blob)
              # rubocop:disable RSpec/AnyInstance -- analyzer created internally by the validator
              expect_any_instance_of(ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::Magika).not_to receive(:content_type)
              # rubocop:enable RSpec/AnyInstance
              expect(reloaded).to be_valid
            end
          end

          context "and magika analysis fails" do
            let(:file_content_type) { blob.active_storage_validations_metadata[:content_type] }

            before do
              # rubocop:disable RSpec/AnyInstance -- analyzer created internally by the validator
              allow_any_instance_of(ActiveStorageValidations::Analyzer::ContentTypeAnalyzer::Magika).to receive(:content_type).and_return(nil)
              # rubocop:enable RSpec/AnyInstance
            end

            it "fails closed without overwriting the file cache" do
              expect(blob.active_storage_validations_metadata[:content_type_backend]).to eq("file")
              expect(magika_model).not_to be_valid
              expect(blob.reload.active_storage_validations_metadata[:content_type]).to eq(file_content_type)
              expect(blob.active_storage_validations_metadata[:content_type_backend]).to eq("file")
            end
          end
        end
      end

      context "when the protection is disabled (default / spoofing_protection: false option)" do
        let(:attribute) { :no_spoofing_protection }

        context "when the file is spoofed" do
          subject(:record) { model.public_send(attribute).attach(spoofed_file) and model }

          let(:spoofed_file) { spoofed_jpeg }

          it { is_expected_to_be_valid }
        end
      end
    end
  end

  describe "Blob Metadata" do
    let(:attachable) do
      {
        io: open_fixture(Rails.root.join("public", "image_150x150.png")),
        filename: "image_150x150.png",
        content_type: "image/png"
      }
    end

    it_behaves_like "is performance optimized"
  end

  describe "Rails options" do
    it_behaves_like "works with all rails common validation options"
  end
end
