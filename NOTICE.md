# Credits and third-party notices

OpenListen started from code written by others. Thank you.

| What | Where it's used | License |
|---|---|---|
| [FreeBee](https://github.com/lucataco/beefree) by lucataco: the Bee protocol port, CoreBluetooth client, audio decrypt and ADTS capture, local pipeline, SwiftUI app, widget, `beekit` Mac CLI and research notes | `App/`, `tools/beekit/`, `docs/PROTOCOL.md`, `docs/research/` (imported December 2026 and renamed) | MIT |
| [jkmills/bee-wearable-ble](https://github.com/jkmills/bee-wearable-ble): the original reverse engineering of the Bee's BLE protocol | `docs/PROTOCOL.md` | MIT |
| [FluidAudio](https://github.com/FluidInference/FluidAudio): Parakeet ASR, Silero VAD, pyannote diarization on Core ML | `App/BeeKit` (Swift package dependency) | Apache-2.0 |
| NVIDIA Parakeet TDT 0.6B v3 weights | downloaded at runtime by FluidAudio | CC-BY-4.0 (attribution required in the app's About screen) |
| pyannote speaker-diarization-community-1 | downloaded at runtime by FluidAudio | see the model card |
| [MLX Swift LM](https://github.com/ml-explore/mlx-swift-lm) (Apple): runs open models on the iPhone's GPU | `Packages/OpenListenKit` (`OpenListenLocal`) | MIT |
| [swift-transformers](https://github.com/huggingface/swift-transformers) (Hugging Face): tokenizers | `Packages/OpenListenKit` (`OpenListenLocal`) | Apache-2.0 |
| [LFM3 1.7B](https://huggingface.co/LiquidAI/LFM3-1.7B-MLX-4bit) weights by Liquid AI | downloaded at runtime when you choose it, never bundled | LFM Open License v1.0 (free for organizations under US$10M annual revenue) |

OpenListen isn't affiliated with Bee or Amazon. "Bee" names the hardware it talks to.
