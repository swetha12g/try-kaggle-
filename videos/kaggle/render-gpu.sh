#!/usr/bin/env bash
# Strict Kaggle renderer: require NVIDIA NVENC and capture GPU telemetry.
set -Eeuo pipefail

: "${COMPOSITION:?Set COMPOSITION in the notebook configuration cell}"
: "${SLUG:?Set SLUG in the notebook configuration cell}"
CONCURRENCY="${CONCURRENCY:-4}"
OUTPUT="out/${SLUG}.mp4"
GPU_LOG="/kaggle/working/gpu-usage.log"
RENDER_LOG="/kaggle/working/remotion-render.log"
DMon_PID=""

cleanup() {
  if [[ -n "${DMon_PID}" ]]; then
    kill "${DMon_PID}" 2>/dev/null || true
    wait "${DMon_PID}" 2>/dev/null || true
  fi
}
trap cleanup EXIT

echo "===== GPU PREFLIGHT ====="
command -v nvidia-smi >/dev/null || {
  echo "ERROR: nvidia-smi is unavailable. Enable a Kaggle GPU accelerator." >&2
  exit 1
}
nvidia-smi
GPU_COUNT="$(nvidia-smi --query-gpu=name --format=csv,noheader | wc -l | tr -d ' ')"
if [[ "${GPU_COUNT}" -lt 1 ]]; then
  echo "ERROR: No NVIDIA GPU is visible to this notebook." >&2
  exit 1
fi
echo "Visible NVIDIA GPUs: ${GPU_COUNT}"

echo "===== REMOTION VERSION CHECK ====="
node -e '
const v = require("./node_modules/remotion/package.json").version.split(".").map(Number);
const min = [4, 0, 484];
const ok = v[0] > min[0] || (v[0] === min[0] &&
  (v[1] > min[1] || (v[1] === min[1] && v[2] >= min[2])));
console.log("Remotion:", require("./node_modules/remotion/package.json").version);
if (!ok) {
  console.error("ERROR: NVENC support requires Remotion >= 4.0.484 on Linux.");
  process.exit(1);
}
'

mkdir -p out
rm -f "${OUTPUT}" "${GPU_LOG}" "${RENDER_LOG}"

echo "===== CHROMIUM GPU DIAGNOSTIC (NON-FATAL) ====="
# This tests Chromium compositing/WebGL. It is separate from NVENC video encoding.
# Some Kaggle Chromium builds cannot expose chrome://gpu; do not treat that diagnostic
# page failure as proof that NVENC is unavailable.
if ! npx remotion gpu --gl=angle-egl --chrome-mode=chrome-for-testing --log=verbose; then
  echo "WARNING: Chromium GPU diagnostics did not complete. NVENC render validation follows."
fi

echo "===== START GPU TELEMETRY ====="
# dmon records per-GPU utilization, memory, power and clocks once per second.
nvidia-smi dmon -s pucm -d 1 -o DT > "${GPU_LOG}" 2>&1 &
DMon_PID="$!"
sleep 2

echo "===== RENDER: H.264 WITH REQUIRED NVIDIA NVENC ====="
# Do not add --x264-preset or --crf: those are software-encoder settings.
# 'required' makes the render fail if Remotion cannot initialize hardware encoding.
set -o pipefail
npx remotion render "${COMPOSITION}" "${OUTPUT}" \
  --concurrency="${CONCURRENCY}" \
  --codec=h264 \
  --hardware-acceleration=required \
  --video-bitrate=8M \
  --gl=angle-egl \
  --chrome-mode=chrome-for-testing \
  --chromium-options="--no-sandbox" \
  --log=verbose 2>&1 | tee "${RENDER_LOG}"

test -s "${OUTPUT}" || {
  echo "ERROR: Remotion completed without producing ${OUTPUT}." >&2
  exit 1
}
cp "${OUTPUT}" "/kaggle/working/${SLUG}.mp4"

echo "===== ENCODER CONFIRMATION ====="
if grep -Ei 'h264_nvenc|hardware accelerated: true' "${RENDER_LOG}"; then
  echo "NVENC evidence found in Remotion render log."
else
  echo "WARNING: Could not find the expected NVENC log text. Inspect the complete render log."
fi

echo "===== GPU UTILIZATION LOG ====="
echo "Saved to ${GPU_LOG}"
tail -n 20 "${GPU_LOG}" || true

echo "===== OUTPUT ====="
ls -lh "/kaggle/working/${SLUG}.mp4"
nvidia-smi
