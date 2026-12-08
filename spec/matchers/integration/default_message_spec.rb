# frozen_string_literal: true

require "rails_helper"
require "active_storage_validations/matchers"

# `#with_message` also matches the message an error renders when the validator
# declares no `message:` (the gem's translation), as a String or a Regexp:
# README's own example is
# `validate_size_of(:avatar).less_than(50.kilobytes).with_message(/must be less than 50 KB/)`.
RSpec.describe "Matchers #with_message on a validator without a custom message" do
  include ActiveStorageValidations::Matchers

  {
    "validate_size_of" => [ Size::Matcher, -> { validate_size_of(:less_than).less_than(2.kilobytes) }, /file size must be less than 2 KB/ ],
    "validate_total_size_of" => [ TotalSize::Matcher, -> { validate_total_size_of(:less_than).less_than(2.kilobytes) }, /total file size must be less than 2 KB/ ],
    "validate_duration_of" => [ Duration::Matcher, -> { validate_duration_of(:less_than).less_than(2.seconds) }, /duration must be less than 2 seconds/ ],
    "validate_pages_of" => [ Pages::Matcher, -> { validate_pages_of(:less_than).less_than(2) }, /page count must be less than 2/ ],
    "validate_content_type_of" => [ ContentType::Matcher, -> { validate_content_type_of(:allowing_one).allowing(:png).rejecting(:gif) }, /has an invalid content type \(authorized content type is PNG\)/ ],
    "validate_dimensions_of" => [ Dimension::Matcher, -> { validate_dimensions_of(:width_exact).width(150) }, /width must be equal to 150 pixels/ ],
    "validate_aspect_ratio_of" => [ AspectRatio::Matcher, -> { validate_aspect_ratio_of(:allowing_one_square).allowing(:square) }, /must be square/ ],
    "validate_limits_of" => [ Limit::Matcher, -> { validate_limits_of(:min_max).min(1).max(5) }, /must have between 1 and 5 files/ ],
    "validate_processable_file_of" => [ ProcessableFile::Matcher, -> { validate_processable_file_of(:processable) }, "is not identified as a valid media file" ],
    "validate_attached_of" => [ Attached::Matcher, -> { validate_attached_of(:required) }, /blank/ ],
    # Each bound chain probes its own side.
    "validate_duration_of#greater_than" => [ Duration::Matcher, -> { validate_duration_of(:greater_than).greater_than(7.seconds) }, /duration must be greater than 7 seconds/ ],
    "validate_pages_of#equal_to" => [ Pages::Matcher, -> { validate_pages_of(:custom_matcher).equal_to(5) }, /page count must be equal to 5/ ],
    "validate_dimensions_of#height" => [ Dimension::Matcher, -> { validate_dimensions_of(:height_exact).height(150) }, /height must be equal to 150 pixels/ ],
    "validate_dimensions_of#width_min" => [ Dimension::Matcher, -> { validate_dimensions_of(:width_min).width_min(800) }, /width must be greater than or equal to 800 pixels/ ],
    "validate_dimensions_of#width_max" => [ Dimension::Matcher, -> { validate_dimensions_of(:width_max).width_max(1200) }, /width must be less than or equal to 1200 pixels/ ],
    "validate_dimensions_of#height_min" => [ Dimension::Matcher, -> { validate_dimensions_of(:height_min).height_min(800) }, /height must be greater than or equal to 800 pixels/ ],
    "validate_dimensions_of#height_max" => [ Dimension::Matcher, -> { validate_dimensions_of(:height_max).height_max(1200) }, /height must be less than or equal to 1200 pixels/ ],
    # Each ratio is rejected by a different probe shape.
    "validate_aspect_ratio_of(:portrait)" => [ AspectRatio::Matcher, -> { validate_aspect_ratio_of(:allowing_one_portrait).allowing(:portrait) }, /must be portrait/ ],
    "validate_aspect_ratio_of(:landscape)" => [ AspectRatio::Matcher, -> { validate_aspect_ratio_of(:allowing_one_landscape).allowing(:landscape) }, /must be landscape/ ],
    "validate_aspect_ratio_of(several)" => [ AspectRatio::Matcher, -> { validate_aspect_ratio_of(:allowing_several).allowing(:square, :portrait) }, /has an invalid aspect ratio/ ]
  }.each do |matcher_name, (klass, build_matcher, default_message)|
    describe matcher_name do
      context "with the default message" do
        subject(:configured_matcher) { instance_exec(&build_matcher).with_message(default_message) }

        it { expect(configured_matcher.matches?(klass)).to be(true) }
      end

      context "with another message" do
        subject(:configured_matcher) { instance_exec(&build_matcher).with_message(/is not the message of this validator/) }

        it { expect(configured_matcher.matches?(klass)).to be(false) }
      end
    end
  end
end
