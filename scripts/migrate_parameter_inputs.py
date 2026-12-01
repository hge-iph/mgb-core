"""Prepare absolute parameters once from inputs that used the former transforms.

The source directory stays unchanged. The new output directory records the
explicit float32 transforms and source/prepared fingerprints. Model runtime
never selects or performs this migration.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import shutil
import struct


PREPARATION = 'effective-parameters-v1'
RECORD_NAME = 'parameter_migration.json'


class MigrationFailure(ValueError):
    pass


def float32(value: float) -> float:
    try:
        result = struct.unpack('<f', struct.pack('<f', value))[0]
    except (OverflowError, struct.error) as error:
        raise MigrationFailure(f'Value exceeds float32 range: {value}') from error
    if not math.isfinite(result):
        raise MigrationFailure(f'Parameter must be finite: {value}')
    return result


def parse_field(field: str, decimals: int) -> float:
    # Default Fortran formatted input uses blank-null handling inside numeric fields.
    token = field.replace(' ', '').strip().replace('D', 'E').replace('d', 'e')
    if not token:
        return float32(0.0)
    if not re.fullmatch(r'[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[Ee][+-]?\d+)?', token):
        raise MigrationFailure(f'Unsupported numeric field: {field!r}; expected decimal or E/D notation')
    try:
        # Fortran Fw.d supplies an implied decimal only when the field has none.
        significand = re.split('[Ee]', token)[0]
        value = float(token)
        if '.' not in significand:
            value /= 10**decimals
        return float32(value)
    except ValueError as error:
        raise MigrationFailure(f'Invalid numeric field: {field!r}') from error


def format_field(value: float, width: int, decimals: int) -> str:
    target = float32(value)
    candidates = [f'{target:.{decimals}f}']
    for precision in range(10):
        fixed = f'{target:.{precision}f}'
        if '.' in fixed:
            fixed = fixed.rstrip('0').rstrip('.')
        if '.' not in fixed:
            fixed += '.'
        if fixed.startswith('0.'):
            fixed = fixed[1:]
        elif fixed.startswith('-0.'):
            fixed = '-'+fixed[2:]
        candidates.append(fixed)
        mantissa, exponent = f'{target:.{precision}e}'.split('e')
        mantissa = mantissa.rstrip('0').rstrip('.')
        if '.' not in mantissa:
            mantissa += '.'
        candidates.append(mantissa+'E'+str(int(exponent)))
    for token in candidates:
        if len(token) > width:
            continue
        try:
            represented = parse_field(token, decimals)
        except MigrationFailure:
            continue
        if struct.pack('<f', represented) == struct.pack('<f', target):
            return token.rjust(width)
    raise MigrationFailure(f'Cannot represent float32 {target!r} exactly in F{width}.{decimals}')


def read_counts(configuration: str) -> dict[str, int]:
    code = re.sub(r'!.*', '', configuration)
    counts = {}
    for key in ('hru_count', 'climate_region_count', 'subbasin_count'):
        match = re.search(r'\b'+key+r'\s*=\s*(\d+)\b', code, re.IGNORECASE)
        if match is None or int(match[1]) < 1:
            raise MigrationFailure(f'config.nml must define positive {key}')
        counts[key] = int(match[1])
    return counts


def prepare_effective_parameters(directory: Path) -> dict:
    """Migrate a freshly staged copy, refusing a previously recorded migration."""
    if (directory / RECORD_NAME).exists():
        raise MigrationFailure(f'Input already has a migration record: {directory / RECORD_NAME}')
    counts = read_counts((directory / 'config.nml').read_bytes().decode('latin-1'))
    hru_count = counts['hru_count']
    originals = {name: (directory / name).read_bytes() for name in ('vegetation.par', 'soil.par')}
    vegetation = [line.decode('latin-1') for line in originals['vegetation.par'].splitlines(keepends=True)]
    soil = [line.decode('latin-1') for line in originals['soil.par'].splitlines(keepends=True)]
    field_counts = {'surface_resistance': 0, 'WC': 0, 'Kinf': 0}
    try:
        for region in range(counts['climate_region_count']):
            for hru in range(hru_count):
                index = region*(4*hru_count+10)+3*hru_count+10+hru
                row = vegetation[index]
                if len(row.rstrip('\r\n')) < 70:
                    raise MigrationFailure(f'Short vegetation resistance row {index+1}')
                fields = []
                for month in range(12):
                    raw = parse_field(row[10+5*month:15+5*month], 2)
                    fields.append(format_field(float32(raw*float32(1.5)), 5, 2))
                    field_counts['surface_resistance'] += 1
                vegetation[index] = row[:10]+''.join(fields)+row[70:]
        for subbasin in range(counts['subbasin_count']):
            for hru in range(hru_count):
                index = subbasin*(hru_count+6)+2+hru
                row = soil[index]
                if len(row.rstrip('\r\n')) < 74:
                    raise MigrationFailure(f'Short soil parameter row {index+1}')
                wc = min(parse_field(row[58:66], 3), float32(0.1))
                kinf = min(parse_field(row[34:42], 3), float32(20.0))
                soil[index] = row[:58]+format_field(wc, 8, 3)+format_field(kinf, 8, 3)+row[74:]
                field_counts['WC'] += 1
                field_counts['Kinf'] += 1
    except IndexError as error:
        raise MigrationFailure('Parameter file is shorter than its configured layout') from error
    prepared = {'vegetation.par': ''.join(vegetation).encode('latin-1'),
                'soil.par': ''.join(soil).encode('latin-1')}
    record = {'preparation': PREPARATION, 'arithmetic': 'IEEE float32; exact field round-trip required',
              'transforms': {'surface_resistance': 'float32(value * float32(1.5))',
                             'WC': 'min(value, float32(0.1))',
                             'Kinf': 'min(Kint, float32(20.0))'},
              'counts': counts, 'fields': field_counts,
              'files': {name: {'source_sha256': hashlib.sha256(originals[name]).hexdigest(),
                               'prepared_sha256': hashlib.sha256(value).hexdigest()}
                        for name, value in prepared.items()}}
    # Every transformed field is checked before any parameter file is written.
    for name, data in prepared.items():
        (directory / name).write_bytes(data)
    (directory / RECORD_NAME).write_text(json.dumps(record, indent=2)+'\n')
    return record


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-dir', required=True, type=Path)
    parser.add_argument('--output-dir', required=True, type=Path)
    arguments = parser.parse_args()
    source = arguments.source_dir.resolve()
    output = arguments.output_dir.resolve()
    if source == output or source in output.parents or output in source.parents:
        parser.error('Source and output directories must be separate, nonoverlapping trees')
    if output.exists():
        parser.error('Output directory must be new; migration is a one-time operation')
    try:
        shutil.copytree(source, output)
        record = prepare_effective_parameters(output)
    except (OSError, ValueError) as error:
        if output.exists():
            shutil.rmtree(output)
        parser.exit(1, f'Parameter migration failed: {error}\n')
    print(f'Prepared {record["preparation"]}: resistance ×1.5; WC=min(WC,0.1); Kinf=min(Kint,20).')
    print(f'Source preserved: {source}; prepared inputs and fingerprints: {output}')


if __name__ == '__main__':
    main()
