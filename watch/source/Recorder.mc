import Toybox.Audio;
import Toybox.Audio.Capture;
import Toybox.Lang;

//! Records from the microphone and hands encoded audio to a Turn while the user speaks.
class Recorder {
    private const WINDOW_BYTES = 2048;

    private var _turn as Turn;

    function initialize(turn as Turn) {
        _turn = turn;
    }

    //! Returns false when this watch can't start recording.
    function start() as Boolean {
        var format = chooseFormat();
        if (format == null) {
            return false;
        }
        var filters = [] as Array<Capture.Filter>;
        if (Capture.getSupportedFilters().indexOf(Capture.FILTER_NREC) != -1) {
            filters.add(Capture.FILTER_NREC);
        }
        try {
            Capture.initializeAudioCapture(self, {
                :format => format,
                :windowSize => WINDOW_BYTES,
                :windowFilledBehavior => Capture.WINDOW_FILLED_CONTINUE,
                :filters => filters
            });
            Capture.start();
        } catch (error instanceof Lang.Exception) {
            return false;
        }
        return true;
    }

    //! The last audio arrives through onData, followed by onComplete.
    function stop() as Void {
        if (Capture.getState() == Capture.CAPTURE_CAPTURING) {
            Capture.stop();
        }
    }

    function onData(audioData as ByteArray) as Void {
        _turn.addAudio(audioData);
    }

    function onComplete() as Void {
        _turn.endAudio();
    }

    function onError(error as Capture.Error) as Void {
        _turn.fail(error == Capture.CAPTURE_ERR_BACKGROUNDED ? "Recording was interrupted" : "Microphone error");
    }

    //! Opus is small enough to upload while recording. WAV is the fallback.
    private function chooseFormat() as AudioFormat? {
        var formats = [
            monoFormat(Audio.CONTAINER_OGG, Audio.CODEC_OPUS, Audio.FREQ_16_KHZ),
            monoFormat(Audio.CONTAINER_OGG, Audio.CODEC_OPUS, Audio.FREQ_24_KHZ),
            monoFormat(Audio.CONTAINER_WAV, Audio.CODEC_LPCM, Audio.FREQ_8_KHZ),
            monoFormat(Audio.CONTAINER_WAV, Audio.CODEC_LPCM, Audio.FREQ_16_KHZ)
        ] as Array<AudioFormat>;
        for (var i = 0; i < formats.size(); i++) {
            if (Capture.isFormatSupported(formats[i])) {
                return formats[i];
            }
        }
        return null;
    }

    private function monoFormat(container as Audio.ContainerFormat, codec as Audio.Codec, frequency as Audio.SamplingFrequency) as AudioFormat {
        return {
            :containerFormat => container,
            :codec => codec,
            :frequency => frequency,
            :channels => Audio.CHANNEL_MONO
        };
    }
}
