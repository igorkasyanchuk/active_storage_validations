# frozen_string_literal: true

require "rails_helper"

RSpec.shared_examples "limit matcher only match when exact value" do
  context "when provided with a lower file count than the bound file count specified in the model validations" do
    subject(:configured_matcher) { matcher.public_send(matcher_method, 1) }

    it { is_expected_not_to_match_for(klass) }
  end

  context "when provided with the exact bound file count specified in the model validations" do
    subject(:configured_matcher) { matcher.public_send(matcher_method, validator_value) }

    it { is_expected_to_match_for(klass) }
  end

  context "when provided with a higher file count than the bound file count specified in the model validations" do
    subject(:configured_matcher) { matcher.public_send(matcher_method, 9) }

    it { is_expected_not_to_match_for(klass) }
  end
end

RSpec.describe ActiveStorageValidations::Matchers::LimitValidatorMatcher do
  let(:klass) { Limit::Matcher }
  let(:matcher) { described_class.new(model_attribute) }

  it_behaves_like "checks if is a valid active storage attribute"
  it_behaves_like "checks if is valid"
  it_behaves_like "has custom matcher"
  it_behaves_like "has valid rspec message methods"
  it_behaves_like "works with both instance and class"


  describe "#validate_limits_of" do
    it_behaves_like "has custom matcher"
  end

  %i[min max].each do |bound|
    describe "##{bound}" do
      let(:matcher_method) { bound }

      context "when used on a limit validator using :#{bound} (e.g. limit: { #{bound}: 3 })" do
        let(:model_attribute) { bound }
        let(:validator_value) { 3 }

        it_behaves_like "limit matcher only match when exact value"
      end
    end
  end

  describe "#min" do
    context "when the bound is 0" do
      subject(:configured_matcher) { matcher.min(0) }

      let(:model_attribute) { :min_zero }

      it { is_expected_to_match_for(klass) }
    end

    context "when matching min(0) against a min: 3 validator" do
      subject(:configured_matcher) { matcher.min(0) }

      let(:model_attribute) { :min }

      it { is_expected_not_to_match_for(klass) }
    end

    # No lower bound accepts 0 files, as 4.1 matched.
    context "when matching min(0) against a max-only validator" do
      subject(:configured_matcher) { matcher.min(0) }

      let(:model_attribute) { :max }

      it { is_expected_to_match_for(klass) }
    end
  end

  # A bound one off the validator's is caught by probing the bound itself.
  describe "bounds one off the validator's" do
    context "when matching min(2) against a min: 3 validator" do
      subject(:configured_matcher) { matcher.min(2) }

      let(:model_attribute) { :min }

      it { is_expected_not_to_match_for(klass) }
    end

    context "when matching max(4) against a max: 3 validator" do
      subject(:configured_matcher) { matcher.max(4) }

      let(:model_attribute) { :max }

      it { is_expected_not_to_match_for(klass) }
    end

    context "when matching min(2) against a validator requiring exactly 2 files" do
      subject(:configured_matcher) { matcher.min(2) }

      let(:model_attribute) { :exact_count }

      it { is_expected_not_to_match_for(klass) }
    end

    context "when matching min(2).max(2) against a validator requiring exactly 2 files" do
      subject(:configured_matcher) { matcher.min(2).max(2) }

      let(:model_attribute) { :exact_count }

      it { is_expected_to_match_for(klass) }
    end

    context "when matching max(2) against a validator requiring exactly 2 files" do
      subject(:configured_matcher) { matcher.max(2) }

      let(:model_attribute) { :exact_count }

      it { is_expected_not_to_match_for(klass) }
    end
  end

  describe "#allow_blank" do
    it_behaves_like "works with allow_blank"
  end

  describe "#with_message" do
    it_behaves_like "works with custom message"

    context "without #min nor #max" do
      subject(:configured_matcher) { matcher.with_message("Custom message") }

      let(:model_attribute) { :with_message }

      it { is_expected_to_raise_error(ArgumentError, "#with_message needs #min or #max") }
    end
  end

  describe "#on" do
    it_behaves_like "works with context"
  end

  describe "#except_on" do
    it_behaves_like "works with except_on"
  end

  describe "Combinations" do
    describe "#min + #max + #allow_blank" do
      let(:model_attribute) { :allow_blank }

      context "when used on a limit validator with :min, :max and :allow_blank" do
        subject(:configured_matcher) do
          matcher.min(1).max(5).allow_blank
        end

        it { is_expected_to_match_for(klass) }
      end
    end

    describe "#min + #max + #allow_blank + #with_message" do
      # validates :allow_blank_with_message, limit: { min: 1, max: 3, message: "Invalid limits." }, allow_blank: true
      # 0 files is skipped by allow_blank: the message is probed with max + 1 files
      subject(:configured_matcher) { matcher.min(1).max(3).allow_blank.with_message("Invalid limits.") }

      let(:model_attribute) { :allow_blank_with_message }

      it { is_expected_to_match_for(klass) }
    end

    # No file count the validator rejects: the declared message is compared.
    describe "#with_message without #min or #max" do
      subject(:configured_matcher) { matcher.with_message("Invalid limits.") }

      let(:model_attribute) { :min_with_message }

      it "raises a clear error" do
        expect { configured_matcher.matches?(klass) }.to raise_error(
          ArgumentError, "#with_message needs #min or #max to build a file count the validator rejects"
        )
      end
    end

    describe "#with_message without a count to probe" do
      context "with #min(0) (validates :min_zero_with_message, limit: { min: 0, max: 2, message: \"Invalid limits.\" })" do
        let(:model_attribute) { :min_zero_with_message }

        context "when the message is the declared one" do
          subject(:configured_matcher) { matcher.min(0).with_message("Invalid limits.") }

          it { is_expected_to_match_for(klass) }
        end

        context "when the message is another one" do
          subject(:configured_matcher) { matcher.min(0).with_message("Wrong message") }

          it { is_expected_not_to_match_for(klass) }
        end
      end

      context "with #min(1) and #allow_blank (0 files is skipped)" do
        subject(:configured_matcher) { matcher.min(1).allow_blank.with_message("Wrong message") }

        let(:model_attribute) { :allow_blank_with_message }

        it { is_expected_not_to_match_for(klass) }
      end
    end

    describe "#max(0)" do
      # validates :max_zero, limit: { max: 0 }
      let(:model_attribute) { :max_zero }

      context "when used on a limit validator with max: 0" do
        subject(:configured_matcher) { matcher.max(0) }

        it { is_expected_to_match_for(klass) }
      end

      context "when used on a limit validator with a higher max" do
        subject(:configured_matcher) { matcher.max(0) }

        let(:model_attribute) { :min_max }

        it { is_expected_not_to_match_for(klass) }
      end
    end

    describe "#min + #max" do
      let(:model_attribute) { :min_max }

      context "when used on a limit validator with :min and :max (e.g. limit: { min: 1 , max: 5 })" do
        context "and when provided with the :min and :max values specified in the model validations" do
          subject(:configured_matcher) do
            matcher.public_send(:min, 1)
            matcher.public_send(:max, 5)
          end

          it { is_expected_to_match_for(klass) }
        end
      end
    end

    describe "#min + #with_message" do
      let(:model_attribute) { :min_with_message }

      context "when used on a :min with :message validator (e.g. limit: { min: 1 , message: 'Invalid limits.' })" do
        context "and when provided with the :min file count and :message specified in the model validations" do
          subject(:configured_matcher) do
            matcher.public_send(:min, 1)
            matcher.with_message("Invalid limits.")
          end

          it { is_expected_to_match_for(klass) }
        end
      end
    end

    describe "#max + #with_message" do
      let(:model_attribute) { :max_with_message }

      context "when used on a :max with :message validator (e.g. limit: { max: 5 , message: 'Invalid limits.' })" do
        context "and when provided with the :max and :message specified in the model validations" do
          subject(:configured_matcher) do
            matcher.public_send(:max, 5)
            matcher.with_message("Invalid limits.")
          end

          it { is_expected_to_match_for(klass) }
        end
      end
    end
  end
end
