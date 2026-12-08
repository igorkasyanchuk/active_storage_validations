# frozen_string_literal: true

# == Schema Information
#
# Table name: aspect_ratio_validator_checks
#
#  id         :integer          not null, primary key
#  created_at :datetime         not null
#  updated_at :datetime         not null
#

class AspectRatio::Validator::Check < ApplicationRecord
  %i[square portrait landscape].each do |named_aspect_ratio|
    has_one_attached :"with_#{named_aspect_ratio}"
    has_one_attached :"with_#{named_aspect_ratio}_proc"
    validates :"with_#{named_aspect_ratio}", aspect_ratio: named_aspect_ratio
    validates :"with_#{named_aspect_ratio}_proc", aspect_ratio: ->(record) { named_aspect_ratio }
  end
  has_one_attached :with_regex
  has_one_attached :with_regex_proc
  validates :with_regex, aspect_ratio: :is_16_9
  validates :with_regex_proc, aspect_ratio: :is_16_9

  # Edge cases
  has_one_attached :with_invalid_media_file
  validates :with_invalid_media_file, aspect_ratio: :square
  has_one_attached :with_pdf_file
  validates :with_pdf_file, aspect_ratio: :square

  has_one_attached :in_aspect_ratios
  has_one_attached :in_aspect_ratios_proc
  validates :in_aspect_ratios, aspect_ratio: %i[square portrait is_16_9]
  validates :in_aspect_ratios_proc, aspect_ratio: ->(record) { %i[square portrait is_16_9] }

  # ISO 216 A-series (1:√2)
  %i[a_series a_series_portrait a_series_landscape].each do |a_series_ratio|
    has_one_attached :"with_#{a_series_ratio}"
    validates :"with_#{a_series_ratio}", aspect_ratio: a_series_ratio
  end

  # A ratio written as a String
  has_one_attached :with_regex_string
  validates :with_regex_string, aspect_ratio: "is_16_9"

  # 4.x accepts every file when the list is empty (5.0 fails closed).
  has_one_attached :empty_list
  validates :empty_list, aspect_ratio: { in: [] }
  has_one_attached :empty_list_proc
  validates :empty_list_proc, aspect_ratio: ->(record) { [] }
end
