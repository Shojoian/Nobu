// Smoke test for the embedded Java runtime: boots it the way the app does (JNI_CreateJavaVM with
// the host JARs from <executable dir>/lib/app), starts the extension host and runs the calls given
// on the command line, printing each JSON result. Built for the iOS Simulator and run with
// `xcrun simctl spawn`, so the runtime is exercised on iOS before any UI is involved.
//
//   launcher <data dir> [<method> <params JSON>]...
#include <dirent.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <pthread.h>
#include <signal.h>
#include <stdbool.h>
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <jni.h>
#include "NobuHostServicesJNI.h"

static long long now_ms(void) {
    struct timeval tv;
    gettimeofday(&tv, NULL);
    return (long long)tv.tv_sec * 1000 + tv.tv_usec / 1000;
}

static char *jstr(JNIEnv *env, jstring s) {
    if (s == NULL) return strdup("(null)");
    const char *utf = (*env)->GetStringUTFChars(env, s, NULL);
    char *copy = strdup(utf);
    (*env)->ReleaseStringUTFChars(env, s, utf);
    return copy;
}

static int check_exception(JNIEnv *env, const char *where) {
    if (!(*env)->ExceptionCheck(env)) return 0;
    fprintf(stderr, "Java exception in %s:\n", where);
    (*env)->ExceptionDescribe(env);
    return 1;
}

// The app's guard (NobuJVM.c): signals sent with kill or pthread_kill don't reach the VM's crash
// handlers. Here each one is also written to stderr, so the log says which signal came and from where.
static const int guarded_signals[] = { SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGTRAP };
static struct sigaction vm_actions[NSIG];

static void write_number(long n) {
    char digits[24];
    int i = (int)sizeof(digits);
    bool negative = n < 0;
    unsigned long value = negative ? (unsigned long)(-n) : (unsigned long)n;
    do { digits[--i] = (char)('0' + value % 10); value /= 10; } while (value && i > 1);
    if (negative) digits[--i] = '-';
    write(2, digits + i, sizeof(digits) - (size_t)i);
}

static void log_signal(int sig, siginfo_t *info, const char *what) {
    write(2, "signal ", 7);
    write_number(sig);
    write(2, " code ", 6);
    write_number(info ? info->si_code : 0);
    write(2, " from pid ", 10);
    write_number(info ? info->si_pid : 0);
    write(2, what, strlen(what));
}

static void pass_faults_to_vm(int sig, siginfo_t *info, void *context) {
    if (info && (info->si_code == SI_USER || info->si_code == SI_QUEUE)) {
        log_signal(sig, info, ": sent, not a fault; left alone\n");
        return;
    }
    log_signal(sig, info, ": a fault; passed to the VM\n");
    struct sigaction *vm_action = &vm_actions[sig];
    if (vm_action->sa_flags & SA_SIGINFO) {
        vm_action->sa_sigaction(sig, info, context);
    } else if (vm_action->sa_handler == SIG_IGN) {
        return;
    } else if (vm_action->sa_handler == SIG_DFL) {
        signal(sig, SIG_DFL);
        raise(sig);
    } else {
        vm_action->sa_handler(sig);
    }
}

static void guard_sent_signals(void) {
    for (size_t i = 0; i < sizeof(guarded_signals) / sizeof(guarded_signals[0]); i++) {
        int sig = guarded_signals[i];
        struct sigaction current;
        if (sigaction(sig, NULL, &current) != 0) continue;
        bool installed = (current.sa_flags & SA_SIGINFO)
            ? current.sa_sigaction != NULL && current.sa_sigaction != pass_faults_to_vm
            : current.sa_handler != SIG_DFL && current.sa_handler != SIG_IGN;
        if (!installed) continue;
        vm_actions[sig] = current;
        struct sigaction guard = current;
        guard.sa_sigaction = pass_faults_to_vm;
        guard.sa_flags = current.sa_flags | SA_SIGINFO;
        sigaction(sig, &guard, NULL);
    }
}

struct run { int argc; char **argv; int status; };

static void *run_vm(void *arg) {
    struct run *r = arg;
    char exe[PATH_MAX], real[PATH_MAX];
    uint32_t size = sizeof(exe);
    if (_NSGetExecutablePath(exe, &size) != 0 || realpath(exe, real) == NULL) { r->status = 2; return NULL; }
    char *slash = strrchr(real, '/');
    *slash = '\0';

    // Class path: every JAR in <dir>/lib/app
    char appdir[PATH_MAX];
    snprintf(appdir, sizeof(appdir), "%s/lib/app", real);
    size_t cap = 1 << 16, len = 0;
    char *cp = malloc(cap);
    len += snprintf(cp, cap, "-Djava.class.path=");
    DIR *d = opendir(appdir);
    if (!d) { fprintf(stderr, "No %s\n", appdir); r->status = 2; return NULL; }
    struct dirent *e;
    // host.jar first, as the app orders it: its classes replace library ones of the same name.
    len += snprintf(cp + len, cap - len, "%s/host.jar", appdir);
    int jars = 1;
    while ((e = readdir(d))) {
        size_t n = strlen(e->d_name);
        if (n < 5 || strcmp(e->d_name + n - 4, ".jar") != 0 || strcmp(e->d_name, "host.jar") == 0) continue;
        len += snprintf(cp + len, cap - len, ":%s/%s", appdir, e->d_name);
        jars++;
    }
    closedir(d);
    fprintf(stderr, "Class path: %d JARs\n", jars);

    char tmp[PATH_MAX + 32];
    snprintf(tmp, sizeof(tmp), "-Djava.io.tmpdir=%s/tmp", r->argv[1]);
    char tmpdir[PATH_MAX + 16];
    snprintf(tmpdir, sizeof(tmpdir), "%s/tmp", r->argv[1]);
    mkdir(r->argv[1], 0755);
    mkdir(tmpdir, 0755);
    char errorfile[PATH_MAX + 32];
    snprintf(errorfile, sizeof(errorfile), "-XX:ErrorFile=%s/hs_err.log", r->argv[1]);

    JavaVMOption options[] = {
        { .optionString = cp },
        { .optionString = tmp },
        { .optionString = errorfile },
        // The app's options (NobuJVM.c), so a flag the VM doesn't know fails here (JNI_FALSE below).
        { .optionString = "-XX:+UseSerialGC" },
        { .optionString = "-Xms32m" },
        { .optionString = "-Xmx512m" },
        { .optionString = "-XX:MinHeapFreeRatio=10" },
        { .optionString = "-XX:MaxHeapFreeRatio=30" },
        { .optionString = "-XX:MaxMetaspaceSize=256m" },
        { .optionString = "-XX:CompressedClassSpaceSize=128m" },
        { .optionString = "-XX:ReservedCodeCacheSize=16m" },
        { .optionString = "-XX:MaxDirectMemorySize=64m" },
        { .optionString = "-XX:-UsePerfData" },
        { .optionString = "-Djdk.nio.maxCachedBufferSize=262144" },
        { .optionString = "-Xss2m" },
        { .optionString = "-Dfile.encoding=UTF-8" },
    };
    JavaVMInitArgs args = { .version = JNI_VERSION_21, .nOptions = sizeof(options) / sizeof(options[0]),
                            .options = options, .ignoreUnrecognized = JNI_FALSE };
    JavaVM *vm;
    JNIEnv *env;
    long long t = now_ms();
    jint rc = JNI_CreateJavaVM(&vm, (void **)&env, &args);
    if (rc != JNI_OK) { fprintf(stderr, "JNI_CreateJavaVM failed: %d\n", rc); r->status = 3; return NULL; }
    fprintf(stderr, "JVM created in %lld ms\n", now_ms() - t);
    guard_sent_signals();

    nobu_register_host_services(env);
    jclass bridge = (*env)->FindClass(env, "nobuyomi/host/NativeBridge");
    if (check_exception(env, "FindClass") || !bridge) { r->status = 4; return NULL; }
    jmethodID start = (*env)->GetStaticMethodID(env, bridge, "start", "(Ljava/lang/String;)Ljava/lang/String;");
    jmethodID call = (*env)->GetStaticMethodID(env, bridge, "call", "(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;");
    if (check_exception(env, "GetStaticMethodID")) { r->status = 4; return NULL; }

    t = now_ms();
    jstring result = (*env)->CallStaticObjectMethod(env, bridge, start, (*env)->NewStringUTF(env, r->argv[1]));
    if (check_exception(env, "start")) { r->status = 5; return NULL; }
    char *s = jstr(env, result);
    printf("start (%lld ms): %s\n", now_ms() - t, s);
    if (strstr(s, "\"error\"")) r->status = 5;
    free(s);

    for (int i = 2; i + 1 < r->argc && r->status == 0; i += 2) {
        t = now_ms();
        result = (*env)->CallStaticObjectMethod(env, bridge, call,
            (*env)->NewStringUTF(env, r->argv[i]), (*env)->NewStringUTF(env, r->argv[i + 1]));
        if (check_exception(env, r->argv[i])) { r->status = 6; break; }
        s = jstr(env, result);
        printf("%s (%lld ms): %.1500s\n", r->argv[i], now_ms() - t, s);
        if (strncmp(s, "{\"error\"", 8) == 0) r->status = 6;
        free(s);
        fflush(stdout);
    }
    return NULL;
}

int main(int argc, char **argv) {
    if (argc < 2) { fprintf(stderr, "usage: launcher <data dir> [<method> <params JSON>]...\n"); return 1; }
    setvbuf(stdout, NULL, _IOLBF, 0);
    // The interpreter recurses deeply: run the VM on a thread with a large stack, as the app does.
    struct run r = { argc, argv, 0 };
    pthread_attr_t attr;
    pthread_attr_init(&attr);
    pthread_attr_setstacksize(&attr, 16 << 20);
    pthread_t thread;
    pthread_create(&thread, &attr, run_vm, &r);
    pthread_join(thread, NULL);
    fprintf(stderr, "exit status %d\n", r.status);
    return r.status;
}
