// 調査用: 落ちた瞬間に、落ちたスレッドの場所（画像・基点・番地）を標準エラーに書く
#include <dlfcn.h>
#include <execinfo.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static void where(int sig) {
    void *frames[80]; int n = backtrace(frames, 80); char line[1600], name[128] = "";
    pthread_getname_np(pthread_self(), name, sizeof name);
    int len = snprintf(line, sizeof line, "\nWHERE signal=%d main=%d thread=%s frames=%d\n", sig, pthread_main_np(), name, n);
    write(2, line, len);
    for (int i = 0; i < n; i++) {
        Dl_info info; memset(&info, 0, sizeof info); dladdr(frames[i], &info);
        len = snprintf(line, sizeof line, "WHERE|%d|%s|%p|%p|%s\n", i, info.dli_fname ?: "?", info.dli_fbase, frames[i], info.dli_sname ?: "?");
        write(2, line, len < (int)sizeof line ? len : (int)sizeof line - 1);
    }
    signal(sig, SIG_DFL); raise(sig);
}

__attribute__((constructor)) static void start(void) {
    if (!strstr(getprogname(), "testing-helper") && !strstr(getprogname(), "xctest")) return;
    void *warm[2]; backtrace(warm, 2);
    int signals[] = {SIGTRAP, SIGILL, SIGABRT, SIGSEGV, SIGBUS};
    for (int i = 0; i < 5; i++) { struct sigaction a = {0}; a.sa_handler = where; a.sa_flags = SA_NODEFER; sigaction(signals[i], &a, NULL); }
    write(2, "WHERE ready\n", 12);
}
