#include "NobuJVM.h"
#include "NobuHostServicesJNI.h"

#include <dlfcn.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "JNI/jni.h"

typedef jint (*CreateJavaVM)(JavaVM **, void **, void *);

static JavaVM *vm;
static jclass bridge;
static jmethodID call_method;
static pthread_mutex_t start_lock = PTHREAD_MUTEX_INITIALIZER;

static CreateJavaVM create_java_vm(void) {
    // Present only when the VM's static libraries are linked in (with -export_dynamic).
    return (CreateJavaVM)dlsym(RTLD_DEFAULT, "JNI_CreateJavaVM");
}

bool nobu_jvm_is_bundled(void) {
    return create_java_vm() != NULL;
}

/// A JSON error object; `detail` is escaped minimally (quotes, backslashes, control characters).
static char *error_json(const char *type, const char *detail) {
    size_t n = strlen(detail);
    char *escaped = malloc(n * 6 + 1), *p = escaped;
    for (const unsigned char *s = (const unsigned char *)detail; *s; s++) {
        if (*s == '"' || *s == '\\') { *p++ = '\\'; *p++ = (char)*s; }
        else if (*s < 0x20) { p += snprintf(p, 7, "\\u%04x", *s); }
        else { *p++ = (char)*s; }
    }
    *p = '\0';
    size_t size = strlen(escaped) + strlen(type) + 32;
    char *json = malloc(size);
    snprintf(json, size, "{\"error\":\"%s\",\"type\":\"%s\"}", escaped, type);
    free(escaped);
    return json;
}

static JNIEnv *attached_env(void) {
    JNIEnv *env = NULL;
    jint rc = (*vm)->GetEnv(vm, (void **)&env, JNI_VERSION_21);
    if (rc == JNI_EDETACHED) {
        // Threads stay attached: the app reuses a few long-lived worker threads.
        if ((*vm)->AttachCurrentThreadAsDaemon(vm, (void **)&env, NULL) != JNI_OK) return NULL;
    } else if (rc != JNI_OK) {
        return NULL;
    }
    return env;
}

/// Takes a pending Java exception and returns it as a JSON error.
static char *exception_json(JNIEnv *env, const char *where) {
    jthrowable thrown = (*env)->ExceptionOccurred(env);
    (*env)->ExceptionClear(env);
    char *json = NULL;
    if (thrown) {
        jclass throwable = (*env)->FindClass(env, "java/lang/Throwable");
        jmethodID to_string = (*env)->GetMethodID(env, throwable, "toString", "()Ljava/lang/String;");
        jstring text = (jstring)(*env)->CallObjectMethod(env, thrown, to_string);
        if (!(*env)->ExceptionCheck(env) && text) {
            const char *utf = (*env)->GetStringUTFChars(env, text, NULL);
            json = error_json(where, utf);
            (*env)->ReleaseStringUTFChars(env, text, utf);
        }
        (*env)->ExceptionClear(env);
    }
    return json ? json : error_json(where, "Java exception");
}

static char *take_string(JNIEnv *env, jstring s) {
    if (!s) return error_json("NullResult", "The extension host returned nothing");
    const char *utf = (*env)->GetStringUTFChars(env, s, NULL);
    char *copy = strdup(utf);
    (*env)->ReleaseStringUTFChars(env, s, utf);
    (*env)->DeleteLocalRef(env, s);
    return copy;
}

char *nobu_jvm_start(const char *class_path, const char *data_dir, const char *tmp_dir, int max_heap_mb) {
    pthread_mutex_lock(&start_lock);
    char *result = NULL;
    if (vm) {
        result = strdup("{\"ok\":true}");
        goto done;
    }
    CreateJavaVM create = create_java_vm();
    if (!create) {
        result = error_json("NotBundled", "This build doesn't include the Java runtime");
        goto done;
    }

    size_t cp_size = strlen(class_path) + 32;
    char *cp = malloc(cp_size);
    snprintf(cp, cp_size, "-Djava.class.path=%s", class_path);
    char tmp[2048], heap[64], errors[2048];
    snprintf(tmp, sizeof(tmp), "-Djava.io.tmpdir=%s", tmp_dir);
    snprintf(heap, sizeof(heap), "-Xmx%dm", max_heap_mb);
    snprintf(errors, sizeof(errors), "-XX:ErrorFile=%s/hs_err.log", data_dir);

    JavaVMOption options[] = {
        { .optionString = cp },
        { .optionString = tmp },
        { .optionString = heap },
        { .optionString = errors },
        // Threads the JVM starts (network, video lookups). The interpreter uses more stack per call
        // than a desktop JVM; 2 MB overflowed on some extensions' deep parsing.
        { .optionString = "-Xss4m" },
        { .optionString = "-Dfile.encoding=UTF-8" },
        { .optionString = "-Dsun.stdout.encoding=UTF-8" },
    };
    JavaVMInitArgs args = {
        .version = JNI_VERSION_21,
        .nOptions = sizeof(options) / sizeof(options[0]),
        .options = options,
        .ignoreUnrecognized = JNI_TRUE,
    };
    JNIEnv *env = NULL;
    jint rc = create(&vm, (void **)&env, &args);
    free(cp);
    if (rc != JNI_OK) {
        vm = NULL;
        char detail[64];
        snprintf(detail, sizeof(detail), "JNI_CreateJavaVM returned %d", rc);
        result = error_json("VMCreationFailed", detail);
        goto done;
    }

    nobu_register_host_services(env);
    jclass local = (*env)->FindClass(env, "nobuyomi/host/NativeBridge");
    if (!local) { result = exception_json(env, "FindClass"); goto done; }
    bridge = (jclass)(*env)->NewGlobalRef(env, local);
    (*env)->DeleteLocalRef(env, local);
    jmethodID start = (*env)->GetStaticMethodID(env, bridge, "start", "(Ljava/lang/String;)Ljava/lang/String;");
    call_method = (*env)->GetStaticMethodID(env, bridge, "call", "(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;");
    if (!start || !call_method) { result = exception_json(env, "GetStaticMethodID"); goto done; }

    jstring dir = (*env)->NewStringUTF(env, data_dir);
    jstring started = (jstring)(*env)->CallStaticObjectMethod(env, bridge, start, dir);
    (*env)->DeleteLocalRef(env, dir);
    result = (*env)->ExceptionCheck(env) ? exception_json(env, "start") : take_string(env, started);

done:
    pthread_mutex_unlock(&start_lock);
    return result;
}

char *nobu_jvm_call(const char *method, const char *params_json) {
    if (!vm || !bridge) return error_json("NotStarted", "The extension runtime hasn't started");
    JNIEnv *env = attached_env();
    if (!env) return error_json("AttachFailed", "Couldn't attach this thread to the Java VM");

    (*env)->PushLocalFrame(env, 16);
    jstring m = (*env)->NewStringUTF(env, method);
    jstring p = (*env)->NewStringUTF(env, params_json);
    jstring r = (jstring)(*env)->CallStaticObjectMethod(env, bridge, call_method, m, p);
    char *result = (*env)->ExceptionCheck(env) ? exception_json(env, method) : take_string(env, r);
    (*env)->PopLocalFrame(env, NULL);
    return result;
}

void nobu_jvm_free(char *string) {
    free(string);
}
