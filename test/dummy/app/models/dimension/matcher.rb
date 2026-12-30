# frozen_string_literal: true

# == Schema Information
#
# Table name: dimension_matchers
#
#  title      :string
#  id         :integer          not null, primary key
#  created_at :datetime         not null
#  updated_at :datetime         not null
#

class Dimension::Matcher < ApplicationRecord
  include Validatable

  has_one_attached :without_validator

  has_one_attached :custom_matcher
  validates :custom_matcher, dimension: { width: 150, height: 150 }

  %i[width height].each do |dimension|
    has_one_attached :"#{dimension}_exact"
    has_one_attached :"#{dimension}_in"
    has_one_attached :"#{dimension}_min"
    has_one_attached :"#{dimension}_max"
    validates :"#{dimension}_exact", dimension: { "#{dimension}": 150 }
    validates :"#{dimension}_in", dimension: { "#{dimension}": { in: 800..1200 } }
    has_one_attached :"#{dimension}_in_exclusive"
    validates :"#{dimension}_in_exclusive", dimension: { "#{dimension}": { in: 800...1200 } }
    validates :"#{dimension}_min", dimension: { "#{dimension}": { min: 800 } }
    validates :"#{dimension}_max", dimension: { "#{dimension}": { max: 1200 } }

    # Combinations
    has_one_attached :"#{dimension}_exact_with_message"
    has_one_attached :"#{dimension}_in_with_message"
    has_one_attached :"#{dimension}_min_with_message"
    has_one_attached :"#{dimension}_max_with_message"
    validates :"#{dimension}_exact_with_message", dimension: { "#{dimension}": 150, message: "Invalid dimensions." }
    validates :"#{dimension}_in_with_message", dimension: { "#{dimension}": { in: 800..1200 }, message: "Invalid dimensions." }
    validates :"#{dimension}_min_with_message", dimension: { "#{dimension}": { min: 800 }, message: "Invalid dimensions." }
    validates :"#{dimension}_max_with_message", dimension: { "#{dimension}": { max: 1200 }, message: "Invalid dimensions." }
  end

  %i[min max].each do |bound|
    has_one_attached :"#{bound}"
    validates :"#{bound}", dimension: { "#{bound}": { width: 800, height: 600 } }

    # Combinations
    has_one_attached :"#{bound}_with_message"
    validates :"#{bound}_with_message", dimension: { "#{bound}": { width: 800, height: 600 }, message: "Invalid dimensions." }
  end

  has_one_attached :allow_blank
  validates :allow_blank, dimension: { width: 150, height: 150 }, allow_blank: true

  has_one_attached :with_message
  has_one_attached :without_message
  validates :with_message, dimension: { width: 150, height: 150, message: "Custom message" }
  validates :without_message, dimension: { width: 150, height: 150 }

  has_one_attached :with_timeout
  validates :with_timeout, dimension: { width: 150, height: 150, timeout: 5.seconds }

  has_one_attached :with_context_symbol
  validates :with_context_symbol, dimension: { width: 150, height: 150 }, on: :update
  has_one_attached :with_context_array
  validates :with_context_array, dimension: { width: 150, height: 150 }, on: %i[update custom]
  has_one_attached :with_several_validators_and_contexts
  validates :with_several_validators_and_contexts, dimension: { width: 150, height: 150 }, on: :update
  validates :with_several_validators_and_contexts, dimension: { width: 150, height: 150 }, on: :custom

  if Rails.gem_version >= Gem::Version.new("8.0.0")
    has_one_attached :with_except_on_symbol
    validates :with_except_on_symbol, dimension: { width: 150, height: 150 }, except_on: :update
    has_one_attached :with_except_on_create
    validates :with_except_on_create, dimension: { width: 150, height: 150 }, except_on: :create
    has_one_attached :with_except_on_array
    validates :with_except_on_array, dimension: { width: 150, height: 150 }, except_on: %i[update custom]
    has_one_attached :with_several_validators_and_except_on
    validates :with_several_validators_and_except_on, dimension: { width: 150, height: 150 }, except_on: :update
    validates :with_several_validators_and_except_on, dimension: { width: 150, height: 150 }, except_on: :custom
  end

  has_one_attached :as_instance
  validates :as_instance, dimension: { width: 150, height: 150 }

  has_one_attached :validatable_different_error_messages
  validates :validatable_different_error_messages, dimension: { width: 150, message: "Custom message 1" }, if: :title_is_quo_vadis?
  validates :validatable_different_error_messages, dimension: { width: 150, message: "Custom message 2" }, if: :title_is_american_psycho?

  has_one_attached :failure_message
  validates :failure_message, dimension: { width: 150, height: 150 }
  has_one_attached :failure_message_when_negated
  validates :failure_message_when_negated, dimension: { width: 150, height: 150 }

  # Combinations
  has_one_attached :width_and_height_exact
  has_one_attached :width_and_height_exact_with_message
  validates :width_and_height_exact, dimension: { width: 150, height: 150 }
  validates :width_and_height_exact_with_message, dimension: { width: 150, height: 150, message: "Invalid dimensions." }

  has_one_attached :width_and_height_in
  has_one_attached :width_and_height_in_with_message
  validates :width_and_height_in, dimension: { width: { in: 800..1200 }, height: { in: 600..900 } }
  validates :width_and_height_in_with_message, dimension: { width: { in: 800..1200 }, height: { in: 600..900 }, message: "Invalid dimensions." }

  has_one_attached :width_and_height_min_max
  has_one_attached :width_and_height_min_max_with_message
  validates :width_and_height_min_max, dimension: { width: { min: 800, max: 1200 }, height: { min: 600, max: 900 } }
  validates :width_and_height_min_max_with_message, dimension: { width: { min: 800, max: 1200 }, height: { min: 600, max: 900 }, message: "Invalid dimensions." }

  # Min bounds above the 2000px ceiling the matcher used to assume
  has_one_attached :large_width_min_and_height_min
  has_one_attached :large_height_min_and_width_min
  validates :large_width_min_and_height_min, dimension: { width: { min: 2048 }, height: { min: 100 } }
  validates :large_height_min_and_width_min, dimension: { width: { min: 100 }, height: { min: 2048 } }

  # Both axes bounded: single-axis chains probe the other axis within its bounds
  has_one_attached :both_axes_bounded
  validates :both_axes_bounded, dimension: { width: { min: 200, max: 500 }, height: { min: 100, max: 300 } }
  has_one_attached :both_axes_bounded_proc
  validates :both_axes_bounded_proc, dimension: { width: ->(_record) { { in: 200..500 } }, height: { max: ->(_record) { 300 } } }
  has_one_attached :both_axes_min_max
  validates :both_axes_min_max, dimension: { min: { width: 200, height: 100 }, max: { width: 500, height: 300 } }
  has_one_attached :both_axes_min_max_proc
  validates :both_axes_min_max_proc, dimension: { min: ->(_record) { { width: 200, height: 100 } }, max: { width: ->(_record) { 500 }, height: ->(_record) { 300 } } }

  # 1px max: matcher max-1 probe would be 0px (media_metadata_missing)
  has_one_attached :width_max_one
  has_one_attached :height_max_one
  validates :width_max_one, dimension: { width: { max: 1 } }
  validates :height_max_one, dimension: { height: { max: 1 } }

  # 0px min: matcher min probe would be 0px (media_metadata_missing)
  has_one_attached :width_min_zero
  has_one_attached :height_min_zero
  validates :width_min_zero, dimension: { width: { min: 0 } }
  validates :height_min_zero, dimension: { height: { min: 0 } }
  has_one_attached :min_zero
  has_one_attached :min_zero_proc
  validates :min_zero, dimension: { min: { width: 0, height: 0 } }
  validates :min_zero_proc, dimension: { width: { min: ->(_record) { 0 } }, height: { min: ->(_record) { 0 } } }

  # 1px lower bounds: the smallest probe (1px) passes, as with a 0px min
  has_one_attached :one_pixel_min
  has_one_attached :one_pixel_min_proc
  has_one_attached :one_pixel_size
  has_one_attached :one_pixel_in
  has_one_attached :one_pixel_exact
  validates :one_pixel_min, dimension: { width: { min: 1 }, height: { min: 1 } }
  validates :one_pixel_min_proc, dimension: { width: { min: ->(_record) { 1 } }, height: { min: ->(_record) { 1 } } }
  validates :one_pixel_size, dimension: { min: { width: 1, height: 1 } }
  validates :one_pixel_in, dimension: { width: { in: 1..5 }, height: { in: 1..5 } }
  validates :one_pixel_exact, dimension: { width: 1, height: 1 }
end
