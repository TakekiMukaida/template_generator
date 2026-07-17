#!/usr/bin/env python3
"""Render and compare normal-03-v1 Gate 3 PDFs.

This is a read-only renderer: it never edits Illustrator outputs or generated
layout JSON.  It writes only derived PNGs and a machine-readable visual report
under the target build's QA directory.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw


DPI = 144
COLOR_SPACE = "sRGB"
DIFF_THRESHOLD = 24
MIN_NEIGHBORS_3X3 = 2
ALIGNMENT_MAX_SHIFT_PX = 12


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run(command: list[str]) -> str:
    return subprocess.run(command, check=True, capture_output=True, text=True).stdout


def render_pdf(pdf: Path, png: Path) -> Image.Image:
    png.parent.mkdir(parents=True, exist_ok=True)
    prefix = png.with_suffix("")
    run(["pdftoppm", "-f", "1", "-l", "1", "-r", str(DPI), "-png", "-singlefile", str(pdf), str(prefix)])
    rendered = Image.open(png).convert("RGB")
    # RGB PNG is the report's explicit sRGB interchange form.
    rendered.save(png)
    return rendered


def shifted(image: np.ndarray, dx: int, dy: int) -> np.ndarray:
    result = np.full_like(image, 255)
    source_x0, source_x1 = max(0, -dx), image.shape[1] - max(0, dx)
    source_y0, source_y1 = max(0, -dy), image.shape[0] - max(0, dy)
    target_x0, target_x1 = max(0, dx), image.shape[1] - max(0, -dx)
    target_y0, target_y1 = max(0, dy), image.shape[0] - max(0, -dy)
    result[target_y0:target_y1, target_x0:target_x1] = image[source_y0:source_y1, source_x0:source_x1]
    return result


def best_alignment(source: np.ndarray, final: np.ndarray) -> tuple[int, int, float]:
    best: tuple[int, int, float] | None = None
    # Fixed bounded translation search.  Very large absolute differences are
    # capped so changed text does not swamp registration of fixed artwork.
    for dy in range(-ALIGNMENT_MAX_SHIFT_PX, ALIGNMENT_MAX_SHIFT_PX + 1):
        for dx in range(-ALIGNMENT_MAX_SHIFT_PX, ALIGNMENT_MAX_SHIFT_PX + 1):
            candidate = shifted(final, dx, dy)
            difference = np.abs(source.astype(np.int16) - candidate.astype(np.int16)).mean(axis=2)
            score = np.minimum(difference, 40).mean()
            proposed = (dx, dy, float(score))
            if best is None or proposed[2] < best[2]:
                best = proposed
    assert best is not None
    return best


def page_rect_to_pixels(bounds: dict[str, float], scale: float, width: int, height: int) -> tuple[int, int, int, int]:
    left = max(0, min(width, round(float(bounds["left"]) * scale)))
    right = max(0, min(width, round(float(bounds["right"]) * scale)))
    top = max(0, min(height, round(-float(bounds["top"]) * scale)))
    bottom = max(0, min(height, round(-float(bounds["bottom"]) * scale)))
    return min(left, right), min(top, bottom), max(left, right), max(top, bottom)


def mask_from_bounds(bounds_list: list[dict], width: int, height: int, padding: int = 3) -> np.ndarray:
    mask = np.zeros((height, width), dtype=bool)
    for entry in bounds_list:
        bounds = entry.get("bounds") or entry.get("visibleBounds") or entry.get("geometricBounds")
        if not bounds:
            continue
        left, top, right, bottom = page_rect_to_pixels(bounds, DPI / 72.0, width, height)
        left, top = max(0, left - padding), max(0, top - padding)
        right, bottom = min(width, right + padding), min(height, bottom + padding)
        mask[top:bottom, left:right] = True
    return mask


def denoise(binary: np.ndarray) -> np.ndarray:
    padded = np.pad(binary.astype(np.uint8), 1)
    neighbors = np.zeros(binary.shape, dtype=np.uint8)
    for y in range(3):
        for x in range(3):
            neighbors += padded[y : y + binary.shape[0], x : x + binary.shape[1]]
    return binary & (neighbors >= MIN_NEIGHBORS_3X3)


def hue_variant(image: Image.Image, degrees: int) -> Image.Image:
    hsv = np.asarray(image.convert("HSV")).copy()
    hsv[:, :, 0] = (hsv[:, :, 0].astype(np.int16) + round(degrees * 255 / 360)) % 256
    return Image.fromarray(hsv, "HSV").convert("RGB")


def contact_sheet(items: list[tuple[str, Image.Image]], path: Path, columns: int = 2) -> None:
    thumb_width = 840
    thumbs: list[tuple[str, Image.Image]] = []
    for label, image in items:
        height = round(image.height * thumb_width / image.width)
        thumbs.append((label, image.resize((thumb_width, height), Image.Resampling.LANCZOS)))
    rows = (len(thumbs) + columns - 1) // columns
    cell_height = max(image.height for _, image in thumbs) + 48
    canvas = Image.new("RGB", (columns * thumb_width, rows * cell_height), "white")
    draw = ImageDraw.Draw(canvas)
    for index, (label, image) in enumerate(thumbs):
        x, y = (index % columns) * thumb_width, (index // columns) * cell_height
        canvas.paste(image, (x, y + 28))
        draw.text((x + 8, y + 6), label, fill="black")
    canvas.save(path)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-pdf", required=True, type=Path)
    parser.add_argument("--final-pdf", type=Path)
    parser.add_argument("--bounds-path", type=Path)
    parser.add_argument("--output-dir", type=Path)
    parser.add_argument("--report-path", type=Path)
    parser.add_argument("--comparison-contract", type=Path)
    parser.add_argument("--image-metadata-path", type=Path)
    # Retained for the superseded mixed-input report's reproducibility.
    parser.add_argument("--build-dir", type=Path)
    args = parser.parse_args()

    source_pdf = args.source_pdf.resolve()
    build_dir = args.build_dir.resolve() if args.build_dir else None
    final_pdf = (args.final_pdf.resolve() if args.final_pdf else build_dir / "qa/cases/source-reference/job/output/final_output.pdf")
    bounds_path = (args.bounds_path.resolve() if args.bounds_path else build_dir / "qa/base_text_bounds.json")
    output_dir = (args.output_dir.resolve() if args.output_dir else build_dir / "qa/gate3-visual/source-reference")
    report_path = (args.report_path.resolve() if args.report_path else output_dir.parent / "gate3-visual-validation.json")
    if not final_pdf.is_file() or not bounds_path.is_file():
        raise SystemExit(f"missing comparison input finalPdf={final_pdf} bounds={bounds_path}")
    image_metadata_path = args.image_metadata_path.resolve() if args.image_metadata_path else Path(
        "/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/templete_generator/"
        "output/residential_validation/normal-03-v1-recheck-20260717-2305/base_templete_text_frame_metadata.json"
    )
    output_dir.mkdir(parents=True, exist_ok=True)

    source = render_pdf(source_pdf, output_dir / "source-144dpi-srgb.png")
    final_raw = render_pdf(final_pdf, output_dir / "final-144dpi-srgb-raw.png")
    if source.size != final_raw.size:
        raise SystemExit(f"page raster size mismatch: source={source.size} final={final_raw.size}")

    source_array = np.asarray(source)
    final_array = np.asarray(final_raw)
    dx, dy, score = best_alignment(source_array, final_array)
    aligned_array = shifted(final_array, dx, dy)
    aligned = Image.fromarray(aligned_array, "RGB")
    aligned.save(output_dir / "final-144dpi-srgb.png")
    Image.blend(source, aligned, 0.5).save(output_dir / "overlay-50pct.png")

    raw_difference = np.abs(source_array.astype(np.int16) - aligned_array.astype(np.int16)).astype(np.uint8)
    binary = raw_difference.max(axis=2) > DIFF_THRESHOLD
    binary = denoise(binary)
    diff = np.zeros_like(source_array)
    diff[binary] = 255
    Image.fromarray(diff, "RGB").save(output_dir / "absolute-diff-black-white.png")

    bounds = json.loads(bounds_path.read_text(encoding="utf-8"))
    image_metadata = json.loads(image_metadata_path.read_text(encoding="utf-8"))
    text_mask = mask_from_bounds(bounds["textBounds"], source.width, source.height)
    image_items = image_metadata.get("images") or image_metadata.get("document", {}).get("rasterItems", [])
    image_mask = mask_from_bounds(image_items, source.width, source.height)
    def ratio(mask: np.ndarray) -> dict[str, float | int]:
        pixels = int(mask.sum())
        differing = int((binary & mask).sum())
        return {"pixels": pixels, "differingPixels": differing, "ratio": differing / pixels if pixels else 0.0}

    # Hue previews are review-only; they do not alter the candidate bundle.
    hue_items = []
    for degree in (-10, 0, 10):
        preview = hue_variant(aligned, degree)
        preview_path = output_dir / f"base-hue-preview-{degree:+d}deg.png"
        preview.save(preview_path)
        hue_items.append((f"base hue {degree:+d} deg", preview))
    contact_sheet(hue_items, output_dir / "base-hue-preview-contact-sheet.png", columns=3)

    contact_sheet([("source reference", source), ("new final", aligned)], output_dir / "source-final-side-by-side.png")

    contract: dict | None = None
    if args.comparison_contract:
        contract_path = args.comparison_contract.resolve()
        contract = json.loads(contract_path.read_text(encoding="utf-8"))
        if not contract.get("comparisonEligible", False):
            raise SystemExit(f"comparison contract is not eligible: {contract_path}")
    ratio_all = ratio(np.ones(binary.shape, dtype=bool))
    ratio_text = ratio(text_mask)
    ratio_image = ratio(image_mask)
    field_ratios = {}
    for entry in bounds["textBounds"]:
        name = entry.get("name")
        if not name:
            continue
        field_ratios[str(name)] = ratio(mask_from_bounds([entry], source.width, source.height))
    field_ratios = dict(
        sorted(
            field_ratios.items(),
            key=lambda item: (-float(item[1]["ratio"]), item[0]),
        )
    )
    visual_threshold = 0.0015
    visual_pass = ratio_all["ratio"] <= visual_threshold

    report = {
        "schemaVersion": 1,
        "templateId": "normal-03-v1",
        "version": "2026.07.18.1",
        "status": "pass" if visual_pass else "fail",
        "pass": visual_pass,
        "method": {
            "pageDimensions": "A4 landscape verified by equal 144 DPI raster dimensions",
            "dpi": DPI,
            "colorSpace": COLOR_SPACE,
            "alignment": {"method": "bounded_translation_MAE_capped_at_40", "maxShiftPx": ALIGNMENT_MAX_SHIFT_PX, "dx": dx, "dy": dy, "score": score},
            "difference": {"method": "absolute RGB max-channel difference", "noDifference": "black", "difference": "white", "threshold": DIFF_THRESHOLD, "denoise": {"kernel": "3x3", "minNeighbors": MIN_NEIGHBORS_3X3}},
        },
        "inputs": {
            "sourcePdf": {"path": str(source_pdf), "sha256": sha256(source_pdf)},
            "finalPdf": {"path": str(final_pdf), "sha256": sha256(final_pdf)},
            "rasterDimensions": {"width": source.width, "height": source.height},
            "imageMetadata": {"path": str(image_metadata_path), "sha256": sha256(image_metadata_path)},
        },
        "comparisonContract": (
            {
                "path": str(args.comparison_contract.resolve()),
                "sha256": sha256(args.comparison_contract.resolve()),
                "comparisonEligible": contract.get("comparisonEligible"),
                "informationHashExact": contract.get("informationHashExact"),
                "rawDisplayHashExact": contract.get("rawDisplayHashExact"),
                "generatedPresentationDifferences": contract.get("generatedPresentationDifferences", []),
            }
            if contract
            else None
        ),
        "artifacts": {
            "source": str(output_dir / "source-144dpi-srgb.png"),
            "final": str(output_dir / "final-144dpi-srgb.png"),
            "overlay50": str(output_dir / "overlay-50pct.png"),
            "absoluteDiff": str(output_dir / "absolute-diff-black-white.png"),
            "sideBySide": str(output_dir / "source-final-side-by-side.png"),
            "baseHuePreview": str(output_dir / "base-hue-preview-contact-sheet.png"),
        },
        "differenceRatios": {
            "all": ratio_all,
            "textRegion": ratio_text,
            "imageRegion": ratio_image,
            "byCanonicalTextRegion": field_ratios,
        },
        "threshold": {"all": visual_threshold, "rule": "all-pixel ratio must be <= 0.15% after fixed noise threshold and alignment"},
        "evaluationMasks": {
            "textRegion": "18 logical text bounds expanded by 3 raster pixels",
            "imageRegion": "source metadata raster item bounds expanded by 3 raster pixels",
            "byCanonicalTextRegion": "each canonical logical text bound expanded by 3 raster pixels; regions may overlap",
        },
        "baseHueCandidates": [{"degrees": degree, "reviewOnlyPreview": True} for degree in (-10, 0, 10)],
    }
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
