# Speech bench

Throwaway code for [Benchmark the speech models](https://github.com/brzzdev/SimpleDictation/issues/8). Never merge it.

SpeechBench is a sandboxed app, run from the shell, that transcribes the benchmark recording with four transcribe.cpp models and Apple's two transcribers. `results/` holds every Transcript and timing. The recording and the models aren't here.

To run it, clone transcribe.cpp 0.6.0 as `../tcpp`, and put the release's `TranscribeCpp.xcframework` in `../tcpp/bindings/swift/build-apple/`. Put the models in one folder as `cohere.gguf`, `nano.gguf`, `parakeet.gguf`, and `qwen3.gguf`, using the versions pinned in the [model research](https://github.com/brzzdev/SimpleDictation/blob/5ffafa4acc70c3dd34ffc530c20e36e23217cd4f/docs/research/speech-models.md). In another, put 16 kHz mono clips cut from `macbook-2.wav`:

| Clip | From | To |
| --- | ---: | ---: |
| `short.wav` | 17.1 s | 27.9 s |
| `medium.wav` | 17.1 s | 46.1 s |
| `full.wav` | 17.1 s | 73.0 s |

```sh
TUIST_DEVELOPMENT_TEAM=<team ID> ./build.sh <models folder> <clips folder>
app=.build/SpeechBench.app/Contents/MacOS/SpeechBench
$app sandbox
$app batch --config cohere-clean --model cohere --style clean --clips full,medium,short > results.jsonl
$app batch --config cohere-cold --model cohere --fresh-copy --clips short --repeats 1
$app batch --config qwen3-vocabulary --model qwen3 --vocabulary
$app parakeet-live --config parakeet-live --model parakeet --repeats 1
$app apple --config apple-speech --apple speech
$app apple --config apple-dictation-live --apple dictation --vocabulary --live --repeats 1
python3 score.py results.jsonl
```
