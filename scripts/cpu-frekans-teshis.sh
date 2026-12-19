#!/bin/bash
# CPU frekans / güç sınırı teşhisi (Core Ultra 9 285H, macOS 26)
# Kullanım: sudo bash scripts/cpu-frekans-teshis.sh
# Yük altında P/E çekirdek saatlerini ve paket gücünü ölçer, sonucu ~/xegfx-test-logs altına yazar.
set -u
[ "$(id -u)" = 0 ] || { echo "sudo ile çalıştırın: sudo bash $0"; exit 1; }
OUT="${SUDO_USER:+/Users/$SUDO_USER}/xegfx-test-logs/cpu-teshis-$(date +%Y%m%d-%H%M%S).txt"
mkdir -p "$(dirname "$OUT")"
T=$(mktemp -d)
cat > "$T/b.c" <<'EOF'
#include <stdio.h>
#include <stdlib.h>
#include <pthread.h>
#include <stdint.h>
#include <cpuid.h>
#include <mach/mach_time.h>
static double now(){static mach_timebase_info_data_t tb; if(!tb.denom) mach_timebase_info(&tb); return (double)mach_absolute_time()*tb.numer/tb.denom/1e9;}
static int ctype(){unsigned a,b,c,d; __cpuid_count(0x1a,0,a,b,c,d); unsigned t=a>>24; return t==0x40?'P':t==0x20?'E':'?';}
static double secs;
static void* run(void*p){uint64_t x=3; double t0=now(), g=0; long it=0;
 while(now()-t0<secs){double t=now(); for(int i=0;i<20000000;i++){__asm__ volatile("imul %0,%0\n\timul %0,%0\n\timul %0,%0\n\timul %0,%0":"+r"(x));}
  double gg=12.0*20000000/(now()-t)/1e9; if(gg>g) g=gg; it++;}
 *(double*)p=g; return 0;}
int main(int c,char**v){int n=atoi(v[1]); secs=atof(v[2]); pthread_t th[64]; double g[64];
 for(int i=0;i<n;i++) pthread_create(&th[i],0,run,&g[i]);
 for(int i=0;i<n;i++) pthread_join(th[i],0);
 printf("  %2d iş parçacığı, en yüksek ölçülen GHz:",n); for(int i=0;i<n;i++) printf(" %.2f",g[i]); printf("\n");}
EOF
clang -O1 -o "$T/b" "$T/b.c" -lpthread 2>/dev/null || { echo "clang bulunamadı (xcode-select --install)"; exit 1; }

{
echo "=== CPU Frekans Teşhisi $(date) ==="
sysctl -n machdep.cpu.brand_string
pmset -g batt | tail -1
pmset -g | grep -E 'lowpowermode|powermode'
sysctl machdep.xcpm.mode machdep.xcpm.hard_plimit_max_100mhz_ratio machdep.xcpm.soft_plimit_max_100mhz_ratio machdep.xcpm.lpm_plimit_max_100mhz_ratio machdep.xcpm.lpm_enabled machdep.xcpm.power_source machdep.xcpm.ratio_changes_total
pmset -g therm | grep -E 'Limit|CPUs'
for load in 1 16; do
  echo; echo "--- Yük: $load iş parçacığı (8 sn) ---"
  "$T/b" $load 8 &
  BP=$!
  sleep 1
  powermetrics --samplers cpu_power -i 1500 -n 4 2>/dev/null \
    | grep -E 'Package Power|CPU Power|frequency|IA power|GT power|Package|Cores' \
    | grep -viE 'idle|residency' | sed 's/^/  /' | head -60
  wait $BP
done
echo
echo "--- Boştayken (3 sn) ---"
powermetrics --samplers cpu_power -i 1500 -n 2 2>/dev/null | grep -E 'Package Power|CPU Average frequency|System Average frequency' | sed 's/^/  /'
} 2>&1 | tee "$OUT"
[ -n "${SUDO_USER:-}" ] && chown "$SUDO_USER" "$OUT"
rm -rf "$T"
echo; echo "Kaydedildi: $OUT"
