# frozen_string_literal: true

RSpec.shared_examples "checks if is a valid active storage attribute" do
  context "when the passed model attribute does not exist" do
    subject(:configured_matcher) { matcher }

    let(:model_attribute) { :not_present_in_model }

    it { is_expected_not_to_match_for(klass) }
  end

  # Errors were looked up under the String: none was ever found.
  context "when the attribute name is a String" do
    it "matches like with a Symbol" do
      attributes = klass.reflect_on_all_attachments.map(&:name).select do |name|
        klass.validators_on(name).one? && klass.validators_on(name).first.options.keys.none? { |option| option.in?(%i[on except_on]) }
      end
      verdicts = [ :itself, :to_s ].map { |cast| attributes.map { |name| described_class.new(name.public_send(cast)).matches?(klass) } }

      expect(verdicts.first).to eq(verdicts.last)
    end
  end

  context "when the passed model attribute has no validator of the matcher type" do
    subject(:configured_matcher) { matcher }

    let(:model_attribute) { :without_validator }

    it { is_expected_not_to_match_for(klass) }
  end

  context "when the passed model attribute is not an active storage attribute" do
    subject(:configured_matcher) { matcher }

    let(:model_attribute) { :title }

    it { is_expected_not_to_match_for(klass) }
  end
end
