/*
 * IdeaPadEPP — Arrow Lake (Core Ultra 9 285H) HWP istek düzeltmesi, macOS 26 / XCPM için.
 *
 * Sorun: XCPM, IA32_HWP_REQUEST'e (MSR 0x774) EPP=0x80 ("dengeli") ve 100 MHz birimli bir tavan yazıyor.
 * Arrow Lake hibrit çekirdeklerinin HWP birimleri 100 MHz değil; tavan bu yüzden düşük kalıyor ve
 * güç sınırında çekirdekler ~0.5 GHz'e kadar düşüyor.
 *
 * Bu kext yalnızca istek üzerine (sysctl) çalışır; yüklenince hiçbir şey yazmaz.
 *
 * Kalıcı mod (debug.ideapad_epp_hwp=1): XCPM'in kendi bayrağı _xcpm_hwp_enabled 0 yapılır; XCPM o zaman
 * HWP_REQUEST yerine HWP açıkken donanımın görmezden geldiği IA32_PERF_CTL'e yazar. Her çekirdeğe bir kez
 * max = kendi en yüksek HWP değeri, desired = 0 (donanım otonom), EPP yazılır. Bekçi her 2 sn yalnızca bayrağı
 * OKUR (rendezvous yok); XCPM bayrağı 1'e geri çekerse bir kez yeniden uygular.
 * Bayrağın adresi kullanıcı alanından verilir (debug.ideapad_epp_kaddr = "bayrak printf komut", çekirdek
 * dosyasındaki statik adresler); kext KASLR kaymasını printf'ten hesaplar ve bayrağı 1 yapan
 * `movl $1, _xcpm_hwp_enabled(%rip)` komutunun baytlarını doğrular. Eşleşmezse hiçbir şey yazmaz.
 *   sysctl debug.ideapad_epp_info        -> her çekirdeğin HWP_CAPABILITIES/REQUEST, oran, kısıt nedeni, PL1/PL2
 *   sysctl -w debug.ideapad_epp_epp=16   -> uygulanacak EPP (0 = en hızlı, 255 = en tasarruflu), varsayılan 0x10
 *   sysctl -w debug.ideapad_epp_apply=1  -> tüm çekirdeklere: max = kendi en yüksek HWP değeri, desired = 0 (otonom), EPP
 *   sysctl -w debug.ideapad_epp_apply=2  -> ilk okunan özgün değerlere geri döndür
 *   kmutil unload -b org.local.IdeaPadEPP -> özgün değerleri geri yazar ve çıkar
 *
 * Güvenlik: MSR okumaları çekirdeğin hataya dayanıklı rdmsr_carefully'si ile yapılır. Yazma yalnızca
 * CPUID.06H HWP+EPP bildiriyorsa, o çekirdekte IA32_PM_ENABLE.HWP=1 ise ve 0x774 hatasız okunduysa yapılır;
 * ayrılmış bitler (63:43) ve paket kontrol biti (42) sıfır tutulur.
 */
#include <mach/mach_types.h>
#include <libkern/libkern.h>
#include <libkern/OSAtomic.h>
#include <sys/sysctl.h>
#include <sys/errno.h>

extern int  cpu_number(void);
extern void mp_rendezvous_no_intrs(void (*action)(void *), void *arg);
extern int  rdmsr_carefully(uint32_t msr, uint32_t *lo, uint32_t *hi);
extern void delay(int usec);
#include <kern/thread_call.h>
#include <kern/clock.h>

#define MAXCPU 64
#define MSR_PM_ENABLE      0x770
#define MSR_HWP_CAP        0x771
#define MSR_HWP_REQ        0x774
#define MSR_PERF_STATUS    0x198
#define MSR_CORE_LIMITS    0x64F
#define MSR_RAPL_UNIT      0x606
#define MSR_PKG_PL         0x610

struct pcpu {
    int      seen;
    char     type;          /* 'P' Lion Cove, 'E' Skymont, '?' */
    int      ok_pm, ok_cap, ok_req, ok_ps, ok_lim;
    uint64_t pm, cap, req, ps, lim;
    int      have_orig;
    uint64_t orig;
    int      wrote;
};

static struct pcpu g_cpu[MAXCPU];
static int  g_epp = 0x20;
static int  g_min = -1;            /* -1: özgün min'i koru */
static int  g_applied;
static uint64_t g_rapl_unit, g_pkg_pl;
static int  g_ok_unit, g_ok_pl;
static volatile SInt32 g_busy;
static char g_buf[8192];
static volatile uint32_t *g_flag;     /* _xcpm_hwp_enabled (kaydırılmış) */
static int  g_hwp_mode;               /* 1: XCPM HWP yazımı kapalı, bizim isteğimiz geçerli */
static int  g_rearms, g_kaddr_ok;
static thread_call_t g_watch;

static inline void cpuid(uint32_t leaf, uint32_t sub, uint32_t r[4])
{
    __asm__ volatile("cpuid" : "=a"(r[0]), "=b"(r[1]), "=c"(r[2]), "=d"(r[3]) : "a"(leaf), "c"(sub));
}

static inline int rd(uint32_t msr, uint64_t *v)
{
    uint32_t lo = 0, hi = 0;
    if (rdmsr_carefully(msr, &lo, &hi)) return 0;
    *v = ((uint64_t)hi << 32) | lo;
    return 1;
}

static inline void wr(uint32_t msr, uint64_t v)
{
    __asm__ volatile("wrmsr" :: "c"(msr), "a"((uint32_t)v), "d"((uint32_t)(v >> 32)) : "memory");
}

static void act_read(void *arg)
{
    int n = cpu_number();
    if (n < 0 || n >= MAXCPU) return;
    struct pcpu *c = &g_cpu[n];
    uint32_t r[4];
    cpuid(0x1a, 0, r);
    c->type = (r[0] >> 24) == 0x40 ? 'P' : (r[0] >> 24) == 0x20 ? 'E' : '?';
    c->ok_pm  = rd(MSR_PM_ENABLE, &c->pm);
    c->ok_cap = rd(MSR_HWP_CAP, &c->cap);
    c->ok_req = rd(MSR_HWP_REQ, &c->req);
    c->ok_ps  = rd(MSR_PERF_STATUS, &c->ps);
    c->ok_lim = rd(MSR_CORE_LIMITS, &c->lim);
    if (c->ok_req && !c->have_orig) { c->orig = c->req; c->have_orig = 1; }
    if (n == 0) {
        g_ok_unit = rd(MSR_RAPL_UNIT, &g_rapl_unit);
        g_ok_pl   = rd(MSR_PKG_PL, &g_pkg_pl);
    }
    c->seen = 1;
}

static void act_write(void *arg)
{
    int mode = *(int *)arg;             /* 1 uygula, 2 geri al */
    int n = cpu_number();
    if (n < 0 || n >= MAXCPU) return;
    struct pcpu *c = &g_cpu[n];
    uint64_t pm, cap, req;
    c->wrote = 0;
    if (!rd(MSR_PM_ENABLE, &pm) || !(pm & 1)) return;
    if (!rd(MSR_HWP_CAP, &cap) || !rd(MSR_HWP_REQ, &req)) return;
    if (!c->have_orig) { c->orig = req; c->have_orig = 1; }
    uint64_t v;
    if (mode == 2) {
        v = c->orig;
    } else {
        uint64_t hi  = cap & 0xff;                       /* bu çekirdeğin en yüksek HWP değeri */
        uint64_t mn  = g_min >= 0 ? (uint64_t)g_min : (req & 0xff);
        if (mn > hi) mn = hi;
        v = (req & (0x3ffull << 32))                     /* aktivite penceresi korunur */
          | ((uint64_t)(g_epp & 0xff) << 24)
          | (0ull << 16)                                 /* desired = 0: donanım otonom seçsin */
          | (hi << 8)
          | mn;
    }
    v &= (1ull << 42) - 1;                               /* paket kontrolü ve ayrılmış bitler sıfır */
    wr(MSR_HWP_REQ, v);
    c->wrote = 1;
}

static int lock_busy(void)   { return OSCompareAndSwap(0, 1, &g_busy); }
static void unlock_busy(void){ g_busy = 0; }

static int h_info(struct sysctl_oid *oidp, void *a1, int a2, struct sysctl_req *req)
{
    if (!lock_busy()) return EBUSY;
    for (int i = 0; i < MAXCPU; i++) g_cpu[i].seen = 0;
    mp_rendezvous_no_intrs(act_read, NULL);
    size_t len = 0;
    len += snprintf(g_buf + len, sizeof(g_buf) - len,
                    "IdeaPadEPP 1.1  epp_hedef=0x%02x min=%d uygulandi=%d hwp_modu=%d xcpm_bayrak=%d yeniden=%d\n",
                    g_epp, g_min, g_applied, g_hwp_mode, g_flag ? (int)*g_flag : -1, g_rearms);
    if (g_ok_unit && g_ok_pl) {
        unsigned pu = 1u << (g_rapl_unit & 0xf);
        unsigned pl1 = (unsigned)(g_pkg_pl & 0x7fff), pl2 = (unsigned)((g_pkg_pl >> 32) & 0x7fff);
        len += snprintf(g_buf + len, sizeof(g_buf) - len,
                        "PKG_POWER_LIMIT=0x%016llx PL1=%u.%02uW(%s) PL2=%u.%02uW(%s) kilit=%d\n",
                        g_pkg_pl, pl1 / pu, (pl1 % pu) * 100 / pu, (g_pkg_pl >> 15) & 1 ? "acik" : "kapali",
                        pl2 / pu, (pl2 % pu) * 100 / pu, (g_pkg_pl >> 47) & 1 ? "acik" : "kapali",
                        (int)((g_pkg_pl >> 63) & 1));
    }
    for (int i = 0; i < MAXCPU && len + 200 < sizeof(g_buf); i++) {
        struct pcpu *c = &g_cpu[i];
        if (!c->seen) continue;
        uint32_t q = (uint32_t)c->req;
        len += snprintf(g_buf + len, sizeof(g_buf) - len,
            "cpu%-2d %c pm=%llu cap[hi=%llu gu=%llu eff=%llu lo=%llu] req=0x%08x[min=%u max=%u des=%u epp=0x%02x]%s oran=%llu kisit=0x%08llx\n",
            i, c->type, c->ok_pm ? (c->pm & 1) : 9ull,
            c->cap & 0xff, (c->cap >> 8) & 0xff, (c->cap >> 16) & 0xff, (c->cap >> 24) & 0xff,
            q, q & 0xff, (q >> 8) & 0xff, (q >> 16) & 0xff, q >> 24,
            c->ok_req ? "" : "(okunamadi)",
            c->ok_ps ? ((c->ps >> 8) & 0xff) : 0ull, c->ok_lim ? c->lim : 0ull);
    }
    unlock_busy();
    return SYSCTL_OUT(req, g_buf, len + 1);
}

static int h_apply(struct sysctl_oid *oidp, void *a1, int a2, struct sysctl_req *req)
{
    int v = g_applied;
    int err = sysctl_handle_int(oidp, &v, 0, req);
    if (err || !req->newptr) return err;
    if (v != 1 && v != 2) return EINVAL;
    if (!lock_busy()) return EBUSY;
    mp_rendezvous_no_intrs(act_write, &v);
    int n = 0;
    for (int i = 0; i < MAXCPU; i++) n += g_cpu[i].wrote;
    g_applied = (v == 1) ? n : 0;
    printf("IdeaPadEPP: mode %d, %d cpu written (epp=0x%02x)\n", v, n, g_epp);
    unlock_busy();
    return 0;
}

static int h_epp(struct sysctl_oid *oidp, void *a1, int a2, struct sysctl_req *req)
{
    int v = g_epp;
    int err = sysctl_handle_int(oidp, &v, 0, req);
    if (err || !req->newptr) return err;
    if (v < 0 || v > 255) return EINVAL;
    g_epp = v;
    return 0;
}

static int h_min(struct sysctl_oid *oidp, void *a1, int a2, struct sysctl_req *req)
{
    int v = g_min;
    int err = sysctl_handle_int(oidp, &v, 0, req);
    if (err || !req->newptr) return err;
    if (v < -1 || v > 255) return EINVAL;
    g_min = v;
    return 0;
}

static void apply_all(void)
{
    int m = 1;
    mp_rendezvous_no_intrs(act_write, &m);
    int n = 0;
    for (int i = 0; i < MAXCPU; i++) n += g_cpu[i].wrote;
    g_applied = n;
}

static void arm_watch(void)
{
    uint64_t dl;
    clock_interval_to_deadline(2, NSEC_PER_SEC, &dl);
    thread_call_enter_delayed(g_watch, dl);
}

static void watch_fn(thread_call_param_t p0, thread_call_param_t p1)
{
    if (!g_hwp_mode || !g_flag) return;
    if (*g_flag != 0 && lock_busy()) {
        *g_flag = 0;
        __asm__ volatile("mfence" ::: "memory");
        apply_all();
        g_rearms++;
        unlock_busy();
        printf("IdeaPadEPP: XCPM HWP bayragi geri acilmis, yeniden uygulandi (%d)\n", g_rearms);
    }
    if (g_hwp_mode) arm_watch();
}

static uint64_t parse_hex(const char **pp)
{
    const char *p = *pp; uint64_t v = 0;
    while (*p == ' ') p++;
    if (p[0] == '0' && (p[1] == 'x' || p[1] == 'X')) p += 2;
    for (;; p++) {
        int d = (*p >= '0' && *p <= '9') ? *p - '0' : (*p >= 'a' && *p <= 'f') ? *p - 'a' + 10 :
                (*p >= 'A' && *p <= 'F') ? *p - 'A' + 10 : -1;
        if (d < 0) break;
        v = (v << 4) | (uint64_t)d;
    }
    *pp = p;
    return v;
}

static int h_kaddr(struct sysctl_oid *oidp, void *a1, int a2, struct sysctl_req *req)
{
    char in[128] = {0};
    if (!req->newptr) {
        char o[96];
        int n = snprintf(o, sizeof(o), "flag=%p ok=%d", (void *)g_flag, g_kaddr_ok);
        return SYSCTL_OUT(req, o, (size_t)n + 1);
    }
    if (g_hwp_mode) return EBUSY;
    size_t len = req->newlen < sizeof(in) - 1 ? req->newlen : sizeof(in) - 1;
    int err = SYSCTL_IN(req, in, len);
    if (err) return err;
    const char *p = in;
    uint64_t sflag = parse_hex(&p), sprintf_ = parse_hex(&p), sinsn = parse_hex(&p);
    uint64_t slide = (uint64_t)(uintptr_t)&printf - sprintf_;
    g_kaddr_ok = 0; g_flag = NULL;
    if (!sflag || !sprintf_ || !sinsn || (slide & 0xfffff)) return EINVAL;   /* KASLR kayması 1 MB katı olmalı */
    const uint8_t *insn = (const uint8_t *)(uintptr_t)(sinsn + slide);
    uint64_t flag = sflag + slide;
    int32_t rel;
    memcpy(&rel, insn + 2, 4);
    if (insn[0] != 0xc7 || insn[1] != 0x05 || insn[6] != 1 || insn[7] || insn[8] || insn[9] ||
        (uint64_t)((int64_t)(uintptr_t)insn + 10 + rel) != flag) {
        printf("IdeaPadEPP: kaddr dogrulanamadi, hicbir sey yazilmadi\n");
        return EINVAL;
    }
    uint32_t cur = *(volatile uint32_t *)(uintptr_t)flag;
    if (cur > 1) return EINVAL;
    g_flag = (volatile uint32_t *)(uintptr_t)flag;
    g_kaddr_ok = 1;
    printf("IdeaPadEPP: _xcpm_hwp_enabled dogrulandi (deger %u)\n", cur);
    return 0;
}

static int h_hwp(struct sysctl_oid *oidp, void *a1, int a2, struct sysctl_req *req)
{
    int v = g_hwp_mode;
    int err = sysctl_handle_int(oidp, &v, 0, req);
    if (err || !req->newptr) return err;
    if (v != 0 && v != 1) return EINVAL;
    if (v == g_hwp_mode) return 0;
    if (v == 1 && !g_kaddr_ok) return ENXIO;
    if (!lock_busy()) return EBUSY;
    if (v == 1) {
        *g_flag = 0;
        __asm__ volatile("mfence" ::: "memory");
        apply_all();
        g_hwp_mode = 1;
        arm_watch();
    } else {
        g_hwp_mode = 0;
        thread_call_cancel(g_watch);
        *g_flag = 1;                 /* XCPM bir sonraki oran değişiminde kendi isteğini yazar */
        __asm__ volatile("mfence" ::: "memory");
    }
    unlock_busy();
    printf("IdeaPadEPP: hwp modu %d (cpu %d, epp 0x%02x)\n", v, g_applied, g_epp);
    return 0;
}

SYSCTL_PROC(_debug, OID_AUTO, ideapad_epp_info, CTLTYPE_STRING | CTLFLAG_RD | CTLFLAG_LOCKED, 0, 0, h_info, "A", "");
SYSCTL_PROC(_debug, OID_AUTO, ideapad_epp_apply, CTLTYPE_INT | CTLFLAG_RW | CTLFLAG_LOCKED, 0, 0, h_apply, "I", "");
SYSCTL_PROC(_debug, OID_AUTO, ideapad_epp_epp, CTLTYPE_INT | CTLFLAG_RW | CTLFLAG_LOCKED, 0, 0, h_epp, "I", "");
SYSCTL_PROC(_debug, OID_AUTO, ideapad_epp_kaddr, CTLTYPE_STRING | CTLFLAG_RW | CTLFLAG_LOCKED, 0, 0, h_kaddr, "A", "");
SYSCTL_PROC(_debug, OID_AUTO, ideapad_epp_hwp, CTLTYPE_INT | CTLFLAG_RW | CTLFLAG_LOCKED, 0, 0, h_hwp, "I", "");
SYSCTL_PROC(_debug, OID_AUTO, ideapad_epp_min, CTLTYPE_INT | CTLFLAG_RW | CTLFLAG_LOCKED, 0, 0, h_min, "I", "");

kern_return_t ideapad_epp_start(kmod_info_t *ki, void *d)
{
    uint32_t r[4];
    cpuid(6, 0, r);
    if (!(r[0] & (1u << 7)) || !(r[0] & (1u << 10))) {
        printf("IdeaPadEPP: CPUID.06H HWP/EPP yok, yuklenmiyor\n");
        return KERN_FAILURE;
    }
    g_watch = thread_call_allocate(watch_fn, NULL);
    if (!g_watch) return KERN_FAILURE;
    sysctl_register_oid(&sysctl__debug_ideapad_epp_kaddr);
    sysctl_register_oid(&sysctl__debug_ideapad_epp_hwp);
    sysctl_register_oid(&sysctl__debug_ideapad_epp_info);
    sysctl_register_oid(&sysctl__debug_ideapad_epp_apply);
    sysctl_register_oid(&sysctl__debug_ideapad_epp_epp);
    sysctl_register_oid(&sysctl__debug_ideapad_epp_min);
    printf("IdeaPadEPP: yuklendi (yazma yok, yalnizca istek uzerine)\n");
    return KERN_SUCCESS;
}

kern_return_t ideapad_epp_stop(kmod_info_t *ki, void *d)
{
    if (!lock_busy()) return KERN_FAILURE;
    if (g_hwp_mode) {
        g_hwp_mode = 0;
        *g_flag = 1;
    }
    if (g_applied) {
        int m = 2;
        mp_rendezvous_no_intrs(act_write, &m);
        g_applied = 0;
    }
    sysctl_unregister_oid(&sysctl__debug_ideapad_epp_min);
    sysctl_unregister_oid(&sysctl__debug_ideapad_epp_epp);
    sysctl_unregister_oid(&sysctl__debug_ideapad_epp_apply);
    sysctl_unregister_oid(&sysctl__debug_ideapad_epp_info);
    sysctl_unregister_oid(&sysctl__debug_ideapad_epp_hwp);
    sysctl_unregister_oid(&sysctl__debug_ideapad_epp_kaddr);
    for (int i = 0; i < 200; i++) {          /* çalışan/bekleyen bekçi bitene kadar (en çok ~2 sn) */
        thread_call_cancel(g_watch);
        if (thread_call_free(g_watch)) break;
        delay(10000);
    }
    unlock_busy();
    return KERN_SUCCESS;
}
