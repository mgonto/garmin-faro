import Toybox.Lang;

//! Finds where an Ogg/Opus recording can be cut into pieces that each play on their own.
//!
//! The file is a row of pages. The first two describe the audio, so every piece needs a copy of them.
//! After those, any gap between two pages is a safe place to cut.
module Ogg {
    function headerEnd(data as ByteArray) as Number {
        return pageEnd(data, pageEnd(data, 0));
    }

    //! Where each piece starts, plus the end of the last one. A piece can be one page over maxBytes.
    //! The first piece starts at the given place, which must be between two pages.
    function cuts(data as ByteArray, start as Number, maxBytes as Number) as Array<Number> {
        var at = start;
        var pieces = (data.size() - at + maxBytes - 1) / maxBytes;
        if (pieces == 0) {
            return [at];
        }
        // Equal pieces, because AssemblyAI rejects very short audio.
        var total = data.size() - start;
        var found = [at] as Array<Number>;
        while (at < data.size()) {
            at = pageEnd(data, at);
            if (at == data.size() || (found.size() < pieces && at - start >= found.size() * total / pieces)) {
                found.add(at);
            }
        }
        return found;
    }

    //! A page is 27 bytes, the last of them a count, then that many lengths, then the audio they add up to.
    function pageEnd(data as ByteArray, start as Number) as Number {
        var lengths = start + 27;
        if (lengths > data.size()) {
            return data.size();
        }
        var end = lengths + data[start + 26];
        if (end > data.size()) {
            return data.size();
        }
        for (var i = lengths; i < lengths + data[start + 26]; i++) {
            end += data[i];
        }
        return end < data.size() ? end : data.size();
    }
}
