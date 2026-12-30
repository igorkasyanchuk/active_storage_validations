# frozen_string_literal: true

require_relative "base_validator_matcher"
require_relative "shared/asv_allow_blankable"
require_relative "shared/asv_timeoutable"

module ActiveStorageValidations
  module Matchers
    def validate_with_audio_of(attribute_name)
      WithAudioValidatorMatcher.new(attribute_name)
    end

    class WithAudioValidatorMatcher < BaseValidatorMatcher
      include ASVAllowBlankable
      include ASVTimeoutable

      def initialize(attribute_name)
        super
        @expected_audio = true
      end

      def without_audio
        @expected_audio = false
        self
      end

      private

      def base_description
        "validate that :#{@attribute_name} #{@expected_audio ? "has an audio track" : "has no audio track"}"
      end

      def probes_match?
        expect_accepted(describe_audio(@expected_audio)) { with_audio_metadata(@expected_audio) { accepts?([ video_file ]) } } &&
          expect_rejected(describe_audio(!@expected_audio)) { with_audio_metadata(!@expected_audio) { accepts?([ video_file ]) } }
      end

      def custom_message_rendered?
        with_audio_metadata(!@expected_audio) { renders_custom_message?([ video_file ]) }
      end

      def describe_audio(audio)
        audio ? "a file with an audio track" : "a file without an audio track"
      end

      def with_audio_metadata(audio, &block)
        Matchers.mock_metadata(io, { audio: audio }, &block)
      end

      def video_file
        probe_attachable(io: io, filename: "test.mp4", content_type: "video/mp4")
      end
    end
  end
end
