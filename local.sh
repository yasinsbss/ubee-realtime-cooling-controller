#!/bin/sh
set -e
export VERILATOR_ROOT="$1"
B="$2"
"$1/bin/verilator" --binary --timing --top-module tb -Wno-fatal -Wno-PINMISSING -Wno-TIMESCALEMOD -j 4 -CFLAGS -std=c++20 -MAKEFLAGS 'CFG_CXXFLAGS_PCH_I=-include-pch CFG_GCH_IF_CLANG=.gch PYTHON3=python3' --Mdir "$B" -Icore -Irtl core/*.sv rtl/*.sv sim/tb.sv
"$B/Vtb"
