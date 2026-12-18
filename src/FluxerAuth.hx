
package ;

import haxe.Http;
import haxe.Json;
import haxe.Timer;

class FluxerAuth {
    public static var apiBase:String = "";
    public static var token:String = "";
    public static var user:Dynamic = null;

    public static var mfaTicket:String = "";
    public static var ipTicket:String = "";

    public static function discover(
        callback:String->Void
    ):Void {
        var request = new Http("https://fluxer.app/.well-known/fluxer");

        request.onError = function(error) {
            callback("Discovery failed: " + error);
        };

        request.onData = function(data) {
            try {
                var result:Dynamic = Json.parse(data);
                apiBase = result.endpoints.api_public;

                if (apiBase == null || apiBase == "") {
                    callback("API endpoint missing from discovery.");
                    return;
                }

                callback("");
            } catch (e:Dynamic) {
                callback("Invalid discovery response.");
            }
        };

        request.request();
    }

    public static function login(
        username:String,
        password:String,
        callback:Dynamic->Void
    ):Void {
        var request = new Http(apiBase + "/v1/auth/login");

        request.setHeader("Content-Type", "application/json");
        request.setPostData(Json.stringify({
            login: username,
            password: password
        }));

        request.onError = function(error) {
            callback({
                type: "error",
                message: error
            });
        };

        request.onData = function(data) {
            handleResponse(data, callback);
        };

        request.request(true);
    }

    public static function submitMFA(
        code:String,
        callback:Dynamic->Void
    ):Void {
        var request = new Http(apiBase + "/v1/auth/login/mfa/totp");

        request.setHeader("Content-Type", "application/json");
        request.setPostData(Json.stringify({
            ticket: mfaTicket,
            code: code
        }));

        request.onError = function(error) {
            callback({
                type: "error",
                message: error
            });
        };

        request.onData = function(data) {
            handleResponse(data, callback);
        };

        request.request(true);
    }

    private static function handleResponse(
        data:String,
        callback:Dynamic->Void
    ):Void {
        var result:Dynamic;

        try {
            result = Json.parse(data);
        } catch (e:Dynamic) {
            callback({
                type: "error",
                message: "Invalid response from Fluxer."
            });
            return;
        }

        if (Reflect.hasField(result, "token")) {
            token = result.token;
            user = result.user;

            callback({
                type: "success",
                user: user
            });

            return;
        }

        if (Reflect.hasField(result, "mfa") && result.mfa == true) {
            mfaTicket = result.ticket;

            callback({
                type: "mfa",
                methods: result.allowed_methods
            });

            return;
        }

        if (Reflect.hasField(result, "code")) {
            switch (result.code) {
                case "IP_AUTHORIZATION_REQUIRED":
                    ipTicket = result.ticket;

                    callback({
                        type: "ip_auth",
                        message: "Check your email to authorize this login."
                    });

                case "CAPTCHA_REQUIRED":
                    callback({
                        type: "captcha",
                        challenge: result.altcha_challenge
                    });

                case "INVALID_EMAIL_OR_PASSWORD":
                    callback({
                        type: "error",
                        message: "Incorrect username or password."
                    });

                case "INVALID_LOGIN_OR_PASSWORD":
                    callback({
                        type: "error",
                        message: "Incorrect username or password."
                    });

                case "SSO_REQUIRED":
                    callback({
                        type: "error",
                        message: "This instance requires SSO login."
                    });

                default:
                    callback({
                        type: "error",
                        message: result.message != null
                            ? result.message
                            : "Login failed: " + result.code
                    });
            }

            return;
        }

        callback({
            type: "error",
            message: "Unexpected authentication response."
        });
    }

    public static function pollIPAuthorization(
        callback:Dynamic->Void
    ):Void {
        var request = new Http(
            apiBase + "/v1/auth/ip-authorization/poll?ticket="
            + StringTools.urlEncode(ipTicket)
        );

        request.onError = function(error) {
            callback({
                type: "error",
                message: error
            });
        };

        request.onData = function(data) {
            try {
                var result:Dynamic = Json.parse(data);

                if (result.completed == true && result.token != null) {
                    token = result.token;
                    user = result.user;

                    callback({
                        type: "success",
                        user: user
                    });
                } else {
                    callback({
                        type: "pending",
                        message: "Waiting for email authorization..."
                    });
                }
            } catch (e:Dynamic) {
                callback({
                    type: "error",
                    message: "Invalid authorization response."
                });
            }
        };

        request.request();
    }
}
