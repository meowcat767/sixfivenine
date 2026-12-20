
package ;

#if js
import js.Syntax;
#end

class FluxerBridge {
    public static function login(
        username:String,
        password:String,
        captchaToken:String,
        onSuccess:Dynamic->Void,
        onError:String->Void
    ):Void {
#if js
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
#else
        onError("Tauri authentication is not available in the experimental OpenFL build.");
#end
    }

    public static function submitMFA(
        ticket:String,
        code:String,
        onSuccess:Dynamic->Void,
        onError:String->Void
    ):Void {
#if js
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
#else
        onError("Tauri authentication is not available in the experimental OpenFL build.");
#end
    }

    public static function logout():Void {
#if js
        Syntax.code(
            "window.__TAURI__.core.invoke('fluxer_logout')"
        );
#end
    }

    public static function solveCaptcha(
        challenge:Dynamic,
        onSuccess:String->Void,
        onError:String->Void
    ):Void {
#if js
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
#else
        onError("Tauri captcha solving is not available in the experimental OpenFL build.");
#end
    }

    public static function pollIPAuthorization(ticket:String, onSuccess:Dynamic->Void, onError:String->Void):Void {
#if js
        var promise = Syntax.code(
            "window.__TAURI__.core.invoke('fluxer_poll_ip_authorization', { request: { ticket: {0} } })",
            ticket
        );
        
        Syntax.code(
            "{0}.then({1}).catch(function(e) { {2}(String(e)); })",
            promise,
            onSuccess,
            onError
        );
#else
        onError("Tauri IP authorization is not available in the experimental OpenFL build.");
#end
    }
}
