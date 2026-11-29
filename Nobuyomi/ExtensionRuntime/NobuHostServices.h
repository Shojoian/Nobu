// What the app offers the extension host (nobuyomi.host.NativeServices): JavaScriptCore, and web
// views through a handler the app sets. Registered as JNI natives when the VM starts.
#ifndef NOBU_HOST_SERVICES_H
#define NOBU_HOST_SERVICES_H

#ifdef __cplusplus
extern "C" {
#endif

/// Handles a web view command (a method and JSON parameters). Called on Java threads; must not block.
typedef void (*nobu_web_handler)(const char *command, const char *params_json);

/// Sets the web view handler. Call before the VM starts; without it extensions have no WebView.
void nobu_set_web_handler(nobu_web_handler handler);

#ifdef __cplusplus
}
#endif

#endif
