#!/bin/bash
# 120 Hz teshisi (5 sn, kendiliginden geri alir): VRR registerlari + gercek yenileme hizi olcumu.
# Kullanim: sudo bash scripts/xegfx-hz-teshis.sh
[ "$(id -u)" = 0 ] || { echo "Basina sudo ekleyin"; exit 1; }
O=/Users/${SUDO_USER:-mac}/xegfx-test-logs/hz-teshis-$(date +%Y%m%d-%H%M%S).txt
win() { sysctl -w debug.nvaccel_mmio_addr=$1 >/dev/null; sysctl -x debug.nvaccel_mmio_win | sed 's/.*Dump:0x//'; }
fc() { sysctl -w debug.nvaccel_mmio_addr=$((0x70040)) >/dev/null; sysctl -x debug.nvaccel_mmio_win | sed 's/.*Dump:0x//' | cut -c1-8; }
rate() { a=$(fc); t0=$(perl -MTime::HiRes=time -e 'print time'); sleep 1; b=$(fc); t1=$(perl -MTime::HiRes=time -e 'print time')
  perl -e '($a,$b,$t0,$t1)=@ARGV; sub u32{unpack("V",pack("H8",$_[0]))} printf "%.2f Hz\n",(u32($b)-u32($a))/($t1-$t0)' $a $b $t0 $t1; }
{
echo "trans 0x60000:"; win $((0x60000))
echo "vrr 0x60400:";  win $((0x60400))
echo "push 0x60a00:"; win $((0x60a00))
echo "pipe 0x70000:"; win $((0x70000))
echo "olcum 60: $(rate)"
sysctl -w debug.nvaccel_xe_vtotal=1920 >/dev/null
echo "vtotal yazildi; trans 0x60000:"; win $((0x60000))
echo "olcum 1920: $(rate)"
sysctl -w debug.nvaccel_xe_vtotal=0 >/dev/null
echo "geri alindi: $(rate)"
} > "$O" 2>&1
chown "${SUDO_USER:-mac}" "$O"; tail -3 "$O"; echo "Kaydedildi: $O  - Claude'a 'bitti' yazin."
