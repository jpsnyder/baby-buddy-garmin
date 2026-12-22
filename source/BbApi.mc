import Toybox.Application;
import Toybox.Communications;
import Toybox.System;
import Toybox.Lang;

//! Minimal Baby Buddy REST API client.
//!
//! Uses Communications.makeWebRequest, which tunnels over the paired phone's
//! Garmin Connect app. Verified API shape (Baby Buddy docs + public CIQ apps):
//!
//!   makeWebRequest(url, params, {
//!       :method => Communications.HTTP_REQUEST_METHOD_POST,   // or GET
//!       :headers => { "Authorization" => ..., "Content-Type" => REQUEST_CONTENT_TYPE_JSON },
//!       :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
//!   }, callback);
//!
//! The two-argument callback `(responseCode, data)` fires once, with HTTP
//! status codes or negative network/BLE error constants.
//!
//! Auth: per-user token from Baby Buddy > User Settings, as
//! `Authorization: Token <key>`. JSON content type is mandatory — DRF
//! rejects the default form-urlencoded body.
module BbApi {

    //! True when both base_url and api_token are configured.
    function configOk() as Boolean {
        return baseUrl().length() > 0 && apiToken().length() > 0;
    }

    //! Configured child id (default 1).
    function childId() {
        var v = Application.Properties.getValue("child_id");
        return v == null ? 1 : v;
    }

    //! Base URL, joined with `endpoint` (assumes no trailing slash; see README).
    function baseUrl() as String {
        return prop("base_url");
    }

    //! API token
    function apiToken() as String {
        return prop("api_token");
    }

    //! POST JSON to <base_url>/endpoint.
    //! cb is a Method(responseCode as Number, data as Object) reference.
    function post(endpoint as String, body as Dictionary, cb as Method) as Void {
        var url = baseUrl() + endpoint;
        System.println("[BB] POST " + url + " " + body.toString());
        Communications.makeWebRequest(
            url,
            body,
            {
                :method => Communications.HTTP_REQUEST_METHOD_POST,
                :headers => {
                    "Authorization" => "Token " + apiToken(),
                    "Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON
                },
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            },
            cb
        );
    }

    //! GET <base_url>/endpoint (keep responses small).
    function get(endpoint as String, cb as Method) as Void {
        var url = baseUrl() + endpoint;
        System.println("[BB] GET " + url);
        Communications.makeWebRequest(
            url,
            null,
            {
                :method => Communications.HTTP_REQUEST_METHOD_GET,
                :headers => {
                    "Authorization" => "Token " + apiToken()
                },
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            },
            cb
        );
    }

    //! DELETE <base_url>/endpoint (used to discard timers). NOTE: no
    //! :responseType — DELETE returns an empty 204 body and forcing a JSON
    //! parse on it yields a spurious -400 from the comms stack even though
    //! the server deleted the record.
    function del(endpoint as String, cb as Method) as Void {
        var url = baseUrl() + endpoint;
        System.println("[BB] DELETE " + url);
        Communications.makeWebRequest(
            url,
            null,
            {
                :method => Communications.HTTP_REQUEST_METHOD_DELETE,
                :headers => {
                    "Authorization" => "Token " + apiToken()
                }
            },
            cb
        );
    }

    function prop(key as String) as String {
        var v = Application.Properties.getValue(key);
        return v == null ? "" : v.toString();
    }
}
