#!/usr/bin/env python3
"""Preview or apply the split of mixed river boundaries into hydraulic and assimilation inputs.

Only config.nml, boundaries.txt, assimilation.txt and their series banks are changed.
Apply mode first saves every replaced file in a new river-input-backup-* directory.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import math
from pathlib import Path
import re
import shutil

NUMBER = r'[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eEdD][+-]?\d+)?'
IDENTIFIER = re.compile(r'[A-Za-z0-9_.-]{1,64}\Z')


def number(token: str) -> float:
    if not re.fullmatch(NUMBER, token):
        raise ValueError(f'Expected numeric setting, got {token!r}')
    result = float(token.lower().replace('d', 'e'))
    if not math.isfinite(result):
        raise ValueError(f'Nonfinite setting: {token}')
    return result


def numeric_setting(text: str, key: str, default: float | None = None) -> float:
    values = re.findall(rf'\b{key}\s*=\s*([^,\s/]+)', text, re.I)
    if len(values) > 1:
        raise ValueError(f'Duplicate {key} in config.nml')
    if not values:
        if default is None:
            raise ValueError(f'Explicit {key} required in config.nml')
        return default
    return number(values[0])


def routing_settings(config: str, replacements: dict[str, float | int]) -> str:
    mask = '\n'.join(line.split('!', 1)[0].ljust(len(line)) for line in config.split('\n'))
    match = re.search(r'(&routing\b)(.*?)(/|&end\b)', mask, re.I | re.S)
    if not match:
        raise ValueError('Missing &routing namelist in config.nml')
    body = config[match.start(2):match.end(2)]
    for key, value in replacements.items():
        pattern = rf'(\b{key}\s*=\s*)({NUMBER})(?=\s|,|$)'
        updated = False
        lines = []
        for line in body.split('\n'):
            code, marker, comment = line.partition('!')
            if re.search(pattern, code, re.I):
                code = re.sub(pattern, lambda m: m[1] + format(value, '.17g'), code, flags=re.I)
                updated = True
            lines.append(code + marker + comment)
        body = '\n'.join(lines)
        if not updated:
            body = '\n ' + key + '=' + format(value, '.17g') + ',' + body
    return config[:match.start(2)] + body + config[match.end(2):]


def prepare(directory: Path, fraction: float | None = None) -> tuple[dict[Path, bytes], list[str]]:
    """Return all proposed writes without mutating the input directory."""
    config_path = directory / 'config.nml'
    config = config_path.read_text()
    # Namelist comments cannot supply effective settings. Preserve the original text for writes.
    clean = '\n'.join(line.split('!', 1)[0] for line in config.splitlines())
    if numeric_setting(clean, 'assimilation_enabled', 0) != 0 or (directory / 'assimilation.txt').exists():
        raise ValueError('Inputs already contain assimilation settings; conversion requires the original mixed format')
    dt = numeric_setting(clean, 'model_timestep')
    old_fraction = numeric_setting(clean, 'assimilation_timescale_fraction', .2)
    if dt <= 0 or old_fraction <= 0:
        raise ValueError('Model timestep and assimilation timescale fraction must be positive')
    if fraction is not None and (not math.isfinite(fraction) or fraction <= 0):
        raise ValueError('Chosen global fraction must be finite and positive')
    enabled = numeric_setting(clean, 'boundaries_enabled', 0)
    if enabled not in (0, 1):
        raise ValueError('boundaries_enabled must be 0 or 1')
    source = directory / 'boundaries.txt'
    if not source.exists():
        if enabled:
            raise ValueError('Enabled boundaries.txt is missing')
        return {}, ['No mixed boundary input to migrate.']
    hydraulic, observations, responses, copies = [], [], [], {}
    ids: dict[str, set[str]] = {'boundary': set(), 'assimilation': set()}
    cells: dict[str, set[int]] = {'boundary': set(), 'assimilation': set()}
    kp_column = False
    for lineno, line in enumerate(source.read_text().splitlines(), 1):
        fields = line.split()
        if not fields:
            continue
        if fields[0].startswith('#'):
            header = line.lstrip()[1:].split()
            if header and header[0] == 'boundary_id':
                kp_column = 'kp' in header
                normal = [field for field in header if field != 'role']
                if kp_column and normal != ['boundary_id', 'catchment', 'condition', 'mode', 'series_id', 'timescale_seconds', 'kp']:
                    raise ValueError(f'Invalid kp header at line {lineno}')
            continue
        if len(fields) < 5:
            raise ValueError(f'Short mixed boundary record at line {lineno}')
        site, cell = fields[:2]
        if not IDENTIFIER.fullmatch(site) or site in ('.', '..') or not cell.isdecimal() or int(cell) < 1:
            raise ValueError(f'Invalid site/catchment at line {lineno}')
        role = fields[2] if fields[2] in ('downstream', 'prescription') else 'prescription'
        rest = fields[3:] if fields[2] in ('downstream', 'prescription') else fields[2:]
        bank = 'boundary' if role == 'downstream' else 'assimilation'
        if site in ids[bank] or int(cell) in cells[bank]:
            raise ValueError(f'Duplicate {bank} site or catchment at line {lineno}')
        ids[bank].add(site)
        cells[bank].add(int(cell))
        if bank == 'boundary' and len(rest) == 2 and rest[0] in ('bankfull', 'slope'):
            number(rest[1])
            hydraulic.append(' '.join([site, cell, 'downstream', *rest]))
            continue
        if len(rest) < 3 or rest[0] not in ('discharge', 'stage') or rest[1] not in ('instantaneous', 'interpolated'):
            raise ValueError(f'Invalid condition/mode at line {lineno}')
        series = rest[2]
        if not IDENTIFIER.fullmatch(series) or series in ('.', '..'):
            raise ValueError(f'Invalid series identifier at line {lineno}')
        path = directory / 'boundary_series' / (series + '.txt')
        if not path.is_file():
            raise ValueError(f'Missing source series {path}')
        if bank == 'boundary':
            if len(rest) not in (3, 5) or (len(rest) == 5 and rest[3] not in ('bankfull', 'slope')):
                raise ValueError(f'Invalid downstream settings at line {lineno}')
            if len(rest) == 5:
                number(rest[4])
            hydraulic.append(' '.join([site, cell, 'downstream', *rest]))
        else:
            if len(rest) > 5 or (len(rest) == 5 and not kp_column):
                raise ValueError(f'Retired limit or unlabelled kp at line {lineno}')
            tau = number(rest[3]) if len(rest) >= 4 else old_fraction * dt
            kp = number(rest[4]) if len(rest) == 5 else (4 if rest[0] == 'discharge' else 0)
            if tau <= 0 or kp < 0 or (rest[0] == 'stage' and kp != 0):
                raise ValueError(f'Invalid assimilation settings at line {lineno}')
            responses.append((site, tau))
            observations.append(' '.join([site, cell, *rest[:3], format(kp, '.17g')]))
            copies[directory / 'assimilation_series' / (series + '.txt')] = path.read_bytes()
    report = [f'{len(hydraulic)} downstream boundaries; {len(observations)} assimilation sites.']
    effective = responses[0][1] / dt if responses else old_fraction
    different = any(not math.isclose(tau, effective * dt, rel_tol=1e-12, abs_tol=1e-9) for _, tau in responses)
    if different and fraction is None:
        detail = ', '.join(f'{site}={tau:g}s' for site, tau in responses)
        raise ValueError('Heterogeneous response times require --assimilation-timescale-fraction; '+detail)
    selected = effective if fraction is None else fraction
    if not math.isfinite(selected * dt) or selected * dt <= 0:
        raise ValueError('Global response time must be finite and positive')
    report.append(f'Global timescale fraction: {selected:.17g} ({selected * dt:g} seconds).')
    for site, tau in responses:
        if not math.isclose(tau, selected * dt, rel_tol=1e-12, abs_tol=1e-9):
            report.append(f'Changed response time: {site}: {tau:g}s -> {selected * dt:g}s')
    config = routing_settings(config, {'boundaries_enabled': int(enabled and bool(hydraulic)),
        'assimilation_enabled': int(enabled and bool(observations)), 'assimilation_timescale_fraction': selected})
    writes = {config_path: config.encode(), source: ('# boundary_id catchment role condition mode series_id [fallback value]\n'+
        '\n'.join(hydraulic)+'\n').encode(), directory / 'assimilation.txt':
        ('# site_id catchment condition mode series_id kp\n'+'\n'.join(observations)+'\n').encode(), **copies}
    # Existing targets must agree; an unrelated bank must never be overwritten by migration.
    for path, data in copies.items():
        if path.exists() and path.read_bytes() != data:
            raise ValueError(f'Existing target series differs: {path}')
    return writes, report


def migrate(directory: Path, fraction: float | None = None, apply: bool = False) -> list[str]:
    writes, report = prepare(directory, fraction)
    report.extend(f'Write {path.relative_to(directory)} ({len(data)} bytes)' for path, data in writes.items())
    if apply and writes:
        stamp = datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S%fZ')
        backup = directory / ('river-input-backup-' + stamp)
        backup.mkdir()
        for path in writes:
            if path.exists():
                target = backup / path.relative_to(directory)
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(path, target)
        for path, data in writes.items():
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
        report.append(f'Applied; original files saved in {backup.name}')
    else:
        report.append('Preview only; pass --apply to write the migration.')
    return report


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('input_directory', type=Path)
    parser.add_argument('--assimilation-timescale-fraction', type=float)
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    try:
        print('\n'.join(migrate(args.input_directory, args.assimilation_timescale_fraction, args.apply)))
    except (ValueError, OSError) as error:
        parser.exit(2, f'Migration stopped before writing: {error}\n')


if __name__ == '__main__':
    main()
