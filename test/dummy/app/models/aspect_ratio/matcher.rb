# frozen_string_literal: true

# == Schema Information
#
# Table name: aspect_ratio_matchers
#
#  title      :string
#  id         :integer          not null, primary key
#  created_at :datetime         not null
#  updated_at :datetime         not null
#

class AspectRatio::Matcher < ApplicationRecord
  include Validatable

  has_one_attached :without_validator

  has_one_attached :custom_matcher
  validates :custom_matcher, aspect_ratio: :square

  ActiveStorageValidations::AspectRatioValidator::NAMED_ASPECT_RATIOS.each do |aspect_ratio|
    has_one_attached :"allowing_one_#{aspect_ratio}"
    validates :"allowing_one_#{aspect_ratio}", aspect_ratio: aspect_ratio
  end

  has_one_attached :allowing_several
  validates :allowing_several, aspect_ratio: [ :square, :portrait ]

  has_one_attached :allowing_one_is_x_y
  validates :allowing_one_is_x_y, aspect_ratio: :is_16_9
  has_one_attached :allowing_one_is_1_2
  validates :allowing_one_is_1_2, aspect_ratio: :is_1_2

  %i[a_series a_series_portrait a_series_landscape].each do |a_series_ratio|
    has_one_attached :"allowing_one_#{a_series_ratio}"
    validates :"allowing_one_#{a_series_ratio}", aspect_ratio: a_series_ratio
  end

  has_one_attached :allow_blank
  validates :allow_blank, aspect_ratio: :square, allow_blank: true

  has_one_attached :with_message
  validates :with_message, aspect_ratio: { with: :square, message: "Custom message" }

  has_one_attached :with_timeout
  validates :with_timeout, aspect_ratio: { with: :square, timeout: 5.seconds }

  has_one_attached :with_context_symbol
  validates :with_context_symbol, aspect_ratio: :square, on: :update
  has_one_attached :with_context_array
  validates :with_context_array, aspect_ratio: :square, on: %i[update custom]
  has_one_attached :with_several_validators_and_contexts
  validates :with_several_validators_and_contexts, aspect_ratio: :square, on: :update
  validates :with_several_validators_and_contexts, aspect_ratio: :square, on: :custom

  if Rails.gem_version >= Gem::Version.new("8.0.0")
    has_one_attached :with_except_on_symbol
    validates :with_except_on_symbol, aspect_ratio: :square, except_on: :update
    has_one_attached :with_except_on_create
    validates :with_except_on_create, aspect_ratio: :square, except_on: :create
    has_one_attached :with_except_on_array
    validates :with_except_on_array, aspect_ratio: :square, except_on: %i[update custom]
    has_one_attached :with_several_validators_and_except_on
    validates :with_several_validators_and_except_on, aspect_ratio: :square, except_on: :update
    validates :with_several_validators_and_except_on, aspect_ratio: :square, except_on: :custom
  end

  has_one_attached :as_instance
  validates :as_instance, aspect_ratio: :square

  has_one_attached :validatable_different_error_messages
  validates :validatable_different_error_messages, aspect_ratio: { with: :portrait, message: "Custom message 1" }, if: :title_is_quo_vadis?
  validates :validatable_different_error_messages, aspect_ratio: { with: :square, message: "Custom message 2" }, if: :title_is_american_psycho?

  has_one_attached :failure_message
  validates :failure_message, aspect_ratio: :square
  has_one_attached :failure_message_when_negated
  validates :failure_message_when_negated, aspect_ratio: :square

  # Combinations
  has_one_attached :allowing_one_with_message
  validates :allowing_one_with_message, aspect_ratio: { with: :portrait, message: "Not authorized aspect ratio." }
end
