import Toybox.Communications;
import Toybox.Cryptography;
import Toybox.Lang;
import Toybox.PersistedContent;
import Toybox.StringUtil;

typedef RelayData as Dictionary or String or PersistedContent.Iterator or ByteArray or Null;
typedef RelayCallback as Method(code as Number, data as RelayData) as Void;

//! The relay's HTTP API. See server/src/http.ts for the other side.
module Relay {
    //! Longest time the relay holds a status request open, in seconds.
    const WAIT_SECONDS = 10;

    function newId() as String {
        return StringUtil.convertEncodedString(Cryptography.randomBytes(16), {
            :fromRepresentation => StringUtil.REPRESENTATION_BYTE_ARRAY,
            :toRepresentation => StringUtil.REPRESENTATION_STRING_HEX
        }) as String;
    }

    function sendChunk(turnId as String, index as Number, data as ByteArray, callback as RelayCallback) as Void {
        Communications.makeWebRequest(url(turnId) + "/chunks/" + index, null, {
            :method => Communications.HTTP_REQUEST_METHOD_POST,
            :headers => headers("application/octet-stream"),
            :body => data,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, callback);
    }

    //! A null callId marks a one-way message.
    function finish(turnId as String, chunks as Number, callId as String?, callback as RelayCallback) as Void {
        var body = {
            "kind" => callId == null ? "message" : "call",
            "chunks" => chunks,
            "call" => callId == null ? "" : callId
        } as Dictionary<Object, Object>;
        Communications.makeWebRequest(url(turnId) + "/finish", body, {
            :method => Communications.HTTP_REQUEST_METHOD_POST,
            :headers => headers(Communications.REQUEST_CONTENT_TYPE_JSON),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, callback);
    }

    //! Answers when the turn leaves the state the watch last saw, or after WAIT_SECONDS.
    function look(turnId as String, seen as String, callback as RelayCallback) as Void {
        var query = { "seen" => seen, "wait" => WAIT_SECONDS } as Dictionary<Object, Object>;
        Communications.makeWebRequest(url(turnId), query, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => headers(null),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, callback);
    }

    function getSpeech(turnId as String, part as Number, callback as RelayCallback) as Void {
        Communications.makeWebRequest(url(turnId) + "/speech/" + part, null, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => headers(null),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_OCTET_STREAM
        }, callback);
    }

    function url(turnId as String) as String {
        return Config.RELAY_URL + "/v1/turns/" + turnId;
    }

    function headers(contentType as String or Communications.HttpRequestContentType or Null) as Dictionary {
        var result = { "Authorization" => "Bearer " + Config.WATCH_TOKEN } as Dictionary;
        if (contentType != null) {
            result["Content-Type"] = contentType;
        }
        return result;
    }
}
