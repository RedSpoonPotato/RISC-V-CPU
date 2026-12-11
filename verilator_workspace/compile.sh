#!/bin/bash
clear
echo "### Starting Compilation ###\n"


# "--lint-only" instead of "--binary to not waste time building a C++ model"
# can possily speed up by using "-j 0" to use more cores
verilator --lint-only --top cpu_top -f project.f --error-limit 10 \
    -Wno-IMPLICITSTATIC -Wno-PINMISSING -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC \
    +define+DEBUG

echo "\n### Finished Compilation ###\n"

