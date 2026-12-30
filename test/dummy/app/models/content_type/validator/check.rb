# frozen_string_literal: true

# == Schema Information
#
# Table name: content_type_validator_checks
#
#  id         :integer          not null, primary key
#  created_at :datetime         not null
#  updated_at :datetime         not null
#

class ContentType::Validator::Check < ApplicationRecord
  def self.example_for(type, several: false)
    case type
    when "symbol"
      several ? [ :png, :gif ] : :png
    when "string"
      several ? [ "png", "image/gif" ] : "png"
    when "regex"
      several ? [ /\Aimage\/.*\z/, /\Afile\/.*\z/ ] : /\Aimage\/.*\z/
    end
  end

  %w[symbol string regex].each do |type|
    has_one_attached :"with_#{type}"
    has_one_attached :"with_#{type}_proc"
    validates :"with_#{type}", content_type: self.example_for(type)
    validates :"with_#{type}_proc", content_type: ->(record) { self.example_for(type) }

    has_one_attached :"in_#{type.pluralize}"
    has_one_attached :"in_#{type.pluralize}_proc"
    validates :"in_#{type.pluralize}", content_type: example_for(type, several: true)
    validates :"in_#{type.pluralize}_proc", content_type: ->(record) { example_for(type, several: true) }
  end

  most_common_mime_types.reject { |common_mime_type| common_mime_type[:type] == :ogv } # issue with ogv
                        .each do |content_type|
    has_one_attached :"#{content_type[:media]}_#{content_type[:type]}"
    validates :"#{content_type[:media]}_#{content_type[:type]}",
              content_type: content_type[:type]
    has_one_attached :"#{content_type[:media]}_#{content_type[:type]}_spoof"
    validates :"#{content_type[:media]}_#{content_type[:type]}_spoof",
              content_type: { with: content_type[:type], spoofing_protection: true }
    has_one_attached :"#{content_type[:media]}_#{content_type[:type]}_spoof_magika"
    validates :"#{content_type[:media]}_#{content_type[:type]}_spoof_magika",
              content_type: { with: content_type[:type], spoofing_protection: :magika }
  end
  has_one_attached :video_ogv
  validates :video_ogv, content_type: [ "video/theora" ]
  has_one_attached :video_ogv_spoof
  validates :video_ogv_spoof, content_type: { with: "video/theora", spoofing_protection: true }
  has_one_attached :video_ogv_spoof_magika
  validates :video_ogv_spoof_magika, content_type: { with: "video/theora", spoofing_protection: :magika }

  has_one_attached :content_type_with_parameter
  validates :content_type_with_parameter, content_type: :rar

  # Marcel resolves an upload of these to another type (canonical type, kept
  # parameters, lowercase): the rule must be resolved the same way. The last
  # two are also only Marcel types with their parameters / capitals
  has_one_attached :alias_flac
  validates :alias_flac, content_type: "audio/x-flac"
  has_one_attached :alias_msaccess
  validates :alias_msaccess, content_type: "application/x-msaccess"
  has_one_attached :format_parameter
  validates :format_parameter, content_type: "application/dita+xml;format=map"
  has_one_attached :capitalized_type
  validates :capitalized_type, content_type: "application/vnd.ms-visio.drawing.macroEnabled.12"
  has_one_attached :duplicate_types
  validates :duplicate_types, content_type: [ :jpg, :jpeg, "image/jpeg" ]
  has_one_attached :media_types
  validates :media_types, content_type: [ :mp3, :m4a, :mov, :mpg ]
  has_one_attached :wildcard
  validates :wildcard, content_type: "image/*"
  has_one_attached :wildcard_and_type
  validates :wildcard_and_type, content_type: [ "image/*", :pdf ]
  has_one_attached :nested_static_list
  validates :nested_static_list, content_type: [ %i[png gif], :pdf ]

  has_one_attached :spoofing_protection
  has_one_attached :spoofing_protection_file
  has_one_attached :spoofing_protection_magika
  has_one_attached :spoofing_protection_pdf_file
  has_one_attached :spoofing_protection_pdf_magika
  has_one_attached :no_spoofing_protection
  has_one_attached :with_empty_proc
  validates :spoofing_protection, content_type: { with: :jpg, spoofing_protection: true }
  validates :spoofing_protection_file, content_type: { with: :jpg, spoofing_protection: :file }
  validates :spoofing_protection_magika, content_type: { with: :jpg, spoofing_protection: :magika }
  validates :spoofing_protection_pdf_file, content_type: { with: :pdf, spoofing_protection: :file }
  validates :spoofing_protection_pdf_magika, content_type: { with: :pdf, spoofing_protection: :magika }
  validates :no_spoofing_protection, content_type: :jpg
  validates :with_empty_proc, content_type: ->(_record) { [] }
  has_many_attached :many_spoofing_protection
  validates :many_spoofing_protection, content_type: { with: :jpg, spoofing_protection: true }
end
