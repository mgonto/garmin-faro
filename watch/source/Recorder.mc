import Toybox.Audio;
import Toybox.Audio.Capture;
import Toybox.Lang;

typedef RecorderListener as interface {
    function onAudio(data as ByteArray) as Void;
    function onRecorded() as Void;
    function onRecordingFailed(reason as String) as Void;
};

//! Records Ogg/Opus from the microphone.
class Recorder {
    private const WINDOW_BYTES = 2048;

    private var _listener as RecorderListener;

    function initialize(listener as RecorderListener) {
        _listener = listener;
    }

    //! Returns false when this watch can't start recording.
    function start() as Boolean {
        var format = {
            :containerFormat => Audio.CONTAINER_OGG,
            :codec => Audio.CODEC_OPUS,
            :frequency => Audio.FREQ_16_KHZ,
            :channels => Audio.CHANNEL_MONO
        };
        if (!Capture.isFormatSupported(format)) {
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

    //! The last audio reaches the listener before onRecorded.
    function stop() as Void {
        if (Capture.getState() == Capture.CAPTURE_CAPTURING) {
            Capture.stop();
        }
    }

    function onData(audioData as ByteArray) as Void {
        _listener.onAudio(audioData);
    }

    function onComplete() as Void {
        _listener.onRecorded();
    }

    function onError(error as Capture.Error) as Void {
        _listener.onRecordingFailed(error == Capture.CAPTURE_ERR_BACKGROUNDED ? "Recording was interrupted" : "Microphone error");
    }
}
