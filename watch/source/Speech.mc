import Toybox.Audio;
import Toybox.Audio.Output;
import Toybox.Lang;

//! Faro's spoken reply, played while the rest of it is still downloading.
class Speech extends Output.StreamingAudioSource {
    private const BUFFER_BYTES = 8192;

    private var _pending as ByteArray = []b;
    private var _complete as Boolean = false;
    private var _ended as Boolean = false;

    function initialize() {
        StreamingAudioSource.initialize({
            :format => {
                :containerFormat => Audio.CONTAINER_OGG,
                :codec => Audio.CODEC_OPUS,
                :frequency => Audio.FREQ_16_KHZ,
                :channels => Audio.CHANNEL_MONO
            },
            :bufferSize => BUFFER_BYTES
        });
    }

    function add(data as ByteArray, isLast as Boolean) as Void {
        _pending.addAll(data);
        _complete = isLast;
        fill();
    }

    //! True once the player has been given the whole reply.
    function isEnded() as Boolean {
        return _ended;
    }

    function onReadyForData(freeSpace as Number) as Void {
        fill();
    }

    private function fill() as Void {
        if (_ended) {
            return;
        }
        if (_pending.size() > 0) {
            _pending = _pending.slice(append(_pending), null);
        }
        if (_complete && _pending.size() == 0) {
            _ended = true;
            end();
        }
    }
}
