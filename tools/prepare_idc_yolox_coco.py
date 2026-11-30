"""Build a private COCO dataset from local images and bbox-only labels."""
from __future__ import annotations

import argparse
import hashlib
import json
import random
import shutil
from pathlib import Path

from PIL import Image, ImageDraw


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--images", type=Path, action="append", required=True,
                        help="Image folder; may be supplied more than once")
    parser.add_argument("--rendered-pdfs", type=Path)
    parser.add_argument("--labels", type=Path, action="append", required=True,
                        help="Reviewed label JSON; may be supplied more than once")
    parser.add_argument("--merged-labels-output", type=Path,
                        help="Optional path for the merged, hash-keyed annotations")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--val-count", type=int, default=4)
    args = parser.parse_args()

    candidates = []
    for image_dir in args.images:
        candidates.extend(sorted(p for p in image_dir.iterdir()
                                 if p.is_file() and p.suffix.lower() in
                                 {".jpg", ".jpeg", ".png", ".webp"}))
    if args.rendered_pdfs:
        candidates.extend(sorted(args.rendered_pdfs.glob("*.png")))
    unique_sources = {}
    for source in candidates:
        unique_sources.setdefault(sha256(source), source)
    sources = sorted(unique_sources.values())
    keyed = {sha256(path): path for path in sources}
    if not 0 <= args.val_count < len(sources):
        raise SystemExit("Validation count must be zero or between one and image count minus one")

    labels = {}
    for label_path in args.labels:
        document = json.loads(label_path.read_text(encoding="utf-8"))
        for image_hash, entry in document.items():
            if image_hash in labels and labels[image_hash] != entry:
                raise SystemExit(f"Conflicting annotations for image hash {image_hash[:12]}")
            labels[image_hash] = entry
    if args.merged_labels_output:
        args.merged_labels_output.parent.mkdir(parents=True, exist_ok=True)
        args.merged_labels_output.write_text(
            json.dumps(labels, indent=2), encoding="utf-8")

    if set(labels) != set(keyed):
        raise SystemExit(f"Every image must be labeled: images={len(keyed)} labels={len(labels)}")

    random.Random(20261012).shuffle(sources)
    if args.val_count == 0:
        # Keep all samples in training. Mirror the set into val only because
        # YOLOX's trainer requires a validation loader; these metrics are
        # in-sample and must not be presented as an independent evaluation.
        train_paths = list(sources)
        val_list = list(sources)
    else:
        val_paths = set(sources[:args.val_count])
        train_paths = [p for p in sources if p not in val_paths]
        val_list = [p for p in sources if p in val_paths]
    args.output.mkdir(parents=True, exist_ok=True)

    def write_split(name: str, split_paths: list[Path]) -> int:
        image_dir = args.output / f"{name}2017"
        image_dir.mkdir(parents=True, exist_ok=True)
        yolo_dir = args.output / "labels" / f"{name}2017"
        yolo_dir.mkdir(parents=True, exist_ok=True)
        reference_dir = args.output / "references" / f"{name}2017"
        reference_dir.mkdir(parents=True, exist_ok=True)
        coco_images, annotations = [], []
        annotation_id = 1
        for image_id, source in enumerate(split_paths, start=1):
            key = sha256(source)
            entry = labels[key]
            if entry["width"] <= 0 or entry["height"] <= 0:
                raise SystemExit(f"Invalid dimensions for image key {key[:8]}")
            image_name = f"{image_id:06d}{source.suffix.lower()}"
            shutil.copyfile(source, image_dir / image_name)
            coco_images.append({"id": image_id, "file_name": image_name,
                                "width": entry["width"], "height": entry["height"]})
            boxes = entry.get("boxes", [entry["bbox"]] if "bbox" in entry else [])
            yolo_lines = []
            for x1, y1, x2, y2 in boxes:
                if not (0 <= x1 < x2 <= entry["width"] and 0 <= y1 < y2 <= entry["height"]):
                    raise SystemExit(f"Invalid box in image key {key[:8]}")
                box_width, box_height = x2 - x1, y2 - y1
                center_x, center_y = x1 + box_width / 2, y1 + box_height / 2
                yolo_lines.append(
                    f"0 {center_x / entry['width']:.8f} {center_y / entry['height']:.8f} "
                    f"{box_width / entry['width']:.8f} {box_height / entry['height']:.8f}"
                )
                annotations.append({"id": annotation_id, "image_id": image_id,
                                    "category_id": 1,
                                    "bbox": [x1, y1, box_width, box_height],
                                    "area": box_width * box_height, "iscrowd": 0})
                annotation_id += 1
            (yolo_dir / f"{image_id:06d}.txt").write_text(
                "\n".join(yolo_lines) + ("\n" if yolo_lines else ""), encoding="utf-8")
            with Image.open(source) as original:
                reference = original.convert("RGB")
            draw = ImageDraw.Draw(reference)
            for box_index, (x1, y1, x2, y2) in enumerate(boxes, start=1):
                draw.rectangle((x1, y1, x2 - 1, y2 - 1), outline="#ff2525", width=max(2, min(reference.size) // 250))
                draw.text((x1 + 4, y1 + 4), f"credencial {box_index}", fill="#ff2525",
                          stroke_width=2, stroke_fill="white")
            reference.save(reference_dir / f"{image_id:06d}.jpg", quality=92)
        document = {"info": {"description": "Private local credential-card detector"},
                    "licenses": [], "images": coco_images, "annotations": annotations,
                    "categories": [{"id": 1, "name": "credential"}]}
        annotation_dir = args.output / "annotations"
        annotation_dir.mkdir(parents=True, exist_ok=True)
        (annotation_dir / f"instances_{name}2017.json").write_text(
            json.dumps(document), encoding="utf-8")
        return len(annotations)

    train_boxes = write_split("train", train_paths)
    val_boxes = write_split("val", val_list)
    print(f"Prepared {len(train_paths)} training images / {train_boxes} boxes")
    print(f"Prepared {len(val_list)} validation images / {val_boxes} boxes")
    if args.val_count == 0:
        print("NOTE: val mirrors train because all labeled images are in the training set; metrics are in-sample.")
    print("COCO and YOLO labels plus red-box reference images prepared.")
    print("Output names are numeric; source names and OCR text are omitted.")


if __name__ == "__main__":
    main()
