"""Trains, exports and compares sound classifiers for forge_night_capture.

What it gives an app: a training run over the nights an app keeps in a
training store (each night a zip of segments and a manifest with its night
log and the user's labels), a model exported as a Core ML sound classifier
that SoundAnalysis takes (`SNClassifySoundRequest(mlModel:)`, the input
forge_night_capture's iOS side loads) and as TFLite, and a report that
compares it with the live model on a fixed gold set, per class, counts
only. Also a local page to label the gold set's clips.

How an app wires it up: a JSON config (labels, the label for none, the
night capture's threshold, the store's layout) and a store, a local folder
or a Cloud Storage bucket read with an access token; then
`python -m forge_sound_training fetch` (the bucket to a folder), `run`
(training, macOS for the comparison) and `label` (the page). The app
ships a model itself.

Main pieces: `yamnet` (YAMNet from Google's Apache 2.0 weights, features
included), `store`, `nights` (reading the store), `train` (a head on frozen
embeddings, trained on each clip's best window), `export`, `evaluate`
(SoundAnalysis through `classify.swift`, the report), `gold` and
`label_page`.

Setup outside the code: Python 3.11+, torch, numpy and h5py; coremltools
and litert-torch to export (a CI job installs `requirements.lock`, exact
versions with hashes, then this package without its dependencies); macOS
(Xcode's swiftc, afconvert) to compare and to decode AAC; network to fetch the base weights once.
"""
