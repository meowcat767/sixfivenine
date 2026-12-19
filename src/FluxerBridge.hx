
package ;

import js.Syntax;

class FluxerBridge {
    public static function login(
        username:String,
        password:String,
        captchaToken:String,
        onSuccess:Dynamic->Void,
        onError:String->Void
    ):Void {
        var promise = Syntax.code(
            "window.__TAURI__.core.invoke('fluxer_login', { request: { login: {0}, password: {1}, captchaToken: {2} } })",
            username,
            password,
            captchaToken
        );

        Syntax.code(
            "{0}.then({1}).catch(function(e) { {2}(String(e)); })",
            promise,
            onSuccess,
            onError
        );
    }

    public static function submitMFA(
        ticket:String,
        code:String,
        onSuccess:Dynamic->Void,
        onError:String->Void
    ):Void {
        var promise = Syntax.code(
            "window.__TAURI__.core.invoke('fluxer_mfa', { request: { ticket: {0}, code: {1} } })",
            ticket,
            code
        );

        Syntax.code(
            "{0}.then({1}).catch(function(e) { {2}(String(e)); })",
            promise,
            onSuccess,
            onError
        );
    }

    public static function logout():Void {
        Syntax.code(
            "window.__TAURI__.core.invoke('fluxer_logout')"
        );
    }

    public static function solveCaptcha(
    challenge:Dynamic,
    onSuccess:String->Void,
    onError:String->Void
    ):Void {
    var promise = Syntax.code(
        "window.__TAURI__.core.invoke('fluxer_solve_captcha', { challenge: {0} })",
        challenge
    );

    Syntax.code(
        "{0}.then({1}).catch(function(e) { {2}(String(e)); })",
        promise,
        onSuccess,
        onError
    );
}

    public static function pollIPAuthorization(ticket:String, onSuccess:Dynamic->Void, onError:String->Void):Void {
        var promise = Syntax.code(
            "window.__TAURI__.core.invoke('fluxer_poll_ip_authorization', {request: {ticket {0} } })",
            ticket
        );
        
        Syntax.code(
            "{0}.then({1}).catch(function(e) { {2}(String(e)); })",
            promise,
            onSuccess,
            onError
        );
    }
}
