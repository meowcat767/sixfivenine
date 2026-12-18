
package ;

import haxe.Http;
import haxe.Json;

import haxe.ui.containers.VBox;
import haxe.ui.events.MouseEvent;

@:build(haxe.ui.ComponentBuilder.build("assets/main-view.xml"))
class MainView extends VBox {
    public function new() {
        super();

        loginButton.onClick = function(e) {
            login();
        };
    }

    private function login():Void {
        var username = StringTools.trim(loginField.text);
        var password = passwordField.text;

        if (username == "" || password == "") {
            statusLabel.text = "Please enter your username and password.";
            return;
        }

        loginButton.disabled = true;
        statusLabel.text = "Connecting to Fluxer...";

        // Discover the public API endpoint instead of hardcoding it.
        var discovery = new Http("https://fluxer.app/.well-known/fluxer");

        discovery.onError = function(error) {
            finishLogin("Could not connect: " + error);
        };

        discovery.onData = function(data) {
            try {
                var result:Dynamic = Json.parse(data);
                var endpoints:Dynamic = Reflect.field(result, "endpoints");
                var api:String = Reflect.field(endpoints, "api_public");

                if (api == null || api == "") {
                    finishLogin("Could not find the Fluxer API.");
                    return;
                }

                sendLogin(api, username, password);
            } catch (error:Dynamic) {
                finishLogin("Invalid API discovery response.");
            }
        };

        discovery.request();
    }

    private function sendLogin(
        api:String,
        username:String,
        password:String
    ):Void {
        var request = new Http(api + "/v1/auth/login");

        request.setHeader("Content-Type", "application/json");

        request.setPostData(Json.stringify({
            login: username,
            password: password
        }));

        request.onError = function(error) {
            finishLogin("Connection error: " + error);
        };

        request.onData = function(data) {
            try {
                var result:Dynamic = Json.parse(data);

                if (Reflect.hasField(result, "token")) {
                    // Keep the token in memory for now.
                    statusLabel.text = "Login successful!";
                } else if (Reflect.hasField(result, "mfa")) {
                    finishLogin("Multi-factor authentication required.");
                } else {
                    finishLogin("Login failed. Check your credentials.");
                }
            } catch (error:Dynamic) {
                finishLogin("Could not process the server response.");
            }
        };

        request.request(true);
    }

    private function finishLogin(message:String):Void {
        loginButton.disabled = false;
        statusLabel.text = message;
    }
}
