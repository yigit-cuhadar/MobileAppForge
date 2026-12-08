"""Command line.

  python -m forge_sound_training run --config <app.json> --store <gs://bucket | folder>
      --out <folder> --cache <folder>
  python -m forge_sound_training fetch --config <app.json> --store gs://<bucket> --to <folder>
  python -m forge_sound_training label --config <app.json> --store <gs://bucket | folder>
      [--add <night folder> ...] [--port 8765]

fetch copies what a run reads (the nights, the gold set, the live release)
into a local folder, so a run outlives a short-lived token. A bucket is
read (and, for labels, written) with GOOGLE_ACCESS_TOKEN.
Errors print a safe message or only their type, as a run's log may be
public; --verbose prints them whole, for this machine.
"""

import argparse
import os
import sys

from .config import Config, TrainingError
from .store import open_store


def main(argv=None):
    parser = argparse.ArgumentParser(prog="forge_sound_training")
    parser.add_argument("--verbose", action="store_true")
    commands = parser.add_subparsers(dest="command", required=True)
    run = commands.add_parser("run")
    fetch = commands.add_parser("fetch")
    label = commands.add_parser("label")
    for command in (run, fetch, label):
        command.add_argument("--config", required=True)
        command.add_argument("--store", required=True)
    run.add_argument("--out", required=True)
    run.add_argument("--cache", required=True)
    fetch.add_argument("--to", required=True)
    label.add_argument("--add", nargs="*", default=[])
    label.add_argument("--port", type=int, default=8765)
    args = parser.parse_args(argv)
    try:
        config = Config.load(args.config)
        store = open_store(args.store, os.environ.get("GOOGLE_ACCESS_TOKEN"))
        if args.command == "run":
            from .run import run as train_run
            from .train import base_weights

            train_run(config, store, args.out, base_weights(args.cache))
            with open(os.path.join(args.out, "report.txt"), encoding="utf-8") as f:
                print(f.read(), end="")
        elif args.command == "fetch":
            from .store import LocalStore, copy

            copy(store, LocalStore(args.to), config)
        else:
            from .gold import GoldSet
            from .label_page import Labelling, serve
            from .nights import night_folders

            if args.add:
                gold = GoldSet.load(store, config)
                known = set(night_folders(store, config))
                for folder in args.add:
                    if folder not in known:
                        raise TrainingError("No such night in the store")
                    gold.add_night(folder)
                gold.save(store, config)
            serve(Labelling(store, config), args.port)
    except Exception as error:
        if args.verbose:
            raise
        message = str(error) if isinstance(error, TrainingError) else type(error).__name__
        print(f"Failed: {message}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
