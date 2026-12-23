#!/bin/sh
# 다시 만들기: ./build.sh  (맥의 개발자 명령줄 도구만 있으면 된다)
cd "$(dirname "$0")" && mkdir -p bin && clang -O2 -c src/sky.c -o bin/sky.o && clang -O2 -c src/pack.c -o bin/pack.o && swiftc -O -swift-version 5 -import-objc-header src/shim.h -o bin/star-whale.new src/*.swift bin/sky.o bin/pack.o -lz && mv -f bin/star-whale.new bin/star-whale && rm -f bin/*.o
