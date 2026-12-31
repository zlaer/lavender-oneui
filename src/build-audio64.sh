#!/bin/bash
set -e
clang -target aarch64-linux-android35 -march=armv8-a -O2 -fPIE -fvisibility=hidden -fno-stack-protector -ffreestanding -fno-builtin -c /mnt/c/oneui-lavender/audio_service_64.c -o /tmp/audio_service_64.o
ld.lld -pie -z now -z relro --hash-style=gnu --no-undefined -dynamic-linker /system/bin/linker64 -e _start \
  /tmp/audio_service_64.o \
  /mnt/c/oneui-lavender/v64/libhidlbase.so \
  /mnt/c/oneui-lavender/v64/liblog.so \
  /mnt/c/oneui-lavender/v64/libc.so \
  /mnt/c/oneui-lavender/v64/libc++.so \
  -o /mnt/c/oneui-lavender/audio_service_64
file /mnt/c/oneui-lavender/audio_service_64
ls -la /mnt/c/oneui-lavender/audio_service_64
readelf -d /mnt/c/oneui-lavender/audio_service_64 | grep -E "NEEDED|FLAGS|SONAME"
readelf -l /mnt/c/oneui-lavender/audio_service_64 | grep -E "INTERP|Requesting"
readelf -sW --dyn-syms /mnt/c/oneui-lavender/audio_service_64 | grep UND
