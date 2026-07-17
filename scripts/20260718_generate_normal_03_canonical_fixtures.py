#!/usr/bin/env python3
"""Generate normal-03-v1 QA payloads with the residential API resolver.

This script deliberately imports the real ``resolve_content`` implementation
and the API test builders.  The output is therefore the canonical 18-key
contract, not a template-shaped substitute.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import subprocess
import sys
from datetime import date
from decimal import Decimal
from pathlib import Path
from types import ModuleType
from typing import Any


CANONICAL_KEYS = (
    "property_version",
    "property_type",
    "is_it_done",
    "completion_date",
    "price",
    "room_size",
    "room_type",
    "life_information_distance",
    "life_information_name",
    "walking_time",
    "station_name",
    "line",
    "railway",
    "detail",
    "point3",
    "point2",
    "point1",
    "room_name",
)

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = ROOT / "test/fixtures/normal-03-v1/2026.07.18.1"


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def json_sha256(value: Any) -> str:
    payload = json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


def load_resolver_test_module(residential_root: Path) -> ModuleType:
    api_root = residential_root / "packages/backend/api"
    module_path = api_root / "tests/test_content_resolution_resolver.py"
    if not module_path.is_file():
        raise SystemExit(f"resolver test module not found: {module_path}")
    sys.path.insert(0, str(api_root))
    spec = importlib.util.spec_from_file_location("normal03_resolver_fixture_source", module_path)
    if spec is None or spec.loader is None:
        raise SystemExit(f"cannot load resolver test module: {module_path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def build_source_reference(module: ModuleType) -> Any:
    """Reconstruct the source AI property through the canonical input DTO."""
    return module.PropertyContentInput(
        extraction=module._extraction(
            property_name="クリオ澄川壱番館",
            room_number="101",
            address="北海道札幌市南区澄川五条3-8-13",
            structure="RC",
            ground_floor_count="10",
            floor_location_text="1階部分",
            total_units="22戸",
            built_year="1999",
            built_month="5",
            land_rights="所有権",
            zoning="第二種住居地域、第二種中高層住居専用地域",
            management_company="明和地所コミュニティ㈱",
            management_type="全部委託",
            management_style="巡回",
            elevator_available="有",
            pet_policy="不可",
            parking_available="有（平面：月額13,000円）※空き状況は管理会社へ要確認",
            seller="明和地所㈱",
            constructor="佐藤工業㈱",
            disclosure="空室",
            new_renovation="新規リノベーション",
            completion_month="10月",
            completion_period="下旬",
            layout="3LDK",
        ),
        accesses=(
            module._access(
                route_name="札幌市営地下鉄南北線",
                station_name="澄川駅",
                ride_time_value=Decimal("8"),
            ),
        ),
        areas=(
            module._area(area_type="exclusive", area_value=Decimal("77.51")),
            module._area(
                area_type="other",
                label="テラス面積",
                area_value=Decimal("17.95"),
                sort_order=1,
            ),
        ),
        costs=(
            module._cost(cost_type="management_fee", amount_value=Decimal("10850")),
            module._cost(
                cost_type="repair_reserve_fund",
                amount_value=Decimal("16590"),
                sort_order=1,
            ),
            module._cost(
                cost_type="parking_fee",
                amount_value=Decimal("13000"),
                sort_order=2,
            ),
        ),
        nearby_places=(
            module._nearby(
                category="school",
                subcategory="elementary",
                name="札幌市立澄川小学校",
                display_text="370m",
            ),
            module._nearby(
                category="school",
                subcategory="middle",
                name="札幌市立澄川中学校",
                display_text="870m",
                sort_order=1,
            ),
            module._nearby(category="other", name="コープ西岡店", display_text="560m", sort_order=2),
            module._nearby(
                category="other",
                name="ツルハドラッグ澄川3条店",
                display_text="670m",
                sort_order=3,
            ),
            module._nearby(
                category="other",
                name="セブンイレブン札幌澄川5条店",
                display_text="400m",
                sort_order=4,
            ),
            module._nearby(category="other", name="若草公園", display_text="360m", sort_order=5),
        ),
        points=(
            module._point("南東向き・陽当り良好", 0),
            module._point("オートロック・宅配ボックス付き", 1),
            module._point("トランクルーム付き", 2),
        ),
    )


def build_long_multiline(module: ModuleType) -> Any:
    return module.PropertyContentInput(
        extraction=module._extraction(
            property_name="ザ・パークハウス都心中央公園前プレミアムレジデンス",
            room_number="1208",
            address="東京都千代田区架空町一丁目二番三号セントラルタワー",
            structure="鉄骨鉄筋コンクリート",
            basement_floor_count="2",
            ground_floor_count="35",
            floor_location_text="12階部分",
            total_units="348戸",
            built_year="2001",
            built_month="11",
            land_rights="所有権",
            zoning="商業地域・第二種住居地域",
            management_company="長い管理会社名称コミュニティサービス株式会社",
            management_type="全部委託",
            management_style="日勤",
            elevator_available="有",
            pet_policy="規約の範囲内で飼育可",
            parking_available="機械式駐車場有（空き状況とサイズ制限は管理会社へ要確認）",
            seller="長い分譲会社名称不動産株式会社",
            constructor="長い施工会社名称建設共同企業体",
            new_renovation="新規リノベーション",
            completion_month="2月",
            completion_period="下旬",
            layout="4LDK+WIC+SIC",
            price="12880万円",
        ),
        accesses=(
            module._access(
                route_name="東京地下鉄有楽町線",
                station_name="永田町駅",
                ride_time_value=Decimal("13"),
            ),
        ),
        areas=(
            module._area(area_type="exclusive", area_value=Decimal("128.88")),
            module._area(area_type="balcony", area_value=Decimal("24.58"), sort_order=1),
            module._area(
                area_type="other",
                label="ルーフバルコニー面積",
                area_value=Decimal("38.75"),
                sort_order=2,
            ),
        ),
        costs=(
            module._cost(cost_type="management_fee", amount_value=Decimal("48900")),
            module._cost(
                cost_type="repair_reserve_fund",
                amount_value=Decimal("37200"),
                sort_order=1,
            ),
        ),
        nearby_places=tuple(
            module._nearby(
                category="school" if index < 2 else "other",
                subcategory=("elementary" if index == 0 else "middle" if index == 1 else None),
                name=name,
                display_text=f"{distance}m",
                sort_order=index,
            )
            for index, (name, distance) in enumerate(
                (
                    ("千代田区立とても長い名称の中央第一小学校", 1180),
                    ("千代田区立とても長い名称の中央中学校", 1870),
                    ("スーパーマーケット都心中央公園前プレミアム店", 640),
                    ("ドラッグストア都心中央公園前メディカルモール店", 720),
                    ("セブンイレブン都心中央公園前タワー店", 410),
                    ("都心中央公園こども広場", 960),
                )
            )
        ),
        points=(
            module._point("全居室から都心の眺望を楽しめる南東角住戸です", 0),
            module._point("大型ウォークインクローゼットとシューズインクローゼットを完備", 1),
            module._point("24時間有人管理・コンシェルジュサービス・各階ごみ置場あり", 2),
        ),
    )


def case_definitions(module: ModuleType) -> dict[str, tuple[Any, date, str]]:
    return {
        "source-reference": (
            build_source_reference(module),
            date(2025, 7, 18),
            "source AI content reconstructed through PropertyContentInput",
        ),
        "normal-adream": (
            module._full_input(),
            module.REFERENCE_DATE,
            "API resolver golden property",
        ),
        "long-multiline": (
            build_long_multiline(module),
            date(2026, 7, 18),
            "long strings and six-line Life Information stress case",
        ),
        "empty-values": (
            module.PropertyContentInput(extraction=module._extraction()),
            date(2026, 7, 18),
            "all optional source fields empty",
        ),
    }


def git_head(repository: Path) -> str:
    return subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=repository, text=True
    ).strip()


def write_json(path: Path, value: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def generate(residential_root: Path, output_dir: Path) -> None:
    module = load_resolver_test_module(residential_root)
    resolver_path = residential_root / "packages/backend/api/app/calc_modules/content_resolution/resolver.py"
    test_builder_path = residential_root / "packages/backend/api/tests/test_content_resolution_resolver.py"
    provenance: dict[str, Any] = {
        "schemaVersion": 1,
        "generator": str(Path(__file__).resolve().relative_to(ROOT)),
        "residentialRepositoryCommit": git_head(residential_root),
        "resolver": {"path": str(resolver_path.relative_to(residential_root)), "sha256": sha256(resolver_path)},
        "testBuilder": {
            "path": str(test_builder_path.relative_to(residential_root)),
            "sha256": sha256(test_builder_path),
        },
        "canonicalKeys": list(CANONICAL_KEYS),
        "cases": {},
    }

    for name, (content, reference_date, purpose) in case_definitions(module).items():
        payload = module.resolve_content(content, reference_date=reference_date).to_payload()
        actual_keys = tuple(payload["displayTextMap"].keys())
        if actual_keys != CANONICAL_KEYS:
            raise SystemExit(
                f"{name}: canonical key order mismatch\nexpected={CANONICAL_KEYS}\nactual={actual_keys}"
            )
        input_document = content.model_dump(mode="json")
        payload_path = output_dir / f"canonical-{name}.json"
        input_path = output_dir / f"resolver-input-{name}.json"
        write_json(payload_path, payload)
        write_json(input_path, input_document)
        display_map = payload["displayTextMap"]
        provenance["cases"][name] = {
            "purpose": purpose,
            "referenceDate": reference_date.isoformat(),
            "inputPath": input_path.name,
            "inputSha256": sha256(input_path),
            "payloadPath": payload_path.name,
            "payloadSha256": sha256(payload_path),
            "displayTextMapSha256": json_sha256(display_map),
            "displayTextLineSha256": {
                key: [hashlib.sha256(line.encode("utf-8")).hexdigest() for line in value.split("\n")]
                for key, value in display_map.items()
            },
            "emptyCanonicalKeys": [key for key, value in display_map.items() if value == ""],
        }

    write_json(output_dir / "fixture-provenance.json", provenance)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--residential-root", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()
    generate(args.residential_root.resolve(), args.output_dir.resolve())


if __name__ == "__main__":
    main()
