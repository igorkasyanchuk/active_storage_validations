# frozen_string_literal: true

require "rails_helper"

RSpec.shared_examples "dimension matcher does not match when lower value than lower range bound" do
  let(:lower_than_lower_range_bound_value) { matcher_method.match?(/_between/) ? 150..200 : 150 }

  context "when provided with a lower width than the lower range bound width specified in the model validations" do
    subject(:configured_matcher) { matcher.public_send(matcher_method, lower_than_lower_range_bound_value) }

    it { is_expected_not_to_match_for(klass) }
  end
end

RSpec.shared_examples "dimension matcher does not match when value equal to lower range bound" do
  let(:lower_range_bound_value) { matcher_method.match?(/_between/) ? 800..1000 : 800 }

  context "when provided with the exact lower range bound width specified in the model validations" do
    subject(:configured_matcher) { matcher.public_send(matcher_method, lower_range_bound_value) }

    it { is_expected_not_to_match_for(klass) }
  end
end

RSpec.shared_examples "dimension matcher does not match when value equal to higher range bound" do
  let(:higher_range_bound_value) { matcher_method.match?(/_between/) ? 1200..1500 : 1200 }

  context "when provided with the exact higher range bound width specified in the model validations" do
    subject(:configured_matcher) { matcher.public_send(matcher_method, higher_range_bound_value) }

    it { is_expected_not_to_match_for(klass) }
  end
end

RSpec.shared_examples "dimension matcher does not match when higher value than higher range bound" do
  let(:higher_than_higher_range_bound_value) { matcher_method.match?(/_between/) ? 9999..10000 : 9999 }

  context "when provided with a higher width than the higher range bound width specified in the model validations" do
    subject(:configured_matcher) { matcher.public_send(matcher_method, higher_than_higher_range_bound_value) }

    it { is_expected_not_to_match_for(klass) }
  end
end

RSpec.shared_examples "dimension matcher does not match with any values" do
  it_behaves_like "dimension matcher does not match when lower value than lower range bound"
  it_behaves_like "dimension matcher does not match when value equal to lower range bound"
  it_behaves_like "dimension matcher does not match when value equal to higher range bound"
  it_behaves_like "dimension matcher does not match when higher value than higher range bound"
end

RSpec.shared_examples "dimension matcher only match when exact value" do
  context "when provided with a lower width than the width specified in the model validations" do
    subject(:configured_matcher) { matcher.public_send(matcher_method, 1) }

    it { is_expected_not_to_match_for(klass) }
  end

  context "when provided with a value one below the value specified in the model validations" do
    subject(:configured_matcher) { matcher.public_send(matcher_method, validator_value - 1) }

    it { is_expected_not_to_match_for(klass) }
  end

  context "when provided with the exact width specified in the model validations" do
    subject(:configured_matcher) { matcher.public_send(matcher_method, validator_value) }

    it { is_expected_to_match_for(klass) }
  end

  context "when provided with a value one above the value specified in the model validations" do
    subject(:configured_matcher) { matcher.public_send(matcher_method, validator_value + 1) }

    it { is_expected_not_to_match_for(klass) }
  end

  context "when provided with a higher width than the width specified in the model validations" do
    subject(:configured_matcher) { matcher.public_send(matcher_method, 9999) }

    it { is_expected_not_to_match_for(klass) }
  end
end

RSpec.shared_examples "dimension matcher only match when exact values" do
  %i[width height].each do |dimension|
    context "when provided with a lower #{dimension} than the #{dimension} specified in the model validations" do
      subject(:configured_matcher) do
        matcher.width(dimension == :width ? 1 : 150)
        matcher.height(dimension == :height ? 1 : 150)
      end

      it { is_expected_not_to_match_for(klass) }
    end
  end

  context "when provided with the exact width and height specified in the model validations" do
    subject(:configured_matcher) do
      matcher.width(150)
      matcher.height(150)
    end

    it { is_expected_to_match_for(klass) }
  end

  %i[width height].each do |dimension|
    context "when provided with a higher #{dimension} than the #{dimension} specified in the model validations" do
      subject(:configured_matcher) do
        matcher.width(dimension == :width ? 9999 : 150)
        matcher.height(dimension == :height ? 9999 : 150)
      end

      it { is_expected_not_to_match_for(klass) }
    end
  end
end

RSpec.describe ActiveStorageValidations::Matchers::DimensionValidatorMatcher do
  let(:klass) { Dimension::Matcher }
  let(:matcher) { described_class.new(model_attribute) }

  it_behaves_like "checks if is a valid active storage attribute"
  it_behaves_like "checks if is valid"
  it_behaves_like "has custom matcher"
  it_behaves_like "has valid rspec message methods"
  it_behaves_like "works with both instance and class"


  describe "#validate_dimensions_of" do
    it_behaves_like "has custom matcher"
  end

  %i[width height].each do |dimension|
    describe "##{dimension}" do
      let(:matcher_method) { dimension }

      context "when used on a #{dimension} exact validator (e.g. dimension: { #{dimension}: 150 })" do
        let(:model_attribute) { :"#{dimension}_exact" }
        let(:validator_value) { 150 }

        it_behaves_like "dimension matcher only match when exact value"
      end

      context "when used on a #{dimension} in validator (e.g. dimension: { #{dimension}: { in: 800..1200 } })" do
        let(:model_attribute) { :"#{dimension}_in" }

        it_behaves_like "dimension matcher does not match with any values"
      end

      context "when used on a #{dimension} min validator (e.g. dimension: { #{dimension}: { min: 800 } })" do
        let(:model_attribute) { :"#{dimension}_min" }

        it_behaves_like "dimension matcher does not match with any values"
      end

      context "when used on a #{dimension} max validator (e.g. dimension: { #{dimension}: { max: 1200 } })" do
        let(:model_attribute) { :"#{dimension}_max" }

        it_behaves_like "dimension matcher does not match with any values"
      end
    end

    describe "##{dimension}_between" do
      let(:matcher_method) { :"#{dimension}_between" }

      context "when used on a #{dimension} exact validator (e.g. dimension: { #{dimension}: 150 })" do
        let(:model_attribute) { :width_exact }
        let(:validator_value) { 150 }

        it_behaves_like "dimension matcher does not match with any values"
      end

      context "when used on a #{dimension} in validator (e.g. dimension: { #{dimension}: { in: 800..1200 } })" do
        let(:model_attribute) { :"#{dimension}_in" }

        context "when provided with the exact lower #{dimension} specified in the model validations" do
          context "and the exact higher #{dimension} specified in the model validations" do
            subject(:configured_matcher) { matcher.public_send(:"#{dimension}_between", 800..1200) }

            it { is_expected_to_match_for(klass) }
          end

          context "and a lower #{dimension} than the higher #{dimension} specified in the model validations" do
            subject(:configured_matcher) { matcher.public_send(:"#{dimension}_between", 800..1000) }

            it { is_expected_not_to_match_for(klass) }
          end

          context "and a higher #{dimension} than the higher #{dimension} specified in the model validations" do
            subject(:configured_matcher) { matcher.public_send(:"#{dimension}_between", 800..9999) }

            it { is_expected_not_to_match_for(klass) }
          end
        end

        context "when provided with the exact higher #{dimension} specified in the model validations" do
          context "and the exact lowder #{dimension} specified in the model validations" do
            subject(:configured_matcher) { matcher.public_send(:"#{dimension}_between", 800..1200) }

            it { is_expected_to_match_for(klass) }
          end

          context "and a lower #{dimension} than the lower #{dimension} specified in the model validations" do
            subject(:configured_matcher) { matcher.public_send(:"#{dimension}_between", 1..1200) }

            it { is_expected_not_to_match_for(klass) }
          end

          context "and a higher #{dimension} than the lower #{dimension} specified in the model validations" do
            subject(:configured_matcher) { matcher.public_send(:"#{dimension}_between", 1000..1200) }

            it { is_expected_not_to_match_for(klass) }
          end
        end
      end

      context "when used on an exclusive #{dimension} in validator (e.g. dimension: { #{dimension}: { in: 800...1200 } })" do
        let(:model_attribute) { :"#{dimension}_in_exclusive" }

        context "when provided with the exclusive range specified in the model validations" do
          subject(:configured_matcher) { matcher.public_send(:"#{dimension}_between", 800...1200) }

          it { is_expected_to_match_for(klass) }
        end
      end

      context "when the matcher uses an exclusive range against an inclusive #{dimension} in validator" do
        subject(:configured_matcher) { matcher.public_send(:"#{dimension}_between", 800...1200) }

        let(:model_attribute) { :"#{dimension}_in" }

        it { is_expected_not_to_match_for(klass) }
      end

      context "when used on a #{dimension} min validator (e.g. dimension: { #{dimension}: { min: 1200 } })" do
        let(:model_attribute) { :"#{dimension}_min" }

        it_behaves_like "dimension matcher does not match with any values"
      end

      context "when used on a #{dimension} max validator (e.g. dimension: { #{dimension}: { max: 1200 } })" do
        let(:model_attribute) { :"#{dimension}_max" }

        it_behaves_like "dimension matcher does not match with any values"
      end
    end

    describe "##{dimension}_min" do
      let(:matcher_method) { :"#{dimension}_min" }

      context "when used on a #{dimension} exact validator (e.g. dimension: { #{dimension}: 150 })" do
        let(:model_attribute) { :"#{dimension}_exact" }

        it_behaves_like "dimension matcher does not match with any values"
      end

      context "when used on a #{dimension} in validator (e.g. dimension: { #{dimension}: { in: 800..1200 } })" do
        let(:model_attribute) { :"#{dimension}_in" }
        let(:validator_lower_range_bound_value) { 800 }

        it_behaves_like "dimension matcher does not match when lower value than lower range bound"

        context "when provided with the exact lower range bound #{dimension} specified in the model validations" do
          subject(:configured_matcher) { matcher.public_send(matcher_method, validator_lower_range_bound_value) }

          it { is_expected_to_match_for(klass) }
        end

        it_behaves_like "dimension matcher does not match when value equal to higher range bound"
        it_behaves_like "dimension matcher does not match when higher value than higher range bound"
      end

      context "when used on a #{dimension} min validator (e.g. dimension: { #{dimension}: { min: 800 } })" do
        let(:model_attribute) { :"#{dimension}_min" }
        let(:validator_value) { 800 }

        it_behaves_like "dimension matcher only match when exact value"
      end

      context "when used on a #{dimension} min validator of 0px" do
        subject(:configured_matcher) { matcher.public_send(matcher_method, 0) }

        let(:model_attribute) { :"#{dimension}_min_zero" }

        it { is_expected_to_match_for(klass) }
      end

      context "when matching #{dimension}_min(0) against a #{dimension} min: 800 validator" do
        subject(:configured_matcher) { matcher.public_send(matcher_method, 0) }

        let(:model_attribute) { :"#{dimension}_min" }

        it { is_expected_not_to_match_for(klass) }
      end

      %i[min_zero min_zero_proc].each do |attribute|
        context "when matching #{dimension}_min(0) against the #{attribute} validator" do
          subject(:configured_matcher) { matcher.public_send(matcher_method, 0) }

          let(:model_attribute) { attribute }

          it { is_expected_to_match_for(klass) }
        end
      end

      %i[one_pixel_min one_pixel_min_proc one_pixel_size one_pixel_in one_pixel_exact].each do |attribute|
        context "when matching #{dimension}_min(0) against the #{attribute} validator" do
          subject(:configured_matcher) { matcher.public_send(matcher_method, 0) }

          let(:model_attribute) { attribute }

          it { is_expected_not_to_match_for(klass) }
        end
      end

      # No lower bound accepts the smallest size, as 4.1 matched.
      context "when matching #{dimension}_min(0) against a #{dimension} max-only validator" do
        subject(:configured_matcher) { matcher.public_send(matcher_method, 0) }

        let(:model_attribute) { :"#{dimension}_max" }

        it { is_expected_to_match_for(klass) }
      end

      context "when used on a #{dimension} max validator (e.g. dimension: { #{dimension}: { max: 1200 } })" do
        let(:model_attribute) { :"#{dimension}_max" }

        it_behaves_like "dimension matcher does not match with any values"
      end
    end

    describe "##{dimension}_max" do
      let(:matcher_method) { :"#{dimension}_max" }

      context "when used on a #{dimension} exact validator (e.g. dimension: { #{dimension}: 150 })" do
        let(:model_attribute) { :"#{dimension}_exact" }

        it_behaves_like "dimension matcher does not match with any values"
      end

      context "when used on a #{dimension} in validator (e.g. dimension: { #{dimension}: { in: 800..1200 } })" do
        let(:model_attribute) { :"#{dimension}_in" }
        let(:validator_higher_range_bound_value) { 1200 }

        it_behaves_like "dimension matcher does not match when lower value than lower range bound"
        it_behaves_like "dimension matcher does not match when value equal to lower range bound"

        context "when provided with the exact higher range bound #{dimension} specified in the model validations" do
          subject(:configured_matcher) { matcher.public_send(matcher_method, validator_higher_range_bound_value) }

          it { is_expected_to_match_for(klass) }
        end

        it_behaves_like "dimension matcher does not match when higher value than higher range bound"
      end

      context "when used on a #{dimension} min validator (e.g. dimension: { #{dimension}: { min: 800 } })" do
        let(:model_attribute) { :"#{dimension}_min" }

        it_behaves_like "dimension matcher does not match with any values"
      end

      context "when used on a #{dimension} max validator (e.g. dimension: { #{dimension}: { max: 1200 } })" do
        let(:model_attribute) { :"#{dimension}_max" }
        let(:validator_value) { 1200 }

        it_behaves_like "dimension matcher only match when exact value"
      end

      context "when used on a #{dimension} max validator of 1px" do
        subject(:configured_matcher) { matcher.public_send(matcher_method, 1) }

        let(:model_attribute) { :"#{dimension}_max_one" }

        it { is_expected_to_match_for(klass) }
      end
    end
  end

  describe "#allow_blank" do
    it_behaves_like "works with allow_blank"
  end

  describe "#with_message" do
    it_behaves_like "works with custom message"
  end

  describe "#on" do
    it_behaves_like "works with context"
  end

  describe "#except_on" do
    it_behaves_like "works with except_on"
  end

  describe "#timeout" do
    it_behaves_like "works with timeout"
  end

  describe "Combinations" do
    %i[width height].each do |dimension|
      describe "##{dimension} + #with_message" do
        let(:dimension_matcher_method) { dimension }
        let(:model_attribute) { :"#{dimension}_exact_with_message" }

        context "when used on a #{dimension} exact with message validator (e.g. dimension: { #{dimension}: 150, message: 'Invalid dimensions.' })" do
          context "and when provided with the exact #{dimension} and message specified in the model validations" do
            subject(:configured_matcher) do
              matcher.public_send(dimension_matcher_method, 150)
              matcher.with_message("Invalid dimensions.")
            end

            it { is_expected_to_match_for(klass) }
          end
        end
      end

      describe "##{dimension}_between + #with_message" do
        let(:dimension_matcher_method) { :"#{dimension}_between" }
        let(:model_attribute) { :"#{dimension}_in_with_message" }

        context "when used on a #{dimension} in with message validator (e.g. dimension: { #{dimension}: { in: 800..1200 }, message: 'Invalid dimensions.' })" do
          context "and when provided with the exact #{dimension} range and message specified in the model validations" do
            subject(:configured_matcher) do
              matcher.public_send(dimension_matcher_method, 800..1200)
              matcher.with_message("Invalid dimensions.")
            end

            it { is_expected_to_match_for(klass) }
          end
        end
      end

      describe "##{dimension}_min + #with_message" do
        let(:dimension_matcher_method) { :"#{dimension}_min" }
        let(:model_attribute) { :"#{dimension}_min_with_message" }

        context "when used on a #{dimension} min with message validator (e.g. dimension: { #{dimension}: { min: 800 }, message: 'Invalid dimensions.' })" do
          context "and when provided with the min #{dimension} and message specified in the model validations" do
            subject(:configured_matcher) do
              matcher.public_send(dimension_matcher_method, 800)
              matcher.with_message("Invalid dimensions.")
            end

            it { is_expected_to_match_for(klass) }
          end
        end
      end

      describe "##{dimension}_max + #with_message" do
        let(:dimension_matcher_method) { :"#{dimension}_max" }
        let(:model_attribute) { :"#{dimension}_max_with_message" }

        context "when used on a #{dimension} max with message validator (e.g. dimension: { #{dimension}: { max: 1200 }, message: 'Invalid dimensions.' })" do
          context "and when provided with the max #{dimension} and message specified in the model validations" do
            subject(:configured_matcher) do
              matcher.public_send(dimension_matcher_method, 1200)
              matcher.with_message("Invalid dimensions.")
            end

            it { is_expected_to_match_for(klass) }
          end
        end
      end
    end

    %i[min max].each do |bound|
      describe "#width_#{bound} + #height_#{bound}" do
        let(:model_attribute) { :"#{bound}" }

        context "when provided with both lower width and height than the width and height specified in the model validations" do
          subject(:configured_matcher) do
            matcher.public_send(:"width_#{bound}", 1)
            matcher.public_send(:"height_#{bound}", 1)
          end

          it { is_expected_not_to_match_for(klass) }
        end

        %i[width height].each do |dimension|
          context "when provided with a lower #{dimension} than the #{dimension} specified in the model validations" do
            subject(:configured_matcher) do
              matcher.public_send(:"width_#{bound}", dimension == :width ? 1 : 800)
              matcher.public_send(:"height_#{bound}", dimension == :height ? 1 : 600)
            end

            it { is_expected_not_to_match_for(klass) }
          end
        end

        context "when provided with the exact width and height specified in the model validations" do
          subject(:configured_matcher) do
            matcher.public_send(:"width_#{bound}", 800)
            matcher.public_send(:"height_#{bound}", 600)
          end

          it { is_expected_to_match_for(klass) }
        end

        %i[width height].each do |dimension|
          context "when provided with a higher #{dimension} than the #{dimension} specified in the model validations" do
            subject(:configured_matcher) do
              matcher.public_send(:"width_#{bound}", dimension == :width ? 9999 : 800)
              matcher.public_send(:"height_#{bound}", dimension == :height ? 9999 : 600)
            end

            it { is_expected_not_to_match_for(klass) }
          end
        end

        context "when provided with both higher width and height than the width and height specified in the model validations" do
          subject(:configured_matcher) do
            matcher.public_send(:"width_#{bound}", 9999)
            matcher.public_send(:"height_#{bound}", 9999)
          end

          it { is_expected_not_to_match_for(klass) }
        end
      end

      describe "#width_#{bound} + #height_#{bound} + #with_message" do
        let(:model_attribute) { :"#{bound}_with_message" }

        context "when provided with the exact width and height specified in the model validations" do
          context "and when provided with the message specified in the model validations" do
            subject(:configured_matcher) do
              matcher.public_send(:"width_#{bound}", 800)
              matcher.public_send(:"height_#{bound}", 600)
              matcher.with_message("Invalid dimensions.")
            end

            it { is_expected_to_match_for(klass) }
          end
        end
      end
    end

    describe "#width + #height" do
      context "when used on a width exact and height exact validator (e.g. dimension: { width: 150, height: 150 })" do
        let(:model_attribute) { :width_and_height_exact }

        it_behaves_like "dimension matcher only match when exact values"
      end
    end

    describe "#width + #height + #with_message" do
      let(:model_attribute) { :width_and_height_exact_with_message }

      context "when used on a width exact and height exact with message validator (e.g. dimension: { width: 150, height: 150, message: 'Invalid dimensions.' })" do
        context "and when provided with the exact width, height and message specified in the model validations" do
          subject(:configured_matcher) do
            matcher.width(150)
            matcher.height(150)
            matcher.with_message("Invalid dimensions.")
          end

          it { is_expected_to_match_for(klass) }
        end
      end
    end

    describe "#width_between + #height_between" do
      let(:model_attribute) { :width_and_height_in }

      context "when provided with the width and height ranges specified in the model validations" do
        subject(:configured_matcher) do
          matcher.width_between(800..1200)
          matcher.height_between(600..900)
        end

        it { is_expected_to_match_for(klass) }

        context "when used on a width and height min max validator (e.g. dimension: { width: { min: 800, max: 1200 }, height: { min: 600, max: 900 } })" do
          let(:model_attribute) { :width_and_height_min_max }

          it { is_expected_to_match_for(klass) }
        end
      end
    end

    describe "#width_between + #height_between + #with_message" do
      let(:model_attribute) { :width_and_height_in_with_message }

      context "when provided with the exact width and height ranges specified in the model validations" do
        context "and when provided with the message specified in the model validations" do
          subject(:configured_matcher) do
            matcher.width_between(800..1200)
            matcher.height_between(600..900)
            matcher.with_message("Invalid dimensions.")
          end

          it { is_expected_to_match_for(klass) }
        end
      end
    end

    describe "#width_min + #width_max + #height_min + #height_max" do
      let(:model_attribute) { :width_and_height_min_max }

      context "when provided with the width and height min max specified in the model validations" do
        subject(:configured_matcher) do
          matcher.width_min(800)
          matcher.width_max(1200)
          matcher.height_min(600)
          matcher.height_max(900)
        end

        it { is_expected_to_match_for(klass) }
      end
    end

    describe "#width_min + #height_min" do
      context "when used on a validator with a width min above 2000px (e.g. dimension: { width: { min: 2048 }, height: { min: 100 } })" do
        let(:model_attribute) { :large_width_min_and_height_min }

        context "when provided with the exact width and height min specified in the model validations" do
          subject(:configured_matcher) do
            matcher.width_min(2048)
            matcher.height_min(100)
          end

          it { is_expected_to_match_for(klass) }
        end

        context "when provided with a lower height min than the height min specified in the model validations" do
          subject(:configured_matcher) do
            matcher.width_min(2048)
            matcher.height_min(50)
          end

          it { is_expected_not_to_match_for(klass) }
        end
      end

      context "when used on a validator with a height min above 2000px (e.g. dimension: { width: { min: 100 }, height: { min: 2048 } })" do
        let(:model_attribute) { :large_height_min_and_width_min }

        context "when provided with the exact width and height min specified in the model validations" do
          subject(:configured_matcher) do
            matcher.width_min(100)
            matcher.height_min(2048)
          end

          it { is_expected_to_match_for(klass) }
        end

        context "when provided with a lower width min than the width min specified in the model validations" do
          subject(:configured_matcher) do
            matcher.width_min(50)
            matcher.height_min(2048)
          end

          it { is_expected_not_to_match_for(klass) }
        end
      end
    end

    describe "single-axis chains on a validator bounding both axes" do
      # validates :both_axes_bounded, dimension: { width: { min: 200, max: 500 }, height: { min: 100, max: 300 } }
      # validates :both_axes_bounded_proc, dimension: { width: ->(_record) { { in: 200..500 } }, height: { max: ->(_record) { 300 } } }
      # validates :both_axes_min_max, dimension: { min: { width: 200, height: 100 }, max: { width: 500, height: 300 } }
      %i[both_axes_bounded both_axes_bounded_proc both_axes_min_max both_axes_min_max_proc].each do |attribute|
        context "with :#{attribute}" do
          let(:model_attribute) { attribute }

          {
            width_min: 200, width_max: 500, width_between: 200..500
          }.each do |chain, value|
            context "when provided with ##{chain}" do
              subject(:configured_matcher) { matcher.public_send(chain, value) }

              it { is_expected_to_match_for(klass) }
            end
          end

          context "when provided with #height_max" do
            subject(:configured_matcher) { matcher.height_max(300) }

            it { is_expected_to_match_for(klass) }
          end

          context "when provided with a wrong #width_min" do
            subject(:configured_matcher) { matcher.width_min(150) }

            it { is_expected_not_to_match_for(klass) }
          end
        end
      end

      context "with :both_axes_bounded and #height_min" do
        subject(:configured_matcher) { matcher.height_min(100) }

        let(:model_attribute) { :both_axes_bounded }

        it { is_expected_to_match_for(klass) }
      end
    end
  end
end
