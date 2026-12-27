# Offline Catalog14 retrieval experiment

Run only in the private Task B evidence directory with the frozen inputs. All commands
use CPU, one inference thread per process. No application assets are generated.
The only repository dependencies are the approved CleanRoom snapshot and the original
CR3B pilot supplied with the stage. Neither the test data nor model binaries belong in Git.

## Reproduce

Use Python 3.12, NumPy, onnxruntime, tokenizers, safetensors, tantivy and CPU PyTorch.
The evidence directory contains the exact environment, model receipts, versions and
the two reviewed UTF-8 question lists. Load the pinned Sefaria Space evaluation module
and benchmark in that directory. Never submit the internal data to the Space.

```sh
export OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 RAYON_NUM_THREADS=1
export TOKENIZERS_PARALLELISM=false HF_HUB_OFFLINE=1 PYTHONDONTWRITEBYTECODE=1
export PYTHONPATH="$REPO/tools/semantic_eval:$META/cleanroom-8278caf2/Tools/CleanRoom"
nice -n 10 python -m unittest -v test_eval
sha256sum -c FROZEN.sha256
nice -n 10 python -m audit
for model in lexical e5 mini potion bge qwen gemma
do
    nice -n 10 python -m baseline "$model"
done
nice -n 10 python -m improve
nice -n 10 python -m catalog "$STAGE/maayanot-combined-qa-evidence-1221/input/Catalog14"
nice -n 10 python -m reuse "$STAGE/maayanot-combined-qa-evidence-1221/input/Catalog14"
nice -n 10 python -m catalog "$STAGE/maayanot-combined-qa-evidence-1221/input/Catalog14" bge
nice -n 10 python -m storage
nice -n 10 python -m metrics
nice -n 10 python -m encode e5 mini potion bge qwen gemma
nice -n 10 python -m export
```

To rebuild instead of reusing a freeze, run `python -m freeze "$STAGE"` in a fresh
directory with learners.tsv, concepts.tsv and the pinned public-domain JPS Isaiah
translation. Verify against the frozen checksums before evaluating. Use a separate
output directory for each new model revision and test freeze. The Space encoder
resumes completed local shards by name, so never reuse the directory across inputs.

## Interpretation

- Use one intended address per question, including the original CR3B target for each
  legacy item. Select a single admitted edition for each address and verify it against
  the source ZIP. Include its immediate available neighbors. Other relevant passages
  may be unjudged. This sample does not measure whole-library recall or reader opening.
- Rank all documents by descending score. Ties use the frozen hash order. BM25 uses
  Hebrew normalization from CleanRoom. Model inputs use its visible passage text.
  Normalize pooled vectors before scoring. The task cap is 256 tokens (128 for MiniLM).
  Model quantization and stored document vector quantization are separate. The
  Catalog14 replay also checks the actual signed-byte document vectors.
- Primary selection uses Recall@10, including the six English legacy items. Apply
  the two-point floor to each of the six original kinds. Report English, Hebrew,
  Bavli and Yerushalmi slices as diagnostics. Rank changes are exploratory because
  this same test is used to select improvements. Percentile intervals use 5,000
  paired resamples of target works, preserving all queries within each sampled work.
- The first four trials use fixed settings. For reranking fit a six-feature pairwise
  model to training links only. Then fine-tune a rank-32 residual adapter on frozen E5
  features with in-batch contrastive loss. Neither trial alters the base weights.
- Report CPU process peak RSS and warm single-query latency including tokenization,
  encoding and ranking the entire sample. The independent Sefaria protocol ranks
  English translations by Hebrew or Aramaic source, with the Space prompts and
  model limits. Batch composition can affect quantized inference. No comparison
  against a privately held encoder can be inferred from these rankings.

The additional exploratory `reuse.py` trial compares the same existing Catalog14
vectors with and without conditional fusion. Apply 70/30 semantic/BM25 reciprocal
rank fusion (offset 60) only when the best BM25 passage shares four distinct
non-stop tokens with the query. Its comparator is the original mixed-precision
index, separate from the six trials on uniformly re-encoded passages. Confirm
with unseen questions and the actual device before changing the app.

The BGE byte trial uses the same conditional fusion rule, without fitting new
parameters. Compare its byte-vector retrieval with BGE and with the existing
Catalog14 vectors. Cost measurements cover only the encoder. The projected raw
index excludes scales, metadata, search structures, packages and temporary files.
