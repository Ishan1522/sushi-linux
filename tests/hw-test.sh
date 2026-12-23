#!/bin/bash
# Unit tests for lib/hw.sh pure functions + a smoke test of live detection.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# shellcheck source=../lib/hw.sh
source lib/hw.sh

fail=0
expect() { # expect <expected> <description> <actual>
    if [ "$1" = "$3" ]; then printf '  ok   %s\n' "$2"
    else printf '  FAIL %s: expected %s, got %s\n' "$2" "$1" "$3"; fail=1; fi
}

echo "GPU classification:"
expect old     "Intel Sandy Bridge HD 3000 (8086:0126)" "$(hw_gpu_classify 8086 0126)"
expect old     "Intel Ironlake (8086:0042)"             "$(hw_gpu_classify 8086 0042)"
expect old     "Intel Q35 (8086:29c2)"                  "$(hw_gpu_classify 8086 29c2)"
expect old     "Intel GM45 (8086:2a42)"                 "$(hw_gpu_classify 8086 2a42)"
expect old     "Intel Pineview (8086:a011)"             "$(hw_gpu_classify 8086 a011)"
expect modern  "Intel Ivy Bridge (8086:0166)"           "$(hw_gpu_classify 8086 0166)"
expect modern  "Intel Haswell (8086:0412)"              "$(hw_gpu_classify 8086 0412)"
expect modern  "Intel Skylake (8086:1912)"              "$(hw_gpu_classify 8086 1912)"
expect modern  "Intel Coffee Lake (8086:3e92)"          "$(hw_gpu_classify 8086 3e92)"
expect modern  "Intel Alder Lake (8086:4680)"           "$(hw_gpu_classify 8086 4680)"
expect modern  "Intel Arc (8086:56a0)"                  "$(hw_gpu_classify 8086 56a0)"
expect old     "AMD Radeon 9600 R300 (1002:4150)"       "$(hw_gpu_classify 1002 4150)"
expect old     "AMD Radeon X1300 R500 (1002:7142)"      "$(hw_gpu_classify 1002 7142)"
expect modern  "AMD HD 5770 (1002:68b8)"                "$(hw_gpu_classify 1002 68b8)"
expect modern  "AMD RX 580 (1002:67df)"                 "$(hw_gpu_classify 1002 67df)"
expect modern  "AMD RX 6800 (1002:73bf)"                "$(hw_gpu_classify 1002 73bf)"
expect nvidia  "NVIDIA GTX 1060 (10de:1c03)"            "$(hw_gpu_classify 10de 1c03)"
expect virtual "QEMU std VGA (1234:1111)"               "$(hw_gpu_classify 1234 1111)"
expect virtual "virtio-gpu (1af4:1050)"                 "$(hw_gpu_classify 1af4 1050)"
expect virtual "VMware SVGA (15ad:0405)"                "$(hw_gpu_classify 15ad 0405)"
expect virtual "VirtualBox (80ee:beef)"                 "$(hw_gpu_classify 80ee beef)"
expect unknown "unknown vendor"                         "$(hw_gpu_classify abcd 0001)"
expect modern  "uppercase hex accepted"                 "$(hw_gpu_classify 8086 3E92)"

echo "Role recommendation:"
hw_ram_mb() { echo 8000; }; hw_gpu_best() { echo "modern 8086 1912"; }
hw_recommend; expect desktop "8 GB + modern GPU" "$REC_ROLE"
hw_gpu_best() { echo "old 8086 0126"; }
hw_recommend; expect desktop "old GPU still gets Plasma" "$REC_ROLE"
hw_gpu_best() { echo "virtual 1234 1111"; }
hw_recommend; expect desktop "virtual GPU still gets Plasma" "$REC_ROLE"
hw_gpu_best() { echo none; }
hw_recommend; expect lite "no GPU" "$REC_ROLE"
hw_gpu_best() { echo "modern 8086 1912"; }; hw_ram_mb() { echo 2048; }
hw_recommend; expect lite "2 GB RAM even with a modern GPU" "$REC_ROLE"
hw_gpu_best() { echo "nvidia 10de 1c03"; }; hw_ram_mb() { echo 16000; }
hw_recommend; expect desktop "NVIDIA with 16 GB" "$REC_ROLE"

echo "Effects tier:"
hw_ram_mb() { echo 16000; }; hw_gpu_best() { echo "modern 8086 1912"; }
expect full  "modern GPU, 16 GB" "$(hw_perf_tier)"
hw_gpu_best() { echo "nvidia 10de 1c03"; }
expect full  "NVIDIA, 16 GB" "$(hw_perf_tier)"
hw_ram_mb() { echo 4000; }; hw_gpu_best() { echo "modern 8086 1912"; }
expect light "modern GPU but only 4 GB" "$(hw_perf_tier)"
hw_ram_mb() { echo 16000; }; hw_gpu_best() { echo "virtual 1234 1111"; }
expect light "virtual GPU" "$(hw_perf_tier)"
hw_gpu_best() { echo "old 8086 0126"; }
expect light "old GPU" "$(hw_perf_tier)"

echo "Smoke test (live detection on this machine):"
unset -f hw_ram_mb hw_gpu_best
source lib/hw.sh
hw_summary | sed 's/^/  /'
[ -n "$(hw_firmware)" ] || { echo "  FAIL firmware"; fail=1; }

[ "$fail" -eq 0 ] && echo "all hw tests passed"
exit "$fail"
