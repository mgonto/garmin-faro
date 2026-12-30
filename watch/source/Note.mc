import Toybox.Application;
import Toybox.Cryptography;
import Toybox.Lang;
import Toybox.StringUtil;
import Toybox.Time;

//! One voice message and how far it got on its way to Faro.
(:background, :glance)
class Note {
    //! Faro ignores an id it has already handled, so sending the same note twice is safe.
    var id as String;
    var recordedAt as Number;
    var text as String = "";

    function initialize(noteId as String, time as Number) {
        id = noteId;
        recordedAt = time;
    }

    //! The next piece to transcribe, or null when all of it is text.
    function nextUpload() as ByteArray? {
        return null;
    }

    function onHeard(words as String) as Void {
        if (words.length() > 0) {
            text += (text.length() > 0 ? " " : "") + words;
        }
    }

    function onAsking() as Void {
    }

    function onNoPhone() as Void {
    }

    //! True when it keeps failing although the phone is there.
    function isStuck() as Boolean {
        return false;
    }
}

//! The note being recorded now. It stays in memory unless it can't be sent.
class Recording extends Note {
    //! Garmin's simulator cuts uploads at 64 KB without an error, so longer recordings go in pieces.
    private const PIECE_BYTES = 48000;

    private var _audio as ByteArray = []b;
    private var _cuts as Array<Number> = [];
    private var _piece as Number = 0;

    function initialize() {
        Note.initialize(StringUtil.convertEncodedString(Cryptography.randomBytes(16), {
            :fromRepresentation => StringUtil.REPRESENTATION_BYTE_ARRAY,
            :toRepresentation => StringUtil.REPRESENTATION_STRING_HEX
        }) as String, Time.now().value());
    }

    function add(data as ByteArray) as Void {
        _audio.addAll(data);
    }

    function end() as Void {
        _cuts = Ogg.cuts(_audio, Ogg.headerEnd(_audio), PIECE_BYTES);
    }

    function nextUpload() as ByteArray? {
        return _piece < _cuts.size() - 1 ? upload(_cuts[_piece], _cuts[_piece + 1]) : null;
    }

    function onHeard(words as String) as Void {
        Note.onHeard(words);
        _piece++;
    }

    //! Puts what's still to do in the outbox. Returns false when the watch has no room for it.
    function save() as Boolean {
        if (_cuts.size() == 0) {
            end(); // the app is closing before the microphone was done
        }
        var cuts = Ogg.cuts(_audio, _cuts[_piece], Outbox.PIECE_BYTES);
        try {
            for (var i = 0; i < cuts.size() - 1; i++) {
                Application.Storage.setValue(id + i, upload(cuts[i], cuts[i + 1]));
            }
            Outbox.add(self, cuts.size() - 1);
        } catch (error instanceof Lang.Exception) {
            Outbox.deletePieces(id, cuts.size() - 1);
            return false;
        }
        return true;
    }

    private function upload(from as Number, to as Number) as ByteArray {
        var ogg = _audio.slice(0, Ogg.headerEnd(_audio));
        ogg.addAll(_audio.slice(from, to));
        return Services.wrapAudio(ogg);
    }
}

//! A note from the outbox. Every step is stored, so it can continue after the watch stops it halfway.
(:background, :glance)
class SavedNote extends Note {
    //! Requests since the last step that worked. Counted beforehand, because the watch can stop the
    //! service in the middle of one.
    var attempts as Number;
    private var _pieces as Number;
    private var _piece as Number;

    function initialize(noteId as String, saved as Dictionary) {
        Note.initialize(noteId, saved["recordedAt"] as Number);
        text = saved["text"] as String;
        attempts = saved["attempts"] as Number;
        _pieces = saved["pieces"] as Number;
        _piece = saved["piece"] as Number;
    }

    function nextUpload() as ByteArray? {
        return _piece < _pieces ? Application.Storage.getValue(id + _piece) as ByteArray? : null;
    }

    function onHeard(words as String) as Void {
        Note.onHeard(words);
        _piece++;
        attempts = 0;
        store();
    }

    function onAsking() as Void {
        attempts++;
        store();
    }

    function onNoPhone() as Void {
        attempts--;
        store();
    }

    function isStuck() as Boolean {
        return attempts >= Outbox.STUCK_ATTEMPTS;
    }

    function finish() as Void {
        Outbox.finish(id, _pieces);
    }

    private function store() as Void {
        Outbox.store(self, attempts, _piece, _pieces);
    }
}
