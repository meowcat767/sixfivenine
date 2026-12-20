package ;

import haxe.Timer;

import haxe.ui.containers.Absolute;

@:build(haxe.ui.ComponentBuilder.build("assets/main-view.xml"))
class MainView extends Absolute {
    private var authTicket:String = "";
    private var authPollTimer:Timer;

    public function new() {
        super();

        chooseLoginBackground();

        loginButton.onClick = function(e) {
            login();
        };

        mfaPanel.hidden = true;
        mfaSubmitButton.onClick = function(e) {
            submitMFA();
        }
    }

    private function login():Void {
        var username = StringTools.trim(loginField.text);
        var password = passwordField.text;

        if (username == "" || password == "")
        {
            statusLabel.text = "Please enter your username and password!";
            return;
        }

        loginButton.disabled = true;
        statusLabel.text = "Connecting to Fluxer...";

        FluxerBridge.login(
            username,
            password,
            null,
            onLoginSuccess,
            onLoginError
        );
    }

    private function onLoginSuccess(result:Dynamic):Void {
        if (result == null || !Reflect.hasField(result, "kind")) {
            finishLogin("Invalid authentication response.");
            return;
        }

        switch (result.kind) {
            case "success":
                statusLabel.text = "Login Successful!";
                // The Rust backend now owns the session token.
                // TODO: Switch to the authenticated client view.
            case "mfa":
                authTicket = result.ticket;

                statusLabel.text = "Multi-factor authentication required.";
                loginButton.disabled = true;
                mfaPanel.hidden = false;

                statusLabel.text = "Enter your MFA authentication code.";
            case "ip_auth":
                if (result.ticket == null) {
                    finishLogin("IP authorization response had no ticket.");
                    return;
                }
                beginIPAuthorization(result.ticket);
            case "capcha":
                finishLogin("CAPCHA verification is required.");
            case "error":
                finishLogin(result.message != null ? result.message : "Login failed.");
            default:
                finishLogin("Unexpected authentication state: " + result.kind);
        }
    }

    private function onLoginError(error:String):Void {
        finishLogin("Connection error: " + error);
    }

    private function beginIPAuthorization(ticket:String):Void {
        authTicket = ticket;

        statusLabel.text =
            "Check your email to approve this login.\n" +
            "Waiting for authorization...";
        
        loginButton.disabled = true;
        pollIPAuthorization();
    }

    private function pollIPAuthorization():Void {
        FluxerBridge.pollIPAuthorization(
            authTicket,
            function(result:Dynamic) {
                if (result == null) {
                    scheduleAuthorizationPoll();
                    return;
                }

                switch (result.kind) {
                    case "success":
                        stopAuthorizationPolling();
                        statusLabel.text = "Login Successful!";

                        // TODO: switch to the authenticated state.
                    case "pending":
                        scheduleAuthorizationPoll();
                    case "error":
                        stopAuthorizationPolling();

                        finishLogin(
                            result.message != null
                            ? result.message
                            : "IP Authorization failed."
                        );
                    default:
                        scheduleAuthorizationPoll();
                }
            },
            function(error:String) {
                // Temporary polling errors should not immediately
                // cancel an authorization that is still pending.
                scheduleAuthorizationPoll();
            }

        );
    }

    private function scheduleAuthorizationPoll():Void {
        stopAuthorizationPolling();
        authPollTimer = Timer.delay(function () {
            pollIPAuthorization();
        }, 2000);
    }

    private function stopAuthorizationPolling():Void {
        if (authPollTimer != null) {
            authPollTimer.stop();
            authPollTimer = null;
        }
    }

    private function finishLogin(message:String):Void {
        stopAuthorizationPolling();

        loginButton.disabled = true;
        statusLabel.text = message;
    }

    private function submitMFA():Void {
        var code = StringTools.trim(mfaCodeField.text);

        if (code == "" || code == null) {
            statusLabel.text = "Enter your authentication code.";
            return;
        }

        mfaSubmitButton.disabled = true;
        statusLabel.text = "Verifying code...";

        FluxerBridge.submitMFA(authTicket, code, function(result:Dynamic) {
            mfaSubmitButton.disabled = false;
            onLoginSuccess(result);
        },
        function(error:String) {
            mfaSubmitButton.disabled = true;
            statusLabel.text = error;
        }
        );
    }

    private function chooseLoginBackground():Void {
        var imageNumber = Std.random(41) + 1;

        var filename = "assets/static/img/DSCN" + StringTools.lpad(Std.string(imageNumber), "0", 4) + ".jpg";

        loginBackground.resource = filename;
    }
}