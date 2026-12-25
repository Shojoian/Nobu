// The app's own handlers for the signals the Java VM takes over, installed right after the VM starts.
//
// The VM (OpenJDK's Zero interpreter) installs handlers for SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGPIPE and
// SIGXFSZ that run for every thread in the app. On iOS each of them first asks for the interrupted
// instruction's address, which Zero doesn't implement (os_bsd_zero.cpp, ucontext_get_pc: ShouldNotCall), so
// any of these signals stops the whole app with abort(). The commonest is SIGPIPE: a write to a network
// connection the other side has closed, as when a video's stream changes. iOS sends it to the app as a whole,
// so the thread it lands on can be the main thread, idle or busy.
//
// These handlers take their place. SIGPIPE and SIGXFSZ are let pass, as the VM meant to (the write still
// fails with EPIPE). The others pass the first time they arrive at an instruction. A real fault happens again
// at once at the same instruction on the same thread: then the system's own handling comes back, and the app
// stops there, with a crash report that shows where it really failed.
//
// Each signal is also written, as one line, to the file descriptor given to nobu_signal_net_install.

#ifndef NOBU_SIGNAL_NET_H
#define NOBU_SIGNAL_NET_H

#include <mach/mach_time.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>
#include <sys/ucontext.h>
#include <unistd.h>

static const int nobu_net_signals[] = { SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGTRAP, SIGPIPE, SIGXFSZ };
static int nobu_net_log = -1;
static uint64_t nobu_net_window;
static __thread uintptr_t nobu_net_last_pc;
static __thread uint64_t nobu_net_last_at;

static uintptr_t nobu_net_pc(void *context) {
    ucontext_t *uc = (ucontext_t *)context;
    if (!uc || !uc->uc_mcontext) return 0;
#if defined(__arm64e__)
    return (uintptr_t)__darwin_arm_thread_state64_get_pc(uc->uc_mcontext->__ss);
#elif defined(__arm64__)
    return (uintptr_t)uc->uc_mcontext->__ss.__pc;
#elif defined(__x86_64__)
    return (uintptr_t)uc->uc_mcontext->__ss.__rip;
#else
    return 0;
#endif
}

/// Writes `n` in decimal or, with `hex`, in hexadecimal: only write(2), which a signal handler may call.
static void nobu_net_number(uint64_t n, bool hex) {
    if (nobu_net_log < 0) return;
    char digits[24];
    int i = (int)sizeof(digits);
    unsigned base = hex ? 16 : 10;
    do { digits[--i] = "0123456789abcdef"[n % base]; n /= base; } while (n && i > 0);
    write(nobu_net_log, digits + i, sizeof(digits) - (size_t)i);
}

static void nobu_net_text(const char *text) {
    if (nobu_net_log >= 0) write(nobu_net_log, text, strlen(text));
}

static void nobu_net_handler(int sig, siginfo_t *info, void *context) {
    uintptr_t pc = nobu_net_pc(context);
    uint64_t now = mach_absolute_time();
    // A full pipe or file is no fault: the call that caused it already returns an error.
    bool passes = sig == SIGPIPE || sig == SIGXFSZ;
    bool repeated = !passes && pc != 0 && pc == nobu_net_last_pc && now - nobu_net_last_at < nobu_net_window;

    nobu_net_text("signal ");
    nobu_net_number((uint64_t)sig, false);
    nobu_net_text(" code ");
    nobu_net_number((uint64_t)(uint32_t)(info ? info->si_code : 0), false);
    nobu_net_text(" from pid ");
    nobu_net_number((uint64_t)(uint32_t)(info ? info->si_pid : 0), false);
    nobu_net_text(" address 0x");
    nobu_net_number((uint64_t)(uintptr_t)(info ? info->si_addr : 0), true);
    nobu_net_text(" pc 0x");
    nobu_net_number((uint64_t)pc, true);
    nobu_net_text(repeated ? ": a fault, the app stops here\n" : ": let pass\n");

    if (passes) return;
    if (repeated) {
        signal(sig, SIG_DFL);
        return;
    }
    nobu_net_last_pc = pc;
    nobu_net_last_at = now;
}

/// Installs the handlers in place of the VM's. Call right after JNI_CreateJavaVM. `log_fd` may be -1.
static void nobu_signal_net_install(int log_fd) {
    nobu_net_log = log_fd;
    mach_timebase_info_data_t timebase;
    mach_timebase_info(&timebase);
    // 100 ms: a fault comes back within microseconds; a sent signal at the same idle spot comes much later.
    nobu_net_window = (uint64_t)100000000 * timebase.denom / timebase.numer;
    for (size_t i = 0; i < sizeof(nobu_net_signals) / sizeof(nobu_net_signals[0]); i++) {
        struct sigaction action;
        memset(&action, 0, sizeof(action));
        action.sa_sigaction = nobu_net_handler;
        action.sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESTART;
        sigemptyset(&action.sa_mask);
        sigaction(nobu_net_signals[i], &action, NULL);
    }
}

#endif
