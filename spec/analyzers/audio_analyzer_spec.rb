# frozen_string_literal: true

require "rails_helper"
require "analyzers/support/analyzer_helpers"

RSpec.describe ActiveStorageValidations::Analyzer::AudioAnalyzer do
  def self.test_rotatable_media?
    true
  end

  let(:analyzer) { described_class.new(attachable) }

  let(:media_extension) { ".mp3" }
  let(:media_filename) { "audio#{media_extension}" }
  let(:media_filename_over_10ko) { "audio_2s#{media_extension}" }
  let(:media_filename_rotated) { "audio#{media_extension}" }
  let(:media_filename_0ko) { "audio_0ko#{media_extension}" }
  let(:media_path) { Rails.root.join("public", media_filename) }
  let(:media_io) { open_fixture(media_path) }
  let(:media_content_type) { "audio/mp3" }
  let(:media_content_type_rotated) { media_content_type }
  let(:expected_metadata) { { duration: 1.032, bit_rate: 32000, sample_rate: 44100, audio: true } }
  let(:expected_metadata_over_10ko) { { duration: 2.024, bit_rate: 107286, sample_rate: 44100, audio: true } }
  let(:expected_metadata_rotated) { { duration: 1.032, bit_rate: 32000, sample_rate: 44100, audio: true } }

  it_behaves_like "returns the right metadata for any attachable"

  describe "#metadata" do
    subject(:metadata) { analyzer.metadata }

    context "when the container carries the duration but the audio stream does not (WebM / Opus)" do
      let(:attachable) { audio_3s_webm }

      it "falls back to the container duration" do
        expect(metadata).to eq({ duration: 3.008, sample_rate: 48000, audio: true })
      end
    end

    context "when neither the container nor the stream carries a duration (browser MediaRecorder WebM)" do
      let(:attachable) { audio_4s_no_duration_webm }

      it "measures the end of the last packet" do
        # The last packet ends at 4.001s with ffmpeg 8 (macOS), 4.014s with
        # Ubuntu's ffmpeg: the fixture lasts 4 seconds either way.
        expect(metadata).to include(sample_rate: 48000, audio: true)
        expect(metadata[:duration]).to be_within(0.05).of(4.0)
      end
    end

    context "when the audio stream has tags (ID3 / Vorbis comments)" do
      let(:attachable) { audio_1s_tagged }

      # Tags are free-form and can be large / non-ASCII; everything returned here
      # ends up in the blob custom metadata that Active Storage sends to S3 / GCS
      # (see storage_metadata_constraints_spec.rb).
      it "does not extract them" do
        expect(metadata).to eq({ duration: 1.007, sample_rate: 48000, audio: true })
      end
    end
  end

  # Browser MediaRecorder WebM carries no duration in its container nor its
  # streams: the analyzer runs ffprobe a second time, over the packets.
  describe "packet duration fallback" do
    subject(:metadata) { analyzer.metadata }

    let(:attachable) { audio_4s_no_duration_webm }
    let(:streams) do
      { "streams" => [ { "codec_type" => "audio", "sample_rate" => "48000" } ], "format" => {} }.to_json
    end

    before do
      allow(analyzer).to receive(:run_command).and_return(successful_command_result(streams), packets)
    end

    context "with packets carrying their start and duration" do
      let(:packets) { successful_command_result("0.000000,0.020000\n3.979600,0.020000\n") }

      it "rounds the end of the last packet to the millisecond" do
        expect(metadata[:duration]).to eq(4.0)
      end
    end

    context "with packets missing their start or their duration" do
      let(:packets) { successful_command_result("N/A,0.020000\n2.500000,\n1.000000,0.020000\n") }

      it "skips the packets without a start and counts no duration as 0" do
        expect(metadata[:duration]).to eq(2.5)
      end
    end

    context "when the packets cannot be read" do
      let(:packets) do
        ActiveStorageValidations::ASVCommandable::CommandResult.new(
          stdout: "", stderr: "error", status: instance_double(Process::Status, success?: false), timed_out: false
        )
      end

      it "reports no duration" do
        expect(metadata).to eq({ sample_rate: 48000, audio: true })
      end
    end

    context "when reading the packets times out" do
      let(:packets) { timed_out_command_result }

      it "reports no duration" do
        expect(metadata).to eq({ sample_rate: 48000, audio: true })
      end
    end
  end

  describe "playlists" do
    subject(:metadata) { analyzer.metadata }

    let(:attachable) { { io: StringIO.new("#EXTM3U\n#EXTINF:10,\ntrack.mp3\n"), filename: "radio.m3u8", content_type: "audio/mpegurl" } }

    it "never runs ffprobe on a playlist declared as audio" do
      allow(analyzer).to receive(:run_command).and_call_original
      expect(metadata).to eq({})
      expect(analyzer).not_to have_received(:run_command)
    end
  end

  describe "timeouts" do
    let(:path) { Rails.root.join("public", "audio_2s.mp3").to_s }
    let(:attachable) do
      {
        io: open_fixture(path),
        filename: "audio_2s.mp3",
        content_type: "audio/mpeg"
      }
    end
    let(:analyzer) { described_class.new(attachable, timeout: 0.2) }

    after { ActiveStorageValidations.command_timeout = 10.seconds }

    it "returns empty metadata when ffprobe times out" do
      allow(analyzer).to receive(:run_command).and_return(timed_out_command_result)
      expect(analyzer.metadata).to eq({})
    end
  end

  describe "duration precision" do
    subject(:metadata) { analyzer.metadata }

    let(:attachable) { audio_1s_tagged }

    before do
      allow(analyzer).to receive(:media_from_path).and_return(
        {
          "streams" => [ { "codec_type" => "audio", "duration" => "1.96", "sample_rate" => "44100" } ],
          "format" => {}
        }
      )
    end

    it "keeps sub-second precision instead of rounding to 0.1s" do
      expect(metadata[:duration]).to eq(1.96)
    end
  end

  describe "duration of a file whose tracks differ" do
    subject(:metadata) { analyzer.metadata }

    let(:attachable) { audio_1s_tagged }

    before do
      allow(analyzer).to receive(:media_from_path).and_return(
        {
          "streams" => [ { "codec_type" => "audio", "duration" => "1.000000", "sample_rate" => "44100" } ],
          "format" => { "duration" => "30.000000" }
        }
      )
    end

    it "reports how long the file plays" do
      expect(metadata[:duration]).to eq(30.0)
    end
  end

  describe "malformed ffprobe output" do
    let(:attachable) { audio_1s_tagged }

    context "when duration and bit_rate are N/A" do
      subject(:metadata) { analyzer.metadata }

      before do
        allow(analyzer).to receive(:media_from_path).and_return(
          {
            "streams" => [ { "codec_type" => "audio", "duration" => "N/A", "bit_rate" => "N/A", "sample_rate" => "44100" } ],
            "format" => { "duration" => "N/A" }
          }
        )
      end

      it "omits unparsable fields instead of raising" do
        expect { metadata }.not_to raise_error
        expect(metadata).to include(sample_rate: 44100, audio: true)
        expect(metadata).not_to have_key(:duration)
        expect(metadata).not_to have_key(:bit_rate)
      end
    end
  end

  describe "empty container" do
    subject(:metadata) { analyzer.metadata }

    let(:attachable) { audio_1s_tagged }

    context "when ffprobe succeeds with no audio stream" do
      before do
        allow(analyzer).to receive(:media_from_path).and_return(
          {
            "streams" => [],
            "format" => { "nb_streams" => 0, "format_name" => "mov,mp4,m4a,3gp,3g2,mj2", "duration" => "1.0" }
          }
        )
      end

      it "returns empty metadata rather than { audio: false } with a container duration" do
        expect(metadata).to eq({})
      end
    end
  end
end
