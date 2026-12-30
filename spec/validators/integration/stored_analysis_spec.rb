# frozen_string_literal: true

require "rails_helper"

# The first validation of a file the gem never analyzed (attached before its
# validator, or before the gem) stores the analysis on the blob. Active Storage
# touches the records of an updated blob: a record with a lock_version could
# not be saved after its own validation (ActiveRecord::StaleObjectError).
RSpec.describe "Storing the analysis of a saved file" do
  # validates :width_max, dimension: { width: { max: 500 } }
  subject(:record) { Dimension::Validator::Check.find(saved_record.id) }

  let(:saved_record) do
    Dimension::Validator::Check.new.tap do |model|
      model.width_max.attach(image_150x150_file)
      model.save!
      model.width_max.blob.update_column(:metadata, {})
    end
  end

  it "does not touch the record" do
    expect { record.valid? }.not_to change { Dimension::Validator::Check.find(record.id).updated_at }
    expect(record.width_max.blob.reload.active_storage_validations_metadata).to include("width" => 150)
  end
end
