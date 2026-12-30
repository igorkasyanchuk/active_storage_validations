# frozen_string_literal: true

require "rails_helper"

# The saved files of a has_many_attached are validated on every save. They are
# loaded once for all the validators of the attribute (attachments, then
# blobs), not with a query per validator or per file.
RSpec.describe "Validating a saved record without new files" do
  subject(:record) { klass.find(saved_record.id) }

  let(:klass) { Integration::Validator::WithoutNewFile }
  let(:saved_record) do
    klass.create!(
      images: [ image_150x150_file ],
      documents: [ pdf_5_pages_file ],
      videos: [ video_with_audio_file ],
      audios: [ audio_file ]
    )
  end

  before { record }

  def queries_during
    queries = []
    subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
      queries << payload[:sql] unless payload[:name] == "SCHEMA"
    end
    yield
    queries
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
  end

  it { is_expected_to_be_valid }

  it "loads the attachments and the blobs of each attribute once" do
    attributes = klass.reflect_on_all_attachments.map(&:name)

    expect(queries_during { record.valid? }.size).to eq(attributes.size * 2)
  end

  it "does not query a blob per file" do
    record.images.attach([ image_150x150_file, image_150x150_file ])
    reloaded = klass.find(record.id)

    expect(queries_during { reloaded.valid? }.size).to eq(klass.reflect_on_all_attachments.size * 2)
  end

  it "does not query a second time" do
    record.valid?

    expect(queries_during { record.valid? }).to be_empty
  end

  context "with :allow_blank" do
    let(:klass) { Integration::Validator::WithoutNewFileAllowBlank }
    let(:saved_record) { klass.create!(images: [ image_150x150_file ]) }

    it "keeps Active Model's blank check" do
      expect(queries_during { record.valid? }.size).to eq(3)
    end
  end
end
