"""Extract candidate centre coverage from NAIF's summary, not kernel adoption."""
import argparse
import hashlib
import json
from pathlib import Path
import re

CANDIDATES = {'mar099s.bsp': (499, 4), 'jup365.bsp': (599, 5),
              'sat441.bsp': (699, 6), 'ura184_part-2.bsp': (799, 7),
              'nep097.bsp': (899, 8), 'plu060.bsp': (999, 9)}
SOURCE = 'https://naif.jpl.nasa.gov/pub/naif/generic_kernels/spk/satellites/aa_summaries.txt'


def inventory(path):
    source = path.read_text()
    rows = []
    for name, (target, centre) in CANDIDATES.items():
        marker = f'Summary for: {name}\n'
        if marker not in source:
            raise ValueError(f'Missing summary for {name}')
        block = source.split(marker, 1)[1].split('Summary for:', 1)[0]
        links = re.findall(r'\((\d+)\) w\.r\.t\.[^\n]*?\((\d+)\)', block)
        if (str(target), str(centre)) not in links:
            raise ValueError(f'No expected centre segment reported for {name}')
        intervals = [line.strip() for line in block.splitlines()
                     if re.match(r'\s*\d{4} [A-Z]{3} ', line)]
        rows.append({'file': name, 'target': target, 'centre': centre,
                     'sourceUrl': SOURCE.rsplit('/', 1)[0] + '/' + name,
                     'summaryIntervalsEt': intervals,
                     'alsoReportsTargets': sorted({int(a) for a, _ in links} - {target}),
                     'status': 'summary-only candidate; binary types, consistency, size and packaging not qualified'})
    return {'source': SOURCE, 'sourceSha256': hashlib.sha256(path.read_bytes()).hexdigest(),
            'selection': 'Investigation shortlist, not complete satellite coverage or adopted kernel set',
            'candidates': rows}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('summary', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    args.output.write_text(json.dumps(inventory(args.summary), indent=2) + '\n')
