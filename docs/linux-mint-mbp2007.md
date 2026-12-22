# Running Freefall on Linux Mint (MacBook Pro 2007)

This guide covers running Freefall smoothly on **Linux Mint** (Cinnamon, MATE, or XFCE) on a **2007 MacBook Pro (Core 2 Duo, 2–4 GB RAM, NVIDIA GeForce 8600M GT, X11)**.

## Why dedicated tuning matters on a 2007 MacBook Pro

1. **X11 without PipeWire**: Linux Mint defaults to X11 (and Mint 20/21 uses PulseAudio without `libpipewire-0.3`). Building `freefall-linux` without `--features pipewire` removes the `libpipewire-0.3.so.0` runtime dependency completely.
2. **No AVX / VNNI (Core 2 Duo)**: The baseline `x86_64` Rust build uses SSE2 (supported by Core 2 Duo). Avoid local ONNX `parakeet:v3` int8 STT (which requires VNNI for accurate int8 inference and ~1.5 GB RAM); use a cloud provider or `whisper:small` with `FREEFALL_STT_THREADS=2`.
3. **2 cores & 2–4 GB RAM**: Sending smaller screenshots (`FREEFALL_MAX_WIDTH=960`, which scales a 1440×900 screen to 720×450 using the fast 2×2 box-average path) cuts CPU usage, memory, and upload/VLM latency by ~4×.

## Prerequisites on Linux Mint

```bash
sudo apt update
sudo apt install -y git curl build-essential at-spi2-core
```

- **Python 3.11+**: Linux Mint 22 includes Python 3.12. On Linux Mint 21 (Python 3.10), install [`uv`](https://docs.astral.sh/uv/) so it fetches Python 3.12 automatically:
  ```bash
  curl -LsSf https://astral.sh/uv/install.sh | sh
  ```
- **Rust**:
  ```bash
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
  ```

## One-command setup

```bash
make linux-mint
```

This builds `.venv` (Python brain), compiles `clients/target/release/freefall-linux` for X11, and creates `.venv/bin/freefall-mint` (and `~/.local/bin/freefall-mint` if `~/.local/bin` exists).

## Usage

1. **Offline test (fake screen, no API key needed)**:
   ```bash
   freefall-mint --demo --fake --text "show me a dry run"
   ```
2. **Real X11 desktop (dry-run, default)**:
   ```bash
   freefall-mint --text "what is on my screen?"
   ```
3. **Private mode (one app only, e.g. Firefox or terminal)**:
   ```bash
   freefall-mint --private firefox --mode background --text "open a new tab"
   ```
   Press `Esc` twice at any time to stop.

## Optional: Building an X11-only AppImage

If you want a single portable AppImage on Linux Mint without PipeWire:

```bash
clients/linux/packaging/build-appimage.sh --no-pipewire
```
