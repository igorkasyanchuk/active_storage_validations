# frozen_string_literal: true

require "rails_helper"
require "analyzers/support/analyzer_helpers"

RSpec.describe ActiveStorageValidations::Analyzer::VideoAnalyzer do
  def self.test_rotatable_media?
    true
  end

  let(:analyzer) { described_class.new(attachable) }

  let(:media_extension) { ".mp4" }
  let(:media_filename) { "video_150x150#{media_extension}" }
  let(:media_filename_over_10ko) { "video_150x150_24ko#{media_extension}" }
  let(:media_filename_rotated) { "video_700x500_rotated_90#{media_extension}" }
  let(:media_filename_0ko) { "video_file_0ko#{media_extension}" }
  let(:media_path) { Rails.root.join("public", media_filename) }
  let(:media_io) { open_fixture(media_path) }
  let(:media_content_type) { "video/mp4" }
  let(:media_content_type_rotated) { media_content_type }
  let(:expected_metadata) { { width: 150, height: 150, duration: 1.733, audio: false, video: true } }
  let(:expected_metadata_over_10ko) { { width: 150, height: 150, duration: 9.643, audio: false, video: true } }
  let(:expected_metadata_rotated) { { width: 700, height: 500, duration: 1.733, audio: false, video: true } }

  it_behaves_like "returns the right metadata for any attachable"

  describe "rotation" do
    subject(:metadata) { analyzer.metadata }

    let(:attachable) { video_file }
    let(:video_stream) { { "codec_type" => "video", "width" => 700, "height" => 500 }.merge(rotation) }

    before do
      allow(analyzer).to receive(:media_from_path).and_return({ "streams" => [ video_stream ], "format" => { "duration" => "1.7" } })
    end

    context "when the rotate tag is a decimal string (e.g. \"90.0\")" do
      let(:rotation) { { "tags" => { "rotate" => "90.0" } } }

      it "swaps width and height" do
        expect(metadata).to include(width: 500, height: 700, angle: 90)
      end
    end

    context "when the Display Matrix rotation is a float" do
      let(:rotation) { { "side_data_list" => [ { "side_data_type" => "Display Matrix", "rotation" => -90.0 } ] } }

      it "swaps width and height" do
        expect(metadata).to include(width: 500, height: 700, angle: -90)
      end
    end

    context "when the stream has no side_data_list" do
      let(:rotation) { {} }

      it "does not raise" do
        expect { metadata }.not_to raise_error
        expect(metadata).to include(width: 700, height: 500)
        expect(metadata).not_to have_key(:angle)
      end
    end

    context "when side_data_list is not an Array" do
      let(:rotation) { { "side_data_list" => { "side_data_type" => "Display Matrix", "rotation" => -90.0 } } }

      it "ignores it instead of raising" do
        expect { metadata }.not_to raise_error
        expect(metadata).to include(width: 700, height: 500)
        expect(metadata).not_to have_key(:angle)
      end
    end

    [ 270, -270 ].each do |angle|
      context "when the Display Matrix rotation is #{angle}" do
        let(:rotation) { { "side_data_list" => [ { "side_data_type" => "Display Matrix", "rotation" => angle.to_f } ] } }

        it "swaps width and height" do
          expect(metadata).to include(width: 500, height: 700, angle: angle)
        end
      end
    end

    context "when the rotation is 180" do
      let(:rotation) { { "tags" => { "rotate" => "180" } } }

      it "keeps width and height" do
        expect(metadata).to include(width: 700, height: 500, angle: 180)
      end
    end

    context "when the rotation cannot be parsed" do
      let(:rotation) { { "tags" => { "rotate" => "unknown" } } }

      it "ignores it instead of raising" do
        expect(metadata).to include(width: 700, height: 500)
        expect(metadata).not_to have_key(:angle)
      end
    end
  end

  describe "cover art" do
    subject(:metadata) { analyzer.metadata }

    context "with an audio-only container holding a cover image" do
      let(:attachable) { audio_with_cover_art_file }

      it "does not treat the cover as a video track" do
        expect(metadata).to include(audio: true, video: false)
        expect(metadata).not_to include(:width, :height)
      end
    end

    context "when the cover precedes the video track" do
      let(:attachable) { video_file }

      before do
        allow(analyzer).to receive(:media_from_path).and_return(
          {
            "streams" => [
              { "codec_type" => "video", "width" => 1920, "height" => 1080, "disposition" => { "attached_pic" => 1 } },
              { "codec_type" => "video", "width" => 640, "height" => 480, "disposition" => { "attached_pic" => 0 } }
            ],
            "format" => { "duration" => "1.0" }
          }
        )
      end

      it "returns the video track dimensions" do
        expect(metadata).to include(width: 640, height: 480, video: true)
      end
    end
  end

  describe "timeouts" do
    let(:path) { Rails.root.join("public", "video_150x150.mp4").to_s }
    let(:attachable) do
      {
        io: open_fixture(path),
        filename: "video_150x150.mp4",
        content_type: "video/mp4"
      }
    end
    let(:analyzer) { described_class.new(attachable, timeout: 0.2) }

    after { ActiveStorageValidations.command_timeout = 10.seconds }

    context "when ffprobe times out" do
      before { allow(analyzer).to receive(:run_command).and_return(timed_out_command_result) }

      describe "#media_from_path" do
        subject(:media) { analyzer.send(:media_from_path, path) }

        it { is_expected.to be_nil }
      end

      describe "#metadata" do
        subject(:metadata) { analyzer.metadata }

        it { is_expected.to eq({}) }

        # A nil result was not memoized, so #read_media ran the command again.
        it "runs ffprobe once" do
          metadata

          expect(analyzer).to have_received(:run_command).once
        end
      end
    end
  end

  describe "duration precision" do
    subject(:metadata) { analyzer.metadata }

    let(:attachable) { video_file }

    before do
      allow(analyzer).to receive(:media_from_path).and_return(
        {
          "streams" => [ { "codec_type" => "video", "width" => 150, "height" => 150, "duration" => "1.96" } ],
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

    let(:attachable) { video_file }
    let(:video_track) { { "codec_type" => "video", "width" => 64, "height" => 64, "duration" => "0.040000" } }

    before { allow(analyzer).to receive(:media_from_path).and_return({ "streams" => streams, "format" => format }) }

    context "with a short video track and a long audio track" do
      let(:streams) { [ video_track, { "codec_type" => "audio", "duration" => "30.000000" } ] }
      let(:format) { { "duration" => "30.000000" } }

      it "reports how long the file plays" do
        expect(metadata[:duration]).to eq(30.0)
      end
    end

    context "when only the container carries the full length" do
      let(:streams) { [ video_track ] }
      let(:format) { { "duration" => "30.000000" } }

      it { expect(metadata[:duration]).to eq(30.0) }
    end

    context "when the container is shorter than a track" do
      let(:streams) { [ video_track, { "codec_type" => "audio", "duration" => "30.000000" } ] }
      let(:format) { { "duration" => "0.040000" } }

      it { expect(metadata[:duration]).to eq(30.0) }
    end
  end

  describe "display aspect ratio" do
    subject(:metadata) { analyzer.metadata }

    let(:attachable) { video_file }

    before do
      allow(analyzer).to receive(:media_from_path).and_return(
        { "streams" => [ { "codec_type" => "video", "width" => width, "height" => height, "display_aspect_ratio" => ratio } ], "format" => {} }
      )
    end

    context "with a 854x480 video (427:240)" do
      let(:width) { 854 }
      let(:height) { 480 }
      let(:ratio) { "427:240" }

      it "rounds the computed height instead of truncating it" do
        expect(metadata).to include(width: 854, height: 480)
      end
    end

    context "with a 828x1792 video (207:448)" do
      let(:width) { 828 }
      let(:height) { 1792 }
      let(:ratio) { "207:448" }

      it { expect(metadata).to include(width: 828, height: 1792) }
    end

    # Encoded with non-square pixels: the displayed height comes from the
    # display aspect ratio, not from the encoded height.
    context "with an anamorphic 720x576 video displayed 16:9" do
      let(:width) { 720 }
      let(:height) { 576 }
      let(:ratio) { "16:9" }

      it { expect(metadata).to include(width: 720, height: 405) }
    end

    context "with an anamorphic video rotated by 90" do
      let(:width) { 720 }
      let(:height) { 576 }
      let(:ratio) { "16:9" }

      before do
        allow(analyzer).to receive(:media_from_path).and_return(
          {
            "streams" => [
              {
                "codec_type" => "video", "width" => 720, "height" => 576, "display_aspect_ratio" => "16:9",
                "tags" => { "rotate" => "90" }
              }
            ],
            "format" => {}
          }
        )
      end

      it { expect(metadata).to include(width: 405, height: 720) }
    end

    {
      "0:1" => "a zero numerator",
      "16:0" => "a zero denominator",
      "N/A" => "an unparsable value",
      "x:9" => "an unparsable numerator",
      "16" => "a missing denominator"
    }.each do |bad_ratio, description|
      context "with #{description} (#{bad_ratio})" do
        let(:width) { 720 }
        let(:height) { 576 }
        let(:ratio) { bad_ratio }

        it "keeps the encoded height" do
          expect(metadata).to include(width: 720, height: 576)
        end
      end
    end
  end

  describe "ActiveStorage.paths[:ffprobe]" do
    let(:attachable) { video_file }

    around do |example|
      previous = ActiveStorage.paths[:ffprobe]
      ActiveStorage.paths[:ffprobe] = "/nonexistent/asv/ffprobe"
      example.run
    ensure
      ActiveStorage.paths[:ffprobe] = previous
    end

    # The real ffprobe would measure the file: an empty result proves the
    # configured path was run (and that a missing binary fails closed).
    it "runs the configured binary" do
      expect(described_class.new(attachable).metadata).to eq({})
    end
  end

  describe "malformed ffprobe output" do
    let(:attachable) { video_file }

    context "when ffprobe returns invalid JSON" do
      subject(:metadata) { analyzer.metadata }

      before { allow(analyzer).to receive(:run_command).and_return(successful_command_result("{")) }

      it "returns empty metadata instead of raising" do
        expect { metadata }.not_to raise_error
        expect(metadata).to eq({})
      end
    end

    context "when duration is N/A" do
      subject(:metadata) { analyzer.metadata }

      before do
        allow(analyzer).to receive(:media_from_path).and_return(
          {
            "streams" => [ { "codec_type" => "video", "width" => 150, "height" => 150, "duration" => "N/A" } ],
            "format" => { "duration" => "N/A" }
          }
        )
      end

      it "omits duration instead of raising" do
        expect { metadata }.not_to raise_error
        expect(metadata).to include(width: 150, height: 150)
        expect(metadata).not_to have_key(:duration)
      end
    end
  end

  describe "playlists" do
    subject(:metadata) { analyzer.metadata }

    let(:local_video) { Rails.root.join("public", "video_150x150.mp4").to_s }
    let(:attachable) { { io: StringIO.new(content), filename: filename, content_type: "video/mp4" } }

    context "with an HLS playlist pointing to a local file" do
      let(:filename) { "clip.m3u8" }
      let(:content) { "#EXTM3U\n#EXT-X-TARGETDURATION:10\n#EXTINF:10,\n#{local_video}\n#EXT-X-ENDLIST\n" }

      it "does not measure the file it points to" do
        expect(metadata).to eq({})
      end

      # ffprobe opens the entries while it probes (a FIFO entry hung it).
      it "never runs ffprobe on it" do
        allow(analyzer).to receive(:run_command).and_call_original
        metadata
        expect(analyzer).not_to have_received(:run_command)
      end
    end

    context "with a DASH manifest" do
      let(:filename) { "clip.mpd" }
      let(:content) { %(<?xml version="1.0"?>\n<MPD xmlns="urn:mpeg:dash:schema:mpd:2011"><Period><AdaptationSet><Representation><BaseURL>#{local_video}</BaseURL></Representation></AdaptationSet></Period></MPD>\n) }

      it "never runs ffprobe on it" do
        allow(analyzer).to receive(:run_command).and_call_original
        expect(metadata).to eq({})
        expect(analyzer).not_to have_received(:run_command)
      end
    end

    # ffprobe refuses absolute paths in a concat list, not names relative to
    # the analyzed copy, which lives in the tmp directory.
    context "with an ffconcat list named like a video" do
      let(:target) { File.join(Dir.tmpdir, "asv_concat_target_#{SecureRandom.hex(4)}.mp4") }
      let(:filename) { "clip.mp4" }
      let(:content) { "ffconcat version 1.0\nfile '#{File.basename(target)}'\n" }

      before { FileUtils.cp(local_video, target) }
      after { FileUtils.rm_f(target) }

      it "does not measure the file it points to" do
        expect(metadata).to eq({})
      end

      it "never runs ffprobe on it" do
        allow(analyzer).to receive(:run_command).and_call_original
        metadata
        expect(analyzer).not_to have_received(:run_command)
      end
    end
  end

  # Playlists are recognized from their first bytes before ffprobe runs. The
  # format ffprobe reports is the second line of defence, for a playlist the
  # heads miss: its streams belong to the files it names, not to the upload.
  describe "playlists recognized by ffprobe only" do
    subject(:metadata) { analyzer.metadata }

    let(:attachable) { video_file }
    let(:ffprobe_output) do
      {
        "streams" => [ { "codec_type" => "video", "width" => 150, "height" => 150, "duration" => "1.0" } ],
        "format" => { "format_name" => format_name, "duration" => "1.0" }
      }.to_json
    end

    before { allow(analyzer).to receive(:run_command).and_return(successful_command_result(ffprobe_output)) }

    %w[hls dash concat].each do |playlist_format|
      context "when ffprobe reports the #{playlist_format} format" do
        let(:format_name) { playlist_format }

        it { is_expected.to eq({}) }
      end
    end

    context "when ffprobe reports several format names, one of them a playlist" do
      let(:format_name) { "mov,hls" }

      it { is_expected.to eq({}) }
    end

    context "when ffprobe reports a media format" do
      let(:format_name) { "mov,mp4,m4a,3gp,3g2,mj2" }

      it { is_expected.to include(width: 150, height: 150) }
    end
  end

  describe "playlist heads" do
    subject(:metadata) { analyzer.metadata }

    let(:attachable) { { io: StringIO.new(content), filename: "clip.mp4", content_type: "video/mp4" } }

    before { allow(analyzer).to receive(:run_command).and_call_original }

    {
      "an HLS playlist with a byte order mark" => "\xEF\xBB\xBF#EXTM3U\n#EXTINF:10,\nclip.ts\n",
      "an HLS playlist after blank lines" => "\n  \n#EXTM3U\n#EXTINF:10,\nclip.ts\n",
      "a DASH manifest after an XML comment" => %(<?xml version="1.0"?>\n<!-- generated -->\n<MPD xmlns="urn:mpeg:dash:schema:mpd:2011"></MPD>\n),
      "an ffconcat list after blank lines" => "\n\nffconcat version 1.0\nfile 'clip.mp4'\n"
    }.each do |description, playlist|
      context "with #{description}" do
        let(:content) { playlist.b }

        it "never runs ffprobe on it" do
          expect(metadata).to eq({})
          expect(analyzer).not_to have_received(:run_command)
        end
      end
    end
  end

  describe "empty container" do
    subject(:metadata) { analyzer.metadata }

    let(:attachable) { video_file }

    context "when ffprobe succeeds with no audio or video streams" do
      before do
        allow(analyzer).to receive(:media_from_path).and_return(
          {
            "streams" => [],
            "format" => { "nb_streams" => 0, "format_name" => "mov,mp4,m4a,3gp,3g2,mj2", "duration" => "0.000000" }
          }
        )
      end

      it "returns empty metadata so processable_file fails closed" do
        expect(metadata).to eq({})
      end
    end

    context "when ffprobe reports only a data stream" do
      before do
        allow(analyzer).to receive(:media_from_path).and_return(
          {
            "streams" => [ { "codec_type" => "data" } ],
            "format" => { "duration" => "1.0" }
          }
        )
      end

      it "returns empty metadata" do
        expect(metadata).to eq({})
      end
    end

    context "when the container has an audio stream but no video stream" do
      before do
        allow(analyzer).to receive(:media_from_path).and_return(
          {
            "streams" => [ { "codec_type" => "audio", "duration" => "1.5", "sample_rate" => "44100" } ],
            "format" => { "duration" => "1.5" }
          }
        )
      end

      it "keeps the audio analysis" do
        expect(metadata).to eq({ duration: 1.5, audio: true, video: false })
      end
    end
  end
end
