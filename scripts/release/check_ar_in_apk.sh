#!/usr/bin/env bash
# Checks that a BUILT apk still has the AR face filters' pieces after the code shrinker (R8) ran. The unit tests cannot see this: they never run R8, and a release build once
# had MediaPipe's detectForVideo rewritten to return nothing (2026-11-27), so the filters silently never worked.
#
#   scripts/release/check_ar_in_apk.sh <apk>            # prints OK or the first problem, exit code 0 / 1
set -uo pipefail
APK="${1:?usage: check_ar_in_apk.sh <apk>}"
[ -f "$APK" ] || { echo "no such file: $APK"; exit 2; }
fail=0
bad() { echo "PROBLEM: $*"; fail=1; }

LIST=$(unzip -l "$APK")
for f in assets/ar/face_landmarker.task assets/ar/meshes/crown.bin assets/ar/meshes/glasses_frame.bin assets/ar/meshes/butterfly.bin assets/ar/sprites/heart.png assets/ar/sprites/flower_wreath.png; do
  grep -q " $f\$" <<<"$LIST" || bad "$f is not in the apk"
done
# every phone type the apk is built for (it may be just one: a single-platform build) must carry MediaPipe's native library
ABIS=$(grep -oE "lib/[a-z0-9_-]+/libflutter\.so" <<<"$LIST" | cut -d/ -f2)
[ -n "$ABIS" ] || bad "no phone type found in the apk (no libflutter.so)"
for abi in $ABIS; do
  grep -q "lib/$abi/libmediapipe_tasks_jni.so" <<<"$LIST" || bad "MediaPipe's native library for $abi is missing"
done

# everything the dex files say, once
STR=$(for d in $(awk '{print $4}' <<<"$LIST" | grep -E '^classes[0-9]*\.dex$'); do unzip -p "$APK" "$d" | strings; done)
need() { grep -qF -- "$1" <<<"$STR" || bad "$2 (looked for: $1)"; }
need "com/google/mediapipe/tasks/vision/facelandmarker/FaceLandmarker" "the face finder's class was renamed or removed by the shrinker"
need "com/google/mediapipe/tasks/vision/facelandmarker/FaceLandmarkerResult" "the face finder's result class was removed by the shrinker (detectForVideo would return nothing)"
need "mouthSmileLeft" "the code that reads the smile from the face finder's result was removed (its result is thought to be always null)"
need "ar/face_landmarker.task" "the model path is gone"
need "no face: trying the picture turned" "the orientation retry is gone"
need "ar/sprites/" "the sprite loader is gone"

if [ $fail -eq 0 ]; then echo "OK: the AR face filters are intact in $APK"; else echo "The AR face filters would NOT work in this apk."; fi
exit $fail
