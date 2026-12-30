# frozen_string_literal: true

require "rails_helper"

# A record's saved files are validated on every save, like any other attribute:
# has_many_attached only validated them when a file was added, so a condition
# or a bound that changed afterwards was never checked.
RSpec.describe "Validating the files of a saved record" do
  %i[one many].each do |kind|
    describe "has_#{kind}_attached" do
      subject(:record) { klass.find(klass.create!(title: "Draft", files: files).id) }

      let(:files) { kind == :one ? image_150x150_file : [ image_150x150_file ] }
      let(:condition) { -> { title == "Published" } }
      let(:content_type) { :png }
      let(:klass) do
        condition = self.condition
        content_type = self.content_type
        stub_const("SavedFilesCheck", Class.new(ApplicationRecord) do
          self.table_name = "projects"
          def self.name = "SavedFilesCheck"

          public_send(:"has_#{kind}_attached", :files)
          validates :files, dimension: { width: 500 }, content_type: content_type, if: condition
        end)
      end

      it { is_expected_to_be_valid }

      context "when the condition of the validators becomes true" do
        before { record.title = "Published" }

        it "validates the saved files" do
          record.valid?

          expect(record.errors.map(&:type)).to eq([ :dimension_width_not_equal_to ])
        end

        context "with another content type" do
          let(:content_type) { :jpg }

          it "validates the saved files" do
            record.valid?

            expect(record.errors.map(&:type)).to eq([ :content_type_invalid ])
          end
        end

        context "when only changed files are validated (README)" do
          let(:condition) { -> { title == "Published" && attachment_changes.key?("files") } }

          it { is_expected_to_be_valid }

          it "validates a new file" do
            record.files = files

            expect(record).not_to be_valid
          end
        end

        context "when a saved file is missing from the storage" do
          before do
            ActiveStorage::Attachment.where(record_id: record.id, name: "files").each do |attachment|
              attachment.blob.update_column(:metadata, {})
              attachment.blob.service.delete(attachment.blob.key)
            end
          end

          it "reports it" do
            record.valid?

            expect(record.errors.map(&:type)).to include(:attachment_missing)
          end
        end
      end
    end
  end
end
