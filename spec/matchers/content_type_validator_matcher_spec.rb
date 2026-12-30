# frozen_string_literal: true

require "rails_helper"

RSpec.describe ActiveStorageValidations::Matchers::ContentTypeValidatorMatcher do
  let(:klass) { ContentType::Matcher }
  let(:matcher) { described_class.new(model_attribute) }

  it_behaves_like "checks if is a valid active storage attribute"
  it_behaves_like "checks if is valid"
  it_behaves_like "has custom matcher"
  it_behaves_like "has valid rspec message methods"
  it_behaves_like "works with both instance and class"


  describe "#validate_content_type_of" do
    it_behaves_like "has custom matcher"
  end

  describe "#allowing" do
    describe "one" do
      let(:model_attribute) { :allowing_one }
      let(:allowed_type) { "image/png" }

      context "when provided with the allowed type" do
        subject(:configured_matcher) { matcher.allowing(allowed_type) }

        it { is_expected_to_match_for(klass) }
      end

      context "when provided with something that is not a valid type" do
        subject(:configured_matcher) { matcher.allowing(not_valid_type) }

        let(:not_valid_type) { "not_valid" }

        it { is_expected_not_to_match_for(klass) }
      end
    end

    describe "several" do
      let(:model_attribute) { :allowing_several }
      let(:allowed_types) { [ "image/png", "image/gif" ] }
      let(:not_allowed_types) { [ "video/x-matroska", "application/pdf" ] }

      describe "usage" do
        describe "splatting the array" do
          subject(:configured_matcher) { matcher.allowing(*allowed_types) }

          it { is_expected_to_match_for(klass) }
        end

        describe "passing the array" do
          subject(:configured_matcher) { matcher.allowing(allowed_types) }

          it { is_expected_to_match_for(klass) }
        end
      end

      context "when provided with the allowed types" do
        subject(:configured_matcher) { matcher.allowing(*allowed_types) }

        it { is_expected_to_match_for(klass) }
      end

      context "when provided with only allowed types but not all types" do
        subject(:configured_matcher) { matcher.allowing(allowed_types.sample) }

        it { is_expected_to_match_for(klass) }
      end

      context "when provided with allowed and not allowed types" do
        subject(:configured_matcher) { matcher.allowing(allowed_types.sample, not_allowed_types.sample) }

        it { is_expected_not_to_match_for(klass) }
      end

      context "when provided with only not allowed types" do
        subject(:configured_matcher) { matcher.allowing(*not_allowed_types) }

        it { is_expected_not_to_match_for(klass) }
      end

      context "when provided with something that is not a valid type" do
        subject(:configured_matcher) { matcher.allowing(not_valid_type) }

        let(:not_valid_type) { "not_valid" }

        it { is_expected_not_to_match_for(klass) }
      end
    end

    describe "several through regex" do
      let(:model_attribute) { :allowing_several_through_regex }
      let(:some_allowed_types) { [ "image/png", "image/gif" ] }
      let(:not_allowed_types) { [ "video/x-matroska", "application/pdf" ] }

      context "when provided with only allowed types but not all types" do
        subject(:configured_matcher) { matcher.allowing(*some_allowed_types) }

        it { is_expected_to_match_for(klass) }
      end

      context "when provided with allowed and not allowed types" do
        subject(:configured_matcher) { matcher.allowing(some_allowed_types.sample, not_allowed_types.sample) }

        it { is_expected_not_to_match_for(klass) }
      end

      context "when provided with only not allowed types" do
        subject(:configured_matcher) { matcher.allowing(*not_allowed_types) }

        it { is_expected_not_to_match_for(klass) }
      end

      context "when provided with something that is not a valid type" do
        subject(:configured_matcher) { matcher.allowing(not_valid_type) }

        let(:not_valid_type) { "not_valid" }

        it { is_expected_not_to_match_for(klass) }
      end
    end

    describe "Edge cases" do
      context "when the passed content_type is a symbol (e.g. :png)" do
        let(:model_attribute) { :allowing_symbol }
        let(:allowed_type) { :png }

        context "when provided with the allowed type" do
          subject(:configured_matcher) { matcher.allowing(allowed_type) }

          it { is_expected_to_match_for(klass) }
        end
      end

      context "when the content_type only exists with its parameters (e.g. 'application/dita+xml;format=map')" do
        let(:model_attribute) { :parameterized_type }

        context "when provided with that type" do
          subject(:configured_matcher) { matcher.allowing("application/dita+xml;format=map") }

          it { is_expected_to_match_for(klass) }
        end

        context "when rejecting that type" do
          subject(:configured_matcher) { matcher.rejecting("application/dita+xml;format=map") }

          it { is_expected_not_to_match_for(klass) }
        end
      end

      # Every type Marcel knows of that media type must be allowed.
      context "when provided with a media type wildcard (e.g. 'image/*')" do
        subject(:configured_matcher) { matcher.allowing("image/*") }

        context "when the validator allows that wildcard" do
          let(:model_attribute) { :wildcard }

          it { is_expected_to_match_for(klass) }
        end

        context "when the validator allows them through a Regexp (/\\Aimage\\/.*\\z/)" do
          let(:model_attribute) { :allowing_several_through_regex }

          it { is_expected_to_match_for(klass) }
        end

        context "when the validator allows one of its types" do
          let(:model_attribute) { :allowing_one }

          it { is_expected_not_to_match_for(klass) }
        end
      end

      context "when the content_type specifier (e.g. 'svg+xml') is not strictly equal to the file extension (e.g. '.svg')" do
        let(:model_attribute) { :allowing_sneaky_edge_cases }
        let(:allowed_types) { [ "image/svg+xml", "application/vnd.openxmlformats-officedocument.wordprocessingml.document" ] }

        context "when provided with the allowed types" do
          subject(:configured_matcher) { matcher.allowing(*allowed_types) }

          it { is_expected_to_match_for(klass) }
        end
      end
    end
  end

  describe "#rejecting" do
    let(:model_attribute) { :allowing_one }
    let(:allowed_type) { "image/png" }

    describe "one" do
      context "when provided with the allowed type" do
        subject(:configured_matcher) { matcher.rejecting(allowed_type) }

        it { is_expected_not_to_match_for(klass) }
      end

      context "when provided with any type but the allowed type" do
        subject(:configured_matcher) { matcher.rejecting(any_type) }

        let(:any_type) { "video/x-matroska" }

        it { is_expected_to_match_for(klass) }
      end

      context "when provided with something that is not a valid type" do
        subject(:configured_matcher) { matcher.rejecting(not_valid_type) }

        let(:not_valid_type) { "not_valid" }

        it { is_expected_to_match_for(klass) }
      end
    end

    describe "several" do
      describe "usage" do
        let(:any_types) { [ "video/x-matroska", "image/gif" ] }

        describe "splatting the array" do
          subject(:configured_matcher) { matcher.rejecting(*any_types) }

          it { is_expected_to_match_for(klass) }
        end

        describe "passing the array" do
          subject(:configured_matcher) { matcher.rejecting(any_types) }

          it { is_expected_to_match_for(klass) }
        end
      end

      context "when provided with any types but the allowed type" do
        subject(:configured_matcher) { matcher.rejecting(*any_types) }

        let(:any_types) { [ "video/x-matroska", "image/gif" ] }

        it { is_expected_to_match_for(klass) }
      end

      context "when provided with any types and the allowed type" do
        subject(:configured_matcher) { matcher.rejecting(*types) }

        let(:any_types) { [ "video/x-matroska", "image/gif" ] }
        let(:types) { any_types + [ allowed_type ] }

        it { is_expected_not_to_match_for(klass) }
      end
    end

    # None of the types Marcel knows of that media type may be allowed.
    context "when provided with a media type wildcard (e.g. 'video/*')" do
      context "when the validator allows none of its types" do
        subject(:configured_matcher) { matcher.rejecting("video/*") }

        it { is_expected_to_match_for(klass) }
      end

      context "when the validator allows one of its types" do
        subject(:configured_matcher) { matcher.rejecting("image/*") }

        it { is_expected_not_to_match_for(klass) }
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

  describe "#spoofing_protection" do
    it_behaves_like "works with spoofing protection"
  end

  describe "content type sniffers" do
    %i[with_spoofing_protection with_spoofing_protection_magika].each do |attribute|
      context "with #{attribute}" do
        subject(:configured_matcher) { matcher.allowing("image/png").rejecting("image/gif").spoofing_protection(spoofing) }

        let(:model_attribute) { attribute }
        let(:spoofing) { attribute == :with_spoofing_protection ? true : :magika }

        around do |example|
          paths = ActiveStorage.paths.slice(:file, :magika)
          ActiveStorage.paths.merge!(file: "/nonexistent/file", magika: "/nonexistent/magika")
          example.run
        ensure
          ActiveStorage.paths.except!(:file, :magika).merge!(paths)
        end

        it "never runs the CLI, so it matches without it" do
          analyses = []
          subscriber = ActiveSupport::Notifications.subscribe("analyze.active_storage_validations") { |*, payload| analyses << payload }

          is_expected_to_match_for(klass)
          expect(analyses).to be_empty
        ensure
          ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
        end
      end
    end
  end

  describe "probe attachments" do
    subject(:configured_matcher) { matcher.allowing("image/png").rejecting("image/gif").spoofing_protection }

    let(:model_attribute) { :with_spoofing_protection }

    # Analyzers may copy a probe to a block-scoped tempfile of their own
    # (Rails 8.2 analyzes on attach by default); none may be left open.
    it "does not open tempfiles that would outlive the matcher" do
      tempfiles = []
      allow(Tempfile).to receive(:new).and_wrap_original do |original, *args, **kwargs, &block|
        original.call(*args, **kwargs, &block).tap { |tempfile| tempfiles << tempfile }
      end

      configured_matcher.matches?(klass)

      expect(tempfiles).to all(be_closed)
    end
  end

  describe "reusing the matcher on another record" do
    subject(:configured_matcher) { matcher.allowing("image/png") }

    let(:model_attribute) { :validatable_different_error_messages }

    it "does not keep the result of the previous record" do
      expect(configured_matcher.matches?(klass.new(title: "American Psycho"))).to be(true)
      expect(configured_matcher.matches?(klass.new(title: "Quo vadis"))).to be(false)
    end
  end

  describe "Combinations" do
    describe "#allowing + #with_message" do
      let(:model_attribute) { :allowing_one_with_message }
      let(:allowed_type) { "application/pdf" }

      context "when provided with the allowed type" do
        context "and when provided with the message specified in the model validations" do
          subject(:configured_matcher) do
            matcher.allowing(allowed_type)
            matcher.with_message("Not authorized file type.")
          end

          it { is_expected_to_match_for(klass) }
        end
      end
    end

    describe "#allowing + #rejecting + #with_message on a has_many_attached" do
      # The #with_message probe file must not stay attached to the next probes.
      subject(:configured_matcher) do
        matcher.with_message("Not authorized file type.").allowing("application/pdf").rejecting("image/png")
      end

      let(:model_attribute) { :many_allowing_one_with_message }

      it { is_expected_to_match_for(klass) }
    end

    describe "#with_message shared by several validators" do
      subject(:configured_matcher) { matcher.allowing("application/pdf").with_message("Not authorized file type.") }

      let(:model_attribute) { :several_validators_with_same_message }

      it { is_expected_to_match_for(klass) }
    end

    describe "#rejecting + #with_message" do
      let(:model_attribute) { :allowing_one_with_message }
      let(:not_allowed_type) { "video/x-matroska" }

      context "when provided with a not allowed type" do
        context "and when provided with the message specified in the model validations" do
          subject(:configured_matcher) do
            matcher.rejecting(not_allowed_type)
            matcher.with_message("Not authorized file type.")
          end

          it { is_expected_to_match_for(klass) }
        end
      end
    end

    describe "#allowing + #rejecting" do
      let(:model_attribute) { :allowing_one }
      let(:allowed_type) { "image/png" }
      let(:not_allowed_type) { "video/x-matroska" }

      context "when provided with the allowed type" do
        context "and when provided with a not allowed type specified in the model validations" do
          subject(:configured_matcher) do
            matcher.allowing(allowed_type)
            matcher.rejecting(not_allowed_type)
          end

          it { is_expected_to_match_for(klass) }
        end
      end
    end

    describe "#allowing + #rejecting + #with_message" do
      let(:model_attribute) { :allowing_one_with_message }
      let(:allowed_type) { "application/pdf" }
      let(:not_allowed_type) { "video/x-matroska" }

      context "when provided with the allowed type" do
        context "and when provided with a not allowed type" do
          context "and when provided with the message specified in the model validations" do
            subject(:configured_matcher) do
              matcher.allowing(allowed_type)
              matcher.rejecting(not_allowed_type)
              matcher.with_message("Not authorized file type.")
            end

            it { is_expected_to_match_for(klass) }
          end
        end
      end
    end
  end

  describe "working with most common mime types" do
    most_common_mime_types.each do |common_mime_type|
      describe "'#{common_mime_type[:mime_type]}' file (.#{common_mime_type[:extension]})" do
        subject(:configured_matcher) { matcher.allowing(allowed_type) }

        let(:allowed_type) { common_mime_type[:mime_type] }
        let(:media) { common_mime_type[:mime_type].split("/").first }
        let(:content) { common_mime_type[:extension].underscore }

        let(:model_attribute) { [ media, content ].join("_") } # e.g. image_jpeg

        it { is_expected_to_match_for(klass) }
      end
    end
  end
end
