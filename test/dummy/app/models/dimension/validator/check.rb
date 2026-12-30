# frozen_string_literal: true

# == Schema Information
#
# Table name: dimension_validator_checks
#
#  id         :integer          not null, primary key
#  created_at :datetime         not null
#  updated_at :datetime         not null
#

class Dimension::Validator::Check < ApplicationRecord
  %w[width height].each do |dimension|
    has_one_attached :"#{dimension}"
    has_one_attached :"#{dimension}_min"
    has_one_attached :"#{dimension}_max"
    has_one_attached :"#{dimension}_min_max"
    has_one_attached :"#{dimension}_in"
    validates :"#{dimension}", dimension: { "#{dimension}": 500 }
    validates :"#{dimension}_min", dimension: { "#{dimension}": { min: 500 } }
    validates :"#{dimension}_max", dimension: { "#{dimension}": { max: 500 } }
    validates :"#{dimension}_min_max", dimension: { "#{dimension}": { min: 400, max: 600 } }
    validates :"#{dimension}_in", dimension: { "#{dimension}": { in: 400..600 } }
    has_one_attached :"#{dimension}_in_exclusive"
    validates :"#{dimension}_in_exclusive", dimension: { "#{dimension}": { in: 400...600 } }

    has_one_attached :"#{dimension}_proc"
    has_one_attached :"#{dimension}_min_proc"
    has_one_attached :"#{dimension}_max_proc"
    has_one_attached :"#{dimension}_min_max_proc"
    has_one_attached :"#{dimension}_in_proc"
    validates :"#{dimension}_proc", dimension: { "#{dimension}": ->(record) { 500 } }
    validates :"#{dimension}_min_proc", dimension: { "#{dimension}": { min: ->(record) { 500 } } }
    validates :"#{dimension}_max_proc", dimension: { "#{dimension}": { max: ->(record) { 500 } } }
    validates :"#{dimension}_min_max_proc", dimension: { "#{dimension}": { min: ->(record) { 400 }, max: ->(record) { 600 } } }
    validates :"#{dimension}_in_proc", dimension: { "#{dimension}": { in: ->(record) { 400..600 } } }
  end

  %w[min max].each do |bound|
    has_one_attached :"#{bound}"
    validates :"#{bound}", dimension: { "#{bound}": { width: 500, height: 500 } }

    has_one_attached :"#{bound}_proc"
    validates :"#{bound}_proc", dimension: { "#{bound}": ->(record) { { width: 500, height: 500 } } }

    has_one_attached :"#{bound}_nested_proc"
    validates :"#{bound}_nested_proc", dimension: { "#{bound}": { width: ->(record) { 500 }, height: ->(record) { 500 } } }
  end

  has_one_attached :min_max
  validates :min_max, dimension: { min: { width: 400, height: 500 }, max: { width: 600, height: 700 } }
  has_one_attached :min_max_proc
  validates :min_max_proc, dimension: { min: ->(record) { { width: 400, height: 500 } }, max: ->(record) { { width: 600, height: 700 } } }

  # Integration tests
  has_one_attached :width_height_exact
  validates :width_height_exact, dimension: { width: 600, height: 600 }
  has_one_attached :width_height_in
  validates :width_height_in, dimension: { width: { in: 550..750 }, height: { in: 550..750 } }
  has_one_attached :width_in_height_max
  validates :width_in_height_max, dimension: { width: { in: 100..200 }, height: { max: 300 } }
  has_one_attached :min_max_both_violable
  validates :min_max_both_violable, dimension: { min: { width: 600, height: 100 }, max: { width: 650, height: 300 } }

  # Proc results are checked like static options
  has_one_attached :width_proc_misspelled_hash
  validates :width_proc_misspelled_hash, dimension: { width: ->(_record) { { minimum: 1000 } } }
  has_one_attached :width_proc_range
  validates :width_proc_range, dimension: { width: ->(_record) { 100..1000 } }
  has_one_attached :width_in_proc_integer
  validates :width_in_proc_integer, dimension: { width: { in: ->(_record) { 500 } } }
  has_one_attached :min_proc_integer
  validates :min_proc_integer, dimension: { min: ->(_record) { 100 } }
  has_one_attached :width_proc_nil
  validates :width_proc_nil, dimension: { width: ->(_record) { nil } }
  has_one_attached :min_proc_range
  validates :min_proc_range, dimension: { min: ->(_record) { 800..600 } }
  has_one_attached :min_proc_incomplete
  validates :min_proc_incomplete, dimension: { min: ->(_record) { { width: 800 } } }
  has_one_attached :min_proc_nil
  validates :min_proc_nil, dimension: { min: ->(_record) { nil }, max: { width: 200, height: ->(_record) { nil } } }
  has_one_attached :width_in_proc_endless
  validates :width_in_proc_endless, dimension: { width: { in: ->(_record) { 600.. } } }
  has_one_attached :width_proc_frozen_hash
  validates :width_proc_frozen_hash, dimension: { width: ->(_record) { { in: 100..140 }.freeze } }
  has_one_attached :width_min_proc_nil
  validates :width_min_proc_nil, dimension: { width: { min: ->(_record) { nil }, max: 100 } }

  # Edge cases
  has_one_attached :with_invalid_media_file
  validates :with_invalid_media_file, dimension: { width: 150, height: 150 }
  has_one_attached :with_pdf_file
  validates :with_pdf_file, dimension: { width: 150, height: 150 }

  has_one_attached :width_max_zero
  validates :width_max_zero, dimension: { width: { max: 0 } }
  has_one_attached :width_max_zero_proc
  validates :width_max_zero_proc, dimension: { width: { max: ->(_record) { 0 } } }
end
