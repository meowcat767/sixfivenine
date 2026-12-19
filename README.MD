# 659 - A client for Fluxer

[![Cross-platform prerelease](https://github.com/meowcat767/sixfivenine/actions/workflows/prerelease.yml/badge.svg)](https://github.com/meowcat767/sixfivenine/actions/workflows/prerelease.yml)

### Building
1. Clone the project.
2. Install Haxe, and then HaxeUI with `haxelib install haxeui-core; haxelib install haxeui-html5`, then build with `haxe html5.hxml`.
3. Install Tauri with `npm install -D @tauri-apps/cli`
4. Install RustUp.
5. Run `npx tauri build` to build the final executable.

### Experimental OpenFL build
Install `lime`, `openfl`, `actuate`, and `haxeui-openfl`, then run:
`haxelib run lime build <linux|mac|windows> -release`