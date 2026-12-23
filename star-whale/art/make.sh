#!/bin/sh
# 고래 그림을 고친 뒤 다시 찍기: art/make.sh
cd "$(dirname "$0")" && echo '#include <zlib.h>' > z.h && swiftc -O -swift-version 5 -parse-as-library -import-objc-header z.h -o book Dots.swift Whale.swift book.swift -lz && taskpolicy -c utility ./book ../whale.dat; rm -f book z.h
