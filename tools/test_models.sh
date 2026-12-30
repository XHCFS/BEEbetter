#!/bin/sh
# runs the tests that load the bundled ONNX models, using the runtime the onnxruntime package ships for Linux
lib=$(dirname "$(find "${PUB_CACHE:-$HOME/.pub-cache}/hosted/pub.dev" -path '*onnxruntime-*/linux/libonnxruntime.so.*' | head -1)")
tmp=$(mktemp -d) && ln -s "$lib"/libonnxruntime.so.* "$tmp/libonnxruntime.so"
LD_LIBRARY_PATH="$tmp:$lib" flutter test test/models/text_mood.dart test/models/voice_mood.dart test/models/meaning.dart test/models/clean_voice.dart "$@"
