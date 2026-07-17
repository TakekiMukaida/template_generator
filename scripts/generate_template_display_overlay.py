#!/usr/bin/env python3

"""Generate a project-local display overlay for converted flyer templates.

The legacy B3 rules remain the baseline. This wrapper adds template-neutral
rules required by newly converted designs, including bus access strings and
five-line LIFE INFORMATION columns.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parent.parent
LEGACY_ROOT = ROOT / "legacy" / "basic-flow"
sys.path.insert(0, str(LEGACY_ROOT))

from B3_generate_content_display_config import build_content_display_config  # noqa: E402


BUS_TARGETS = {
    "bus_ride_time_display",
    "bus_stop_quoted",
    "bus_stop_walking_time",
}

PROJECT_TARGETS = BUS_TARGETS | {
    "access_summary_bubble",
    "extra_point",
    "feature_points_full",
    "image_caption",
    "life_information_full",
    "plan_placeholder_notice",
    "point2_dot",
    "point3_dot",
    "property_name_vertical",
    "renovation_summary_inline",
    "room_name_vertical",
    "room_name_two_lines",
    "room_number_display",
    "room_type_suffix",
    "secondary_station_name_quoted",
    "secondary_station_suffix",
    "secondary_walk_route",
    "secondary_walking_time",
}


def normalized(value: Any) -> str:
    return str(value or "").strip()


def digits(value: Any) -> str:
    match = re.search(r"\d+", normalized(value).replace(",", ""))
    return str(int(match.group(0))) if match else ""


def normalized_station(value: Any) -> str:
    text = normalized(value)
    text = re.sub(r"^[「『\"']+|[」』\"']+$", "", text)
    return re.sub(r"(?:駅|停留所|バス停)$", "", text).strip()


def room_type_parts(value: Any) -> tuple[str, str]:
    text = normalized(value).replace(" ", "")
    match = re.match(r"^([0-9０-９]+)(.*)$", text)
    if not match:
        return text, ""
    number = match.group(1).translate(str.maketrans("０１２３４５６７８９", "0123456789"))
    return number, match.group(2)


def bus_display_values(content: dict[str, Any]) -> dict[str, str]:
    ride_digits = digits(content.get("bus_ride_time"))
    stop = normalized_station(content.get("bus_stop"))
    walk_digits = digits(content.get("bus_minutes_display"))
    has_bus = bool(ride_digits or stop)
    return {
        "bus_ride_time_display": f"バス{ride_digits}分" if ride_digits else "",
        "bus_stop_quoted": f"「{stop}」" if stop else "",
        "bus_stop_walking_time": f"停歩{walk_digits}分" if has_bus and walk_digits else "",
    }


def life_information_rows(content: dict[str, Any], maximum: int) -> list[tuple[str, str]]:
    rows: list[tuple[str, str]] = []

    def distance_text(distance: Any, minutes: Any) -> str:
        distance_value = normalized(distance)
        minutes_value = normalized(minutes)
        if not distance_value and not minutes_value:
            return ""
        if distance_value and not distance_value.startswith("約"):
            distance_value = f"約{distance_value}"
        return f"{distance_value}(徒歩{minutes_value})" if minutes_value else distance_value

    rows.append((
        normalized(content.get("elementary_school")),
        distance_text(content.get("elementary_distance_display"), content.get("elementary_minutes_display")),
    ))
    rows.append((
        normalized(content.get("middle_school")),
        distance_text(content.get("middle_distance_display"), content.get("middle_minutes_display")),
    ))
    for raw in content.get("other_facility_rows") or []:
        if not isinstance(raw, dict):
            continue
        name = normalized(raw.get("facility_name") or raw.get("name") or raw.get("label"))
        distance = distance_text(
            raw.get("distance_display") or raw.get("distance"),
            raw.get("minutes_display") or raw.get("minutes"),
        )
        rows.append((name, distance))
    return [(name, distance) for name, distance in rows if name or distance][:maximum]


def natural_nonwrapping_lines(value: str, maximum: int) -> str:
    """Use explicit word boundaries when a slot allows manual multiline text only."""
    text = normalized(value)
    if maximum < 2 or "\n" in text:
        return text
    words = text.split()
    if len(words) >= 2:
        lines: list[str] = []
        remaining = words[:]
        while remaining and len(lines) < maximum - 1:
            lines_left = maximum - len(lines)
            if len(remaining) <= lines_left:
                lines.extend(remaining)
                remaining = []
                break
            best_index = min(
                range(1, len(remaining)),
                key=lambda index: abs(
                    len(" ".join(remaining[:index]))
                    - len(" ".join(remaining[index:]))
                ),
            )
            lines.append(" ".join(remaining[:best_index]))
            remaining = remaining[best_index:]
        if remaining:
            lines.append(" ".join(remaining))
        return "\n".join(lines)

    boundaries: set[int] = set()
    for index, character in enumerate(text):
        if character in "・、／/":
            boundaries.add(index + 1)
    for token in (
        "ビッグ",
        "大規模",
        "日当たり",
        "陽当たり",
        "キッチン",
        "マンション",
        "コミュニティ",
        "付き",
        "有り",
        "あり",
        "良好",
        "実施",
        "ビュー",
    ):
        start = text.find(token)
        if start > 0:
            boundaries.add(start)
    candidates = [index for index in boundaries if 1 < index < len(text) - 1]
    if not candidates:
        return text
    split_at = min(candidates, key=lambda index: abs(index - (len(text) - index)))
    return f"{text[:split_at]}\n{text[split_at:]}"


def update_rule(payload: dict[str, Any], name: str, value: str, source_keys: list[str], transform_type: str) -> None:
    payload.setdefault("displayTextMap", {})[name] = value
    for rule in payload.get("rules") or []:
        if rule.get("name") != name:
            continue
        rule["value"] = value
        rule["sourceKeys"] = source_keys
        rule["warnings"] = []
        rule["transform"] = {
            "type": transform_type,
            "notes": "project-local template display overlay",
        }
        break


def apply_project_rules(payload: dict[str, Any], content: dict[str, Any], bounds: dict[str, Any]) -> None:
    names = {str(item.get("name") or "") for item in bounds.get("textBounds") or []}
    directive_aliases = {
        "completion_date_status": "completion_date_status_inline",
        "walking_time_normal": "walking_time",
        "room_type_plain": "room_type",
    }
    directive_map = (
        payload.setdefault("layoutDirectives", {})
        .setdefault("textBounds", {})
    )
    target_items = {
        str(item.get("name") or ""): item
        for item in bounds.get("textBounds") or []
    }

    if "room_type" in names and "room_type_suffix" in names:
        source_room_type = (
            (payload.get("displayTextMap") or {}).get("room_type")
            or content.get("room_type")
            or content.get("layout")
        )
        room_number, room_suffix = room_type_parts(source_room_type)
        update_rule(
            payload,
            "room_type_suffix",
            room_suffix,
            ["room_type", "layout"],
            "room_type_suffix",
        )
        update_rule(
            payload,
            "room_type",
            room_number,
            ["room_type", "layout"],
            "room_type_number",
        )
        # A split room-type template already carries the final typography on
        # the independent number and suffix frames. Legacy composite-field
        # runs target the old single-frame value (for example, 4LDK) and must
        # not be applied to the number-only value.
        display_runs = payload.setdefault("displayRunsMap", {})
        display_runs.pop("room_type", None)
        display_runs.pop("room_type_suffix", None)
        for rule in payload.get("rules") or []:
            if rule.get("name") in {"room_type", "room_type_suffix"}:
                rule["runs"] = []

        room_type_item = target_items.get("room_type") or {}
        linked_suffix = (room_type_item.get("layoutPolicy") or {}).get("linkedSuffix") or {}
        group_centering = linked_suffix.get("groupCentering") or {}
        suffix_widths = group_centering.get("suffixWidthPtByValue") or {}
        reference_width = float(group_centering.get("referenceWidthPt") or 0)
        suffix_width = float(suffix_widths.get(room_suffix) or 0)
        source_number_bounds = (
            (room_type_item.get("sourceTextFrame") or {}).get("visibleBounds") or {}
        )
        logical_number_bounds = room_type_item.get("bounds") or {}
        if reference_width > 0 and suffix_width > 0 and source_number_bounds and logical_number_bounds:
            center_shift = (reference_width - suffix_width) / 2
            if abs(center_shift) > 0.0005:
                desired_bounds = {
                    "left": float(source_number_bounds["left"]) + center_shift,
                    "top": float(source_number_bounds["top"]),
                    "right": float(source_number_bounds["right"]) + center_shift,
                    "bottom": float(source_number_bounds["bottom"]),
                }
                room_directive = directive_map.setdefault("room_type", {})
                room_directive["boundsDelta"] = {
                    edge: round(desired_bounds[edge] - float(logical_number_bounds[edge]), 3)
                    for edge in ("left", "top", "right", "bottom")
                }
                policy_overrides = room_directive.setdefault("layoutPolicyOverrides", {})
                policy_overrides.update({
                    "fitToLogicalBounds": True,
                    "preserveSourceFramePlacement": False,
                    "horizontalAlign": "LEFT",
                    "verticalAlign": "MIDDLE",
                })
                room_directive["reason"] = (
                    "分割した間取り数字・接尾辞の合成幅を原本3LDKと同じ中心に揃える。"
                )
    for source_name, target_name in directive_aliases.items():
        if target_name not in names or target_name in directive_map:
            continue
        source_directive = directive_map.get(source_name)
        if isinstance(source_directive, dict):
            copied_directive = json.loads(json.dumps(source_directive))
            width_delta = (copied_directive.get("fitBoundsDelta") or {}).get("width")
            target_item = target_items.get(target_name) or {}
            target_width = float(
                (target_item.get("bounds") or {}).get("width")
                or target_item.get("width")
                or 0
            )
            source_width = float(
                (
                    (target_item.get("sourceTextFrame") or {})
                    .get("visibleBounds")
                    or {}
                ).get("width")
                or 0
            )
            if width_delta is not None and target_width > 0 and source_width > 0:
                copied_directive["fitBoundsDelta"]["width"] = round(
                    target_width - source_width + float(width_delta),
                    3,
                )
                if target_name == "completion_date_status_inline":
                    bounds_delta = copied_directive.setdefault("boundsDelta", {})
                    half_width_delta = float(width_delta) / 2
                    bounds_delta["left"] = round(
                        float(bounds_delta.get("left") or 0) - half_width_delta,
                        3,
                    )
                    bounds_delta["right"] = round(
                        float(bounds_delta.get("right") or 0) + half_width_delta,
                        3,
                    )
            directive_map[target_name] = copied_directive

    bus_values = bus_display_values(content)
    for name, value in bus_values.items():
        if name not in names:
            continue
        update_rule(
            payload,
            name,
            value,
            ["bus_ride_time", "bus_stop", "bus_minutes_display"],
            name,
        )

    maximum_life_lines = 0
    for item in bounds.get("textBounds") or []:
        if item.get("name") not in {"life_information_names_full", "life_information_distances_full"}:
            continue
        maximum_life_lines = max(
            maximum_life_lines,
            int((item.get("layoutPolicy") or {}).get("maxLines") or 0),
        )
    if maximum_life_lines > 4:
        rows = life_information_rows(content, maximum_life_lines)
        update_rule(
            payload,
            "life_information_names_full",
            "\n".join(name for name, _ in rows),
            ["elementary_school", "middle_school", "other_facility_rows"],
            "life_information_name_column",
        )
        update_rule(
            payload,
            "life_information_distances_full",
            "\n".join(distance for _, distance in rows),
            [
                "elementary_distance_display",
                "elementary_minutes_display",
                "middle_distance_display",
                "middle_minutes_display",
                "other_facility_rows",
            ],
            "life_information_distance_column",
        )

    if "life_information_full" in names:
        target = target_items.get("life_information_full") or {}
        # This slot's source artwork uses one line per facility.  Expanding a
        # two-line-per-facility variant upward makes 5-6 row inputs overlap the
        # hero photo, so retain the source row model and its original bounds.
        maximum_rows = max(
            5,
            int((target.get("layoutPolicy") or {}).get("maxLines") or 0),
        )
        rows = life_information_rows(content, maximum_rows)
        lines = [
            f"■ {name}　{distance}".rstrip()
            for name, distance in rows
        ]
        update_rule(
            payload,
            "life_information_full",
            "\n".join(lines),
            ["elementary_school", "middle_school", "other_facility_rows"],
            "life_information_single_line_rows",
        )
        full_directive = directive_map.setdefault("life_information_full", {})
        full_directive.pop("boundsDelta", None)
        full_directive.pop("fitBoundsDelta", None)
        full_directive.setdefault("layoutPolicyOverrides", {})["maxLines"] = len(lines)
        full_directive["reason"] = (
            "原本どおり1施設1行で表示し、写真領域へ拡張しない。"
        )

    if "renovation_summary_inline" in names:
        renovation = normalized(content.get("new_renovation"))
        completion = normalized(content.get("completion_date_display"))
        value = renovation
        if completion:
            value += f" 〈{completion}完了予定〉"
        update_rule(
            payload,
            "renovation_summary_inline",
            value.strip(),
            ["new_renovation", "completion_date_display"],
            "renovation_completion_inline",
        )

    if "property_name_vertical" in names:
        property_name = normalized(content.get("property_name"))
        if not property_name:
            room_name = normalized(content.get("room_name"))
            room_number = normalized(content.get("room_number"))
            suffix = f" {room_number}号室" if room_number else ""
            property_name = room_name.removesuffix(suffix).strip()
        update_rule(
            payload,
            "property_name_vertical",
            property_name,
            ["property_name", "room_name", "room_number"],
            "property_name_vertical",
        )

    if "room_name_vertical" in names:
        update_rule(
            payload,
            "room_name_vertical",
            normalized(content.get("room_name")),
            ["room_name"],
            "room_name_vertical",
        )

    if "room_name_two_lines" in names:
        property_name = normalized(content.get("property_name"))
        room_number = normalized(content.get("room_number"))
        if not property_name:
            room_name = normalized(content.get("room_name"))
            suffix = f" {room_number}号室" if room_number else ""
            property_name = room_name.removesuffix(suffix).strip()
        value = property_name
        if room_number:
            value += f"\n{room_number}号室"
        update_rule(
            payload,
            "room_name_two_lines",
            value.strip(),
            ["property_name", "room_number", "room_name"],
            "property_name_room_number_two_lines",
        )

    if "room_number_display" in names:
        room_number = normalized(content.get("room_number"))
        update_rule(
            payload,
            "room_number_display",
            f"{room_number}\n号室" if room_number else "",
            ["room_number"],
            "room_number_two_lines",
        )

    if "feature_points_full" in names:
        points = [
            normalized(content.get(key))
            for key in ("point1", "point2", "point3", "extra_point")
        ]
        update_rule(
            payload,
            "feature_points_full",
            "\n".join(f"■ {point}" for point in points if point),
            ["point1", "point2", "point3", "extra_point"],
            "feature_point_lines",
        )

    for name, source_key in (("point2_dot", "point2"), ("point3_dot", "point3")):
        if name not in names:
            continue
        body = normalized(content.get(source_key))
        update_rule(
            payload,
            name,
            f"● {body}" if body else "",
            [source_key],
            "normal_template_dot_point",
        )

    if "image_caption" in names:
        update_rule(
            payload,
            "image_caption",
            "",
            [],
            "clear_source_example_caption",
        )

    if "plan_placeholder_notice" in names:
        update_rule(
            payload,
            "plan_placeholder_notice",
            "",
            [],
            "clear_plan_placeholder_notice",
        )

    for item in bounds.get("textBounds") or []:
        name = str(item.get("name") or "")
        if name not in {"point1", "point2", "point3", "extra_point"}:
            continue
        policy = item.get("layoutPolicy") or {}
        maximum = int(policy.get("maxLines") or 1)
        if maximum < 2 or policy.get("allowWrap") is not False:
            continue
        raw_value = normalized((payload.get("displayTextMap") or {}).get(name, ""))
        source_value = normalized((item.get("sourceTextFrame") or {}).get("contents", ""))
        source_capacity = max((len(line) for line in source_value.splitlines()), default=0)
        plain_length = len(re.sub(r"\s+", "", raw_value))
        if source_capacity > 0 and plain_length <= source_capacity:
            continue
        value = natural_nonwrapping_lines(
            raw_value,
            maximum,
        )
        update_rule(
            payload,
            name,
            value,
            [name],
            "natural_nonwrapping_point_lines",
        )
        if "\n" in value:
            base_size = float(
                (item.get("textStyle") or {}).get("baseFontSize")
                or item.get("baseFontSize")
                or 0
            )
            if base_size > 0:
                payload.setdefault("displayRunsMap", {})[name] = [{
                    "start": 0,
                    "end": len(value),
                    "style": {"leading": round(base_size * 0.9, 3)},
                    "label": "manual_multiline_leading",
                }]

    if "access_summary_bubble" in names:
        station = normalized_station(
            content.get("walk_station") or content.get("station_name_core")
        )
        walk_minutes = digits(
            content.get("walk_minutes_number") or content.get("walk_minutes_display")
        )
        value = ""
        if station and walk_minutes:
            value = f"{station}駅まで\n徒歩{walk_minutes}分！"
        update_rule(
            payload,
            "access_summary_bubble",
            value,
            ["walk_station", "station_name_core", "walk_minutes_number", "walk_minutes_display"],
            "station_walk_summary",
        )

    for secondary_name in (
        "secondary_walk_route",
        "secondary_station_name_quoted",
        "secondary_station_suffix",
        "secondary_walking_time",
    ):
        if secondary_name not in names:
            continue
        update_rule(
            payload,
            secondary_name,
            "",
            [],
            "clear_secondary_access",
        )

    if "extra_point" in names:
        update_rule(
            payload,
            "extra_point",
            normalized(content.get("extra_point")),
            ["extra_point"],
            "direct",
        )

    room_size_target = next(
        (item for item in bounds.get("textBounds") or [] if item.get("name") == "room_size"),
        None,
    )
    room_size_value = (payload.get("displayTextMap") or {}).get("room_size")
    source_room_size = ((room_size_target or {}).get("sourceTextFrame") or {}).get("contents")
    if room_size_value and "㎡" not in normalized(source_room_size):
        update_rule(
            payload,
            "room_size",
            normalized(room_size_value).removesuffix("㎡"),
            ["exclusive_area"],
            "room_size_without_static_unit",
        )

    supported_names = PROJECT_TARGETS & names
    payload["warnings"] = [
        warning for warning in payload.get("warnings") or []
        if warning.get("name") not in supported_names
    ]
    summary = payload.get("summary") or {}
    summary["resolvedCount"] = sum(
        1 for value in (payload.get("displayTextMap") or {}).values() if normalized(value)
    )
    summary["warningCount"] = sum(
        len(warning.get("warnings") or []) for warning in payload.get("warnings") or []
    )


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--data-dir", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    data_dir = args.data_dir.resolve()
    content = json.loads((data_dir / "content.json").read_text(encoding="utf-8"))
    bounds = json.loads((data_dir / "base_text_bounds.json").read_text(encoding="utf-8"))
    payload = build_content_display_config(data_dir)
    apply_project_rules(payload, content, bounds)
    args.output.resolve().write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(args.output.resolve())


if __name__ == "__main__":
    main()
