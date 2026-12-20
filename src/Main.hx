package ;

import haxe.ui.HaxeUIApp;

class Main {
    public static function main() {
        #if js
        js.Browser.document.body.style.margin = "0";
        js.Browser.document.body.style.width = "100vw";
        js.Browser.document.body.style.height = "100vh";
        js.Browser.document.body.style.overflow = "hidden";
        js.Browser.document.body.style.backgroundColor = "#17191f";
        js.Browser.console.log("659 HaxeUI starting");
        #end

        var app = new HaxeUIApp();
        app.ready(function() {
            #if js
            js.Browser.console.log("659 HaxeUI ready");
            #end
            app.addComponent(new MainView());

            app.start();
        });
    }
}
