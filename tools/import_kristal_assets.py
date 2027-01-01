#!/usr/bin/env python3
"""Copy the Deltarune assets needed by the overworld template from a Kristal checkout.

Only an explicit allowlist is copied (no bulk copy of the Kristal repo). Kristal is expected at
/mnt/data/Kristal by default; pass --source to point elsewhere. Re-running is idempotent.

Usage:
    python3 tools/import_kristal_assets.py
    python3 tools/import_kristal_assets.py --source /path/to/Kristal
"""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import struct
import sys
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_SOURCE = Path("/mnt/data/Kristal")
DEST_ROOT = ROOT / "assets" / "dr"

# Kristal source (relative to checkout root) -> destination (relative to assets/dr).
SPRITE_DIRS: dict[str, str] = {
    # All party character sprites: the core Kristal party tree plus the complementary
    # MagicalGlassRedux party set (light-world battle frames, Frisk, Noelle dark_transition)
    # used by the repo's Frisk actor.
    "assets/sprites/party": "sprites/party",
    "mods/dvls/libraries/MagicalGlassRedux/assets/sprites/party": "sprites/party",
    "assets/sprites/ui/box/dark": "sprites/ui/box/dark",
    "assets/sprites/ui/box/light": "sprites/ui/box/light",
    # DR battle UI textures: background grid, action buttons, TP bars, enemy status icons/msg,
    # attack cursor/press sprites, chartarget.
    "assets/sprites/ui/battle": "sprites/ui/battle",
    # Enemy dialogue speech bubble pieces (for the battle speech bubble UI).
    "assets/sprites/bubbles": "sprites/bubbles",
    # Spell / skill VFX: Rude Buster beam+bursts, heal/spare sparkles and Ice Shock particles.
    "assets/sprites/effects/rudebuster": "sprites/effects/rudebuster",
    "assets/sprites/effects/spare": "sprites/effects/spare",
    "assets/sprites/effects/defeat": "sprites/effects/defeat",
    "assets/sprites/effects/icespell": "sprites/effects/icespell",
    # Complete player/heart sprites (battle soul, menu cursors, break/dodge/graze frames).
    "assets/sprites/player": "sprites/player",
    # Kristal/Deltarune dialogue face/portrait sets (chapter 1 party, light/dark & style variants).
    "assets/sprites/face/noelle": "sprites/face/noelle",
    "assets/sprites/face/ralsei": "sprites/face/ralsei",
    "assets/sprites/face/ralsei_hat": "sprites/face/ralsei_hat",
    "assets/sprites/face/susie": "sprites/face/susie",
    "assets/sprites/face/susie_bangs": "sprites/face/susie_bangs",
}

SPRITE_FILES: dict[str, str] = {
    "assets/sprites/world/events/savepoint_1.png": "sprites/world/events/savepoint_1.png",
    "assets/sprites/world/events/savepoint_2.png": "sprites/world/events/savepoint_2.png",
    "assets/sprites/world/events/savepoint_3.png": "sprites/world/events/savepoint_3.png",
    "assets/sprites/world/events/savepoint_4.png": "sprites/world/events/savepoint_4.png",
    "assets/sprites/world/events/savepoint_5.png": "sprites/world/events/savepoint_5.png",
    "assets/sprites/world/events/savepoint_6.png": "sprites/world/events/savepoint_6.png",
    "assets/sprites/world/events/treasure_chest_1.png": "sprites/world/events/treasure_chest_1.png",
    "assets/sprites/world/events/treasure_chest_2.png": "sprites/world/events/treasure_chest_2.png",
    "assets/sprites/world/events/push_block.png": "sprites/world/events/push_block.png",
    "assets/sprites/world/events/push_block_solved.png": "sprites/world/events/push_block_solved.png",
    # P6: the built-in DR dummy enemy battle idle sprite (from the bundled Kristal dvls mod).
    "mods/dvls/assets/sprites/enemies/dummy/idle.png": "sprites/enemies/dummy/idle.png",
    # P6: the built-in DR small bullet fired by dummy enemy waves.
    "mods/dvls/assets/sprites/bullets/smallbullet.png": "sprites/bullets/smallbullet.png",
    # Standalone special face that lives at the root of Kristal's face folder.
    "assets/sprites/face/starwalker.png": "sprites/face/starwalker.png",
}

UI_MENU_FILES: dict[str, str] = {
    # Dark world menu top bar buttons and description labels.
    "assets/sprites/ui/menu/btn/item.png": "sprites/ui/menu/btn/item.png",
    "assets/sprites/ui/menu/btn/item_h.png": "sprites/ui/menu/btn/item_h.png",
    "assets/sprites/ui/menu/btn/equip.png": "sprites/ui/menu/btn/equip.png",
    "assets/sprites/ui/menu/btn/equip_h.png": "sprites/ui/menu/btn/equip_h.png",
    "assets/sprites/ui/menu/btn/power.png": "sprites/ui/menu/btn/power.png",
    "assets/sprites/ui/menu/btn/power_h.png": "sprites/ui/menu/btn/power_h.png",
    "assets/sprites/ui/menu/btn/config.png": "sprites/ui/menu/btn/config.png",
    "assets/sprites/ui/menu/btn/config_h.png": "sprites/ui/menu/btn/config_h.png",
    "assets/sprites/ui/menu/desc/item.png": "sprites/ui/menu/desc/item.png",
    "assets/sprites/ui/menu/desc/equip.png": "sprites/ui/menu/desc/equip.png",
    "assets/sprites/ui/menu/desc/power.png": "sprites/ui/menu/desc/power.png",
    "assets/sprites/ui/menu/desc/config.png": "sprites/ui/menu/desc/config.png",
    # Submenu captions and stat / equipment icons.
    "assets/sprites/ui/menu/caption_char.png": "sprites/ui/menu/caption_char.png",
    "assets/sprites/ui/menu/caption_equipped.png": "sprites/ui/menu/caption_equipped.png",
    "assets/sprites/ui/menu/caption_stats.png": "sprites/ui/menu/caption_stats.png",
    "assets/sprites/ui/menu/caption_weapons.png": "sprites/ui/menu/caption_weapons.png",
    "assets/sprites/ui/menu/caption_armors.png": "sprites/ui/menu/caption_armors.png",
    "assets/sprites/ui/menu/caption_spells.png": "sprites/ui/menu/caption_spells.png",
    "assets/sprites/ui/menu/caption_tp.png": "sprites/ui/menu/caption_tp.png",
    "assets/sprites/ui/menu/icon/sword.png": "sprites/ui/menu/icon/sword.png",
    "assets/sprites/ui/menu/icon/armor.png": "sprites/ui/menu/icon/armor.png",
    "assets/sprites/ui/menu/icon/magic.png": "sprites/ui/menu/icon/magic.png",
    # Dark-world equipment item icons and equip-bonus preview icon (Kristal DarkEquipMenu).
    "assets/sprites/ui/menu/icon/axe.png": "sprites/ui/menu/icon/axe.png",
    "assets/sprites/ui/menu/icon/scarf.png": "sprites/ui/menu/icon/scarf.png",
    "assets/sprites/ui/menu/icon/ring.png": "sprites/ui/menu/icon/ring.png",
    "assets/sprites/ui/menu/icon/shard.png": "sprites/ui/menu/icon/shard.png",
    "assets/sprites/ui/menu/icon/up.png": "sprites/ui/menu/icon/up.png",
    "assets/sprites/ui/menu/equip/armor_1.png": "sprites/ui/menu/equip/armor_1.png",
    "assets/sprites/ui/menu/equip/armor_2.png": "sprites/ui/menu/equip/armor_2.png",
    "assets/sprites/ui/menu/equip/axe.png": "sprites/ui/menu/equip/axe.png",
    "assets/sprites/ui/menu/equip/ring.png": "sprites/ui/menu/equip/ring.png",
    "assets/sprites/ui/menu/equip/scarf.png": "sprites/ui/menu/equip/scarf.png",
    "assets/sprites/ui/menu/equip/sword.png": "sprites/ui/menu/equip/sword.png",
    # HP icon and scroll arrow (cursors come from the full sprites/player tree).
    "assets/sprites/ui/hp.png": "sprites/ui/hp.png",
    "assets/sprites/ui/page_arrow_down.png": "sprites/ui/page_arrow_down.png",
}

AUDIO_FILES: dict[str, str] = {
    "assets/sounds/save.wav": "audio/save.wav",
    "assets/sounds/power.wav": "audio/power.wav",
    "assets/sounds/dooropen.wav": "audio/dooropen.wav",
    "assets/sounds/doorclose.wav": "audio/doorclose.wav",
    "assets/sounds/item.wav": "audio/item.wav",
    "assets/sounds/alert.wav": "audio/alert.wav",
    # Overworld ChaserEnemy contact horn (played twice, second copy pitched up).
    "assets/sounds/tensionhorn.wav": "audio/tensionhorn.wav",
    # DR battle UI / attack / status sounds (Kristal source names).
    "assets/sounds/ui_move.wav": "audio/ui_move.wav",
    "assets/sounds/ui_select.wav": "audio/ui_select.wav",
    "assets/sounds/ui_cancel.wav": "audio/ui_cancel.wav",
    "assets/sounds/ui_cancel_small.wav": "audio/ui_cancel_small.wav",
    "assets/sounds/ui_cant_select.wav": "audio/ui_cant_select.wav",
    "assets/sounds/spare.wav": "audio/spare.wav",
    "assets/sounds/defeatrun.wav": "audio/defeatrun.wav",
    "assets/sounds/damage.wav": "audio/damage.wav",
    "assets/sounds/hurt.wav": "audio/hurt.wav",
    "assets/sounds/graze.wav": "audio/graze.wav",
    "assets/sounds/impact.wav": "audio/impact.wav",
    # Kristal Battle:onIntroState() weapon draw sound.
    "assets/sounds/weaponpull_fast.wav": "audio/weaponpull_fast.wav",
    # DR spell / skill effect sounds (Kristal Assets.playSound names).
    "assets/sounds/rudebuster_swing.wav": "audio/rudebuster_swing.wav",
    "assets/sounds/rudebuster_hit.wav": "audio/rudebuster_hit.wav",
    "assets/sounds/scytheburst.wav": "audio/scytheburst.wav",
    "assets/sounds/spell_pacify.ogg": "audio/spell_pacify.ogg",
    "assets/sounds/icespell.ogg": "audio/icespell.ogg",
    "assets/sounds/spellcast.wav": "audio/spellcast.wav",
    "assets/sounds/mercyadd.wav": "audio/mercyadd.wav",
}

FONT_FILES: dict[str, str] = {
    "assets/fonts/main.ttf": "fonts/main.ttf",
    "assets/fonts/small.ttf": "fonts/small.ttf",
    "assets/fonts/main_mono.ttf": "fonts/main_mono.ttf",
    # Bitmap font strip imported as Font Data (Image Font): HP numbers in the menu health bar.
    "assets/fonts/smallnumbers.png": "fonts/smallnumbers.png",
    # DR floating battle numbers: 20x20 LÖVE image-font cells (bignumbers for damage/heal,
    # goldnumbers for MERCY percentages).
    "assets/fonts/bignumbers.png": "fonts/bignumbers.png",
    "assets/fonts/goldnumbers.png": "fonts/goldnumbers.png",
}

GROUPS: list[tuple[str, dict[str, str], str | None]] = [
    # Recursive: SPRITE_DIRS entries point at whole sprite trees (e.g. sprites/party).
    ("sprites", SPRITE_DIRS, "**/*.png"),
    ("world_events", SPRITE_FILES, None),
    ("ui_menu", UI_MENU_FILES, None),
    ("audio", AUDIO_FILES, None),
    ("fonts", FONT_FILES, None),
]


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 16), b""):
            digest.update(chunk)
    return digest.hexdigest()


# ---------------------------------------------------------------------------------------
# smallnumbers.png preprocessing (LÖVE variable-width image font -> uniform image font)
# ---------------------------------------------------------------------------------------

# LÖVE image fonts (used by Kristal) separate variable-width glyphs with a column filled with
# the top-left pixel's colour. Godot's ResourceImporterImageFont requires a uniform grid, so we
# repack the 21 glyphs into 14 px wide cells (the widest glyph, "/", is 14 px) and let the .import
# character_ranges supply the real per-glyph advances (8 px normally, 4 px for ".", 14 px for "/").
SMALLNUMBERS_GLYPH_COUNT: int = 21


def _read_indexed_png(path: Path) -> tuple[int, int, list[bytearray], list[tuple[int, int, int]], list[int]]:
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"not a PNG: {path}")
    pos = 8
    idat = bytearray()
    palette = b""
    transparency = b""
    width = height = bit_depth = color_type = interlace = 0
    while pos < len(data):
        length = struct.unpack(">I", data[pos:pos + 4])[0]
        chunk_type = data[pos + 4:pos + 8]
        chunk = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if chunk_type == b"IHDR":
            width, height, bit_depth, color_type, _compression, _filter, interlace = struct.unpack(">IIBBBBB", chunk)
        elif chunk_type == b"PLTE":
            palette = chunk
        elif chunk_type == b"tRNS":
            transparency = chunk
        elif chunk_type == b"IDAT":
            idat.extend(chunk)
        elif chunk_type == b"IEND":
            break
    if bit_depth != 8 or color_type != 3 or interlace != 0:
        raise ValueError(f"expected an 8-bit non-interlaced indexed PNG: {path}")

    raw = zlib.decompress(bytes(idat))
    stride = width
    rows: list[bytearray] = []
    previous = bytearray(stride)
    offset = 0
    for _y in range(height):
        filter_type = raw[offset]
        offset += 1
        current = bytearray(raw[offset:offset + stride])
        offset += stride
        for x in range(stride):
            left = current[x - 1] if x > 0 else 0
            up = previous[x]
            up_left = previous[x - 1] if x > 0 else 0
            if filter_type == 1:
                current[x] = (current[x] + left) & 255
            elif filter_type == 2:
                current[x] = (current[x] + up) & 255
            elif filter_type == 3:
                current[x] = (current[x] + ((left + up) // 2)) & 255
            elif filter_type == 4:
                p = left + up - up_left
                pa, pb, pc = abs(p - left), abs(p - up), abs(p - up_left)
                predictor = left if pa <= pb and pa <= pc else (up if pb <= pc else up_left)
                current[x] = (current[x] + predictor) & 255
        rows.append(current)
        previous = current

    colors = [(palette[i * 3], palette[i * 3 + 1], palette[i * 3 + 2]) for i in range(len(palette) // 3)]
    alphas = [transparency[i] if i < len(transparency) else 255 for i in range(len(colors))]
    return width, height, rows, colors, alphas


def _write_rgba_png(path: Path, width: int, height: int, rows: list[bytes]) -> None:
    raw = bytearray()
    for row in rows:
        raw.append(0)  # filter: None
        raw.extend(row)

    def chunk(tag: bytes, payload: bytes) -> bytes:
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)

    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def build_smallnumbers_image_font(source_path: Path, dest_path: Path) -> None:
    """Repack Kristal's LÖVE image font strip into a uniform-grid PNG for Godot Image Font."""
    width, height, rows, colors, alphas = _read_indexed_png(source_path)
    spacer = rows[0][0]
    separator_columns = [x for x in range(width) if all(rows[y][x] == spacer for y in range(height))]
    if len(separator_columns) != SMALLNUMBERS_GLYPH_COUNT + 1:
        raise ValueError(f"expected {SMALLNUMBERS_GLYPH_COUNT} separated glyphs, found {len(separator_columns) - 1}")

    segments = [(separator_columns[i] + 1, separator_columns[i + 1]) for i in range(SMALLNUMBERS_GLYPH_COUNT)]
    cell_width = max(end - start for start, end in segments)
    if cell_width != 14:
        raise ValueError(f"expected a 14 px widest glyph, got {cell_width} px")

    out_width = SMALLNUMBERS_GLYPH_COUNT * cell_width
    out_rows: list[bytearray] = [bytearray(out_width * 4) for _ in range(height)]
    for glyph_index, (start, end) in enumerate(segments):
        cell_x = glyph_index * cell_width
        for y in range(height):
            for sx in range(start, end):
                color_index = rows[y][sx]
                if color_index == spacer:
                    continue
                alpha = alphas[color_index] if color_index < len(alphas) else 255
                if alpha <= 0:
                    continue
                r, g, b = colors[color_index] if color_index < len(colors) else (255, 255, 255)
                offset = (cell_x + (sx - start)) * 4
                out_rows[y][offset:offset + 4] = bytes((r, g, b, alpha))

    dest_path.parent.mkdir(parents=True, exist_ok=True)
    _write_rgba_png(dest_path, out_width, height, [bytes(row) for row in out_rows])


def collect_entries(source: Path) -> list[tuple[str, Path, str]]:
    entries: list[tuple[str, Path, str]] = []
    for group_name, mapping, glob_pattern in GROUPS:
        for source_rel, dest_rel in mapping.items():
            source_path = source / source_rel
            if glob_pattern is not None:
                if not source_path.is_dir():
                    raise FileNotFoundError(f"missing sprite directory: {source_path}")
                files = sorted(p for p in source_path.glob(glob_pattern) if p.is_file())
                if not files:
                    raise FileNotFoundError(f"no {glob_pattern} files in {source_path}")
                for file_path in files:
                    relative = file_path.relative_to(source_path).as_posix()
                    entries.append((group_name, file_path, f"{dest_rel}/{relative}"))
            else:
                if not source_path.is_file():
                    raise FileNotFoundError(f"missing source file: {source_path}")
                entries.append((group_name, source_path, dest_rel))
    return entries


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE)
    args = parser.parse_args()

    source = args.source.resolve()
    if not source.is_dir():
        print(f"Kristal source directory not found: {source}", file=sys.stderr)
        return 1

    try:
        entries = collect_entries(source)
    except FileNotFoundError as error:
        print(str(error), file=sys.stderr)
        return 1

    DEST_ROOT.mkdir(parents=True, exist_ok=True)
    manifest_files: list[dict[str, str]] = []
    for group_name, source_path, dest_rel in entries:
        dest_path = DEST_ROOT / dest_rel
        dest_path.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source_path, dest_path)
        manifest_files.append(
            {
                "group": group_name,
                "source": source_path.relative_to(source).as_posix(),
                "dest": dest_rel,
                "sha256": sha256(dest_path),
            }
        )

    # Repack the LÖVE image font strip into a uniform 14 px-cell grid for Godot's Image Font importer.
    source_strip = DEST_ROOT / "fonts" / "smallnumbers.png"
    imf_strip = DEST_ROOT / "fonts" / "smallnumbers_imf.png"
    build_smallnumbers_image_font(source_strip, imf_strip)
    generated_files = [
        {
            "source": "fonts/smallnumbers.png",
            "dest": "fonts/smallnumbers_imf.png",
            "note": (
                "Generated 21 x 14 px cells (294x10) from Kristal's 1 px blue-separated LÖVE image "
                "font; imported as font_data_image with per-glyph advances in the .import file."
            ),
            "sha256": sha256(imf_strip),
        }
    ]

    manifest = {
        "source": "Kristal (https://github.com/KristalTeam/Shadow)",
        "note": (
            "Deltarune sprites, audio and fonts are copyrighted by their respective owners; "
            "these files are not covered by this project's MIT license."
        ),
        "files": manifest_files,
        "generated": generated_files,
    }
    manifest_path = DEST_ROOT / "import_manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    grouped: dict[str, int] = {}
    for entry in manifest_files:
        grouped[entry["group"]] = grouped.get(entry["group"], 0) + 1
    print(json.dumps({"copied": len(manifest_files), "groups": grouped, "manifest": str(manifest_path)}, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
