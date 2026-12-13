# DryRun DSA

DryRun DSA is a LeetCode learning project with an interactive problem-solving website and a Remotion-based video production workflow. The video pipeline combines React/Remotion compositions with Kokoro-82M text-to-speech to create narrated, step-by-step algorithm walkthroughs.

## Repository at a glance

| Path | Purpose |
| --- | --- |
| `src/`, `public/` | Website source and static assets |
| `videos/` | Remotion video project and rendering assets |
| `videos/kaggle/` | Kaggle notebook and reusable GPU render script |
| `VIDEO_INSTRUCTIONS.md` | Video creation standards, architecture, and production workflow |
| `PROBLEM_SETUP.md` | Problem setup guidance |
| `SEO_INSTRUCTIONS.md`, `SEO_INTEGRATION.md` | SEO guidance and integration notes |

## System architecture diagram

The animated end-to-end architecture below shows the repository components, Kaggle execution stages, CPU/GPU boundaries, NVENC encoding, outputs, and validation signals.

![DryRun DSA animated architecture](docs/architecture/dryrun-dsa-architecture.svg)

Open [the standalone animated SVG](docs/architecture/dryrun-dsa-architecture.svg) to inspect or zoom the full-resolution diagram.

## Video production architecture

- **Video renderer:** Remotion 4.x with React.
- **Output target:** 1920 × 1080, 30 FPS, H.264 MP4.
- **Narration:** Kokoro-82M through `kokoro-js` and ONNX Runtime.
- **Timing:** Audio manifests define scene timing so narration and visual states stay synchronized.
- **Visual language:** Shared claymorphism components and animated data structures.

Read [VIDEO_INSTRUCTIONS.md](VIDEO_INSTRUCTIONS.md) before creating or changing a video. It defines the expected teaching structure, narration style, synchronization rules, and visual standards.

## Render a video on Kaggle

The Kaggle workflow is designed to run the video render on a hosted NVIDIA GPU instead of requiring a powerful local GPU.

### 1. Configure the Kaggle notebook

Open [the Kaggle rendering notebook](videos/kaggle/render_dryrundsa_kaggle.ipynb) and import it into Kaggle.

In the notebook settings:

1. Select an available NVIDIA GPU accelerator (for example, T4 x2 or P100, if offered by your account).
2. Enable Internet access so the notebook can install dependencies and retrieve the Kokoro model when needed.
3. Review the configuration cell before running all cells.

The notebook currently checks out the video source repository configured in `REPO_URL`. Update `REPO_URL` and `BRANCH` if your video source lives elsewhere.

### 2. Set the render configuration

The notebook configuration cell exposes these values:

| Setting | Meaning |
| --- | --- |
| `REPO_URL` | Git repository containing the Remotion `videos/` project |
| `BRANCH` | Source branch to check out |
| `COMPOSITION` | Remotion composition ID registered in `Root.tsx` |
| `SLUG` | Output filename without the `.mp4` extension |
| `SKIP_AUDIO` | Set to `True` when the required audio and manifest are already present |
| `CONCURRENCY` | Number of concurrent Remotion rendering workers |

### 3. Run the notebook

Run the notebook cells in order. The setup cell installs Node.js and the browser dependencies, checks out the source project, installs npm dependencies, and ensures the Remotion browser is available. Unless `SKIP_AUDIO=True`, the audio cell prepares the Kokoro model cache and runs the audio generation script.

The final cell calls:

```bash
videos/kaggle/render-gpu.sh
```

The script performs GPU preflight checks, checks the installed Remotion version, runs a Chromium GPU diagnostic, starts NVIDIA utilization telemetry, and invokes Remotion with hardware acceleration required. It fails rather than silently accepting a CPU-only video encoder fallback.

### 4. Retrieve and inspect the output

On successful completion, the MP4 is copied to:

```text
/kaggle/working/<SLUG>.mp4
```

Diagnostic logs are also written to the Kaggle working directory:

| File | Contents |
| --- | --- |
| `remotion-render.log` | Detailed Remotion render output |
| `gpu-usage.log` | NVIDIA device utilization telemetry |

Inspect the logs and the final MP4 before treating a render as validated.

## Understanding GPU acceleration

There are two distinct GPU-related operations in this workflow:

1. **Chromium GPU compositing:** Remotion uses Chromium to render frames. ANGLE EGL is selected for Linux GPU compositing where the Kaggle browser/driver stack supports it.
2. **Hardware video encoding:** Remotion is configured to require NVIDIA hardware acceleration for H.264 encoding (NVENC). If the installed Remotion version or available GPU/driver stack cannot initialize the required encoder, the render should fail.

These settings do not mean every part of a Remotion composition runs on the GPU. React execution, JavaScript animation logic, much of SVG/CSS work, audio generation, and other application work can still use the CPU. Selecting T4 x2 also does not merge both GPUs into one device; utilization should be checked per GPU in the telemetry.

The current renderer checks for Remotion **4.0.484 or newer** before starting the hardware-accelerated render. Keep the lockfile and installed package versions aligned.

## Local development

The website and video project have their own package configuration. For video work, use the `videos/` directory:

```bash
cd videos
npm ci
npx remotion studio
```

To render locally, use a composition ID registered by the Remotion project:

```bash
npx remotion render <CompositionId> out/<video-slug>.mp4
```

The Kaggle GPU script is intended for the configured Linux/Kaggle environment; it is not a universal local rendering command.

## Important notes

- Do not commit generated MP4s, dependency directories, or other large transient render artifacts unless the project explicitly requires them.
- Keep narration segments, audio manifests, and visual state transitions synchronized.
- Use the shared components in `videos/src/components/ClayPrimitives.tsx` rather than introducing unrelated visual styles.
- A successful notebook execution is not, by itself, proof of GPU acceleration. Confirm the Remotion logs, NVIDIA telemetry, and resulting video.
