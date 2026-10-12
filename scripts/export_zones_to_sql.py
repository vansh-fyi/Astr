#!/usr/bin/env python3
"""
Export zones.db to SQL files for Cloudflare D1.
Splits output into chunks to stay within D1 upload limits (100MB).
"""

import struct
import os
import sys
import argparse
from pathlib import Path
from tqdm import tqdm

# D1 Limit for 'wrangler d1 execute' is roughly 100MB uncompressed SQL.
# We target 10MB chunks for reliable remote imports.
MAX_CHUNK_SIZE = 10 * 1024 * 1024  

def write_meta(output_dir: Path, records: int):
    """Write zones_meta.sql: the record count in a one-row-per-key table.

    The Worker's /stats reads this single row instead of counting the zones
    table, which would read every row (37.5M) against D1's daily read limit.
    Run it after every zones_part file.
    """
    output_dir.mkdir(parents=True, exist_ok=True)
    path = output_dir / "zones_meta.sql"
    with open(path, 'w') as f:
        f.write("-- Cloudflare D1 Import - record count; run after every zones_part file\n")
        f.write("CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value INTEGER NOT NULL);\n")
        f.write(f"INSERT OR REPLACE INTO meta (key, value) VALUES ('records', {records});\n")
    print(f"Wrote {path} (records = {records:,})")


def header_count(db_path: Path) -> int:
    """Record count from the zones.db header."""
    with open(db_path, 'rb') as f:
        header = f.read(16)
    if len(header) < 16:
        print("Error: File too short")
        sys.exit(1)
    return struct.unpack('<Q', header[8:16])[0]


def export_to_sql(db_path: Path, output_dir: Path):
    if not db_path.exists():
        print(f"Error: Database not found: {db_path}")
        sys.exit(1)

    print(f"Exporting {db_path} to SQL...")
    output_dir.mkdir(parents=True, exist_ok=True)

    # Base filename for chunks
    base_name = output_dir / "zones_part"
    
    current_chunk = 1
    current_size = 0
    written = 0
    
    # Open first chunk
    f_sql = open(f"{base_name}{current_chunk}.sql", 'w')
    f_sql.write("-- Cloudflare D1 Import - Part 1\n")
    f_sql.write("DROP TABLE IF EXISTS zones;\n")
    f_sql.write("CREATE TABLE IF NOT EXISTS zones (h3 INTEGER PRIMARY KEY, zone INTEGER, radiance REAL, sqm REAL);\n")
    
    # We buffer INSERTs: "INSERT INTO zones VALUES (...), (...), ...;"
    # A single statement can be up to 1MB, but let's keep it smaller for safety.
    batch_size = 1000
    batch = []
    
    def flush_batch():
        nonlocal current_size, current_chunk, f_sql
        if not batch:
            return
            
        # Create insert statement
        values = ",".join(batch)
        stmt = f"INSERT INTO zones (h3, zone, radiance, sqm) VALUES {values};\n"
        
        # Check if adding this would exceed chunk size
        stmt_len = len(stmt)
        if current_size + stmt_len > MAX_CHUNK_SIZE:
            f_sql.close()
            current_chunk += 1
            f_sql = open(f"{base_name}{current_chunk}.sql", 'w')
            f_sql.write(f"-- Cloudflare D1 Import - Part {current_chunk}\n")
            current_size = 0
            
        f_sql.write(stmt)
        current_size += stmt_len
        batch.clear()

    with open(db_path, 'rb') as f:
        # Read Header
        header = f.read(16)
        if len(header) < 16:
            print("Error: File too short")
            sys.exit(1)
            
        magic = header[:8]
        count = struct.unpack('<Q', header[8:16])[0]
        
        print(f"Total records: {count:,}")
        
        # 20 bytes per record
        # Format: <Q (h3), B (zone), <f (radiance), <f (sqm), 3x (pad)
        
        pbar = tqdm(total=count, desc="Converting")
        
        while True:
            chunk = f.read(20 * 10000) # Read 10k records at a time
            if not chunk:
                break
                
            num_in_chunk = len(chunk) // 20
            
            for i in range(num_in_chunk):
                offset = i * 20
                record_bytes = chunk[offset:offset+20]
                
                h3_int = struct.unpack('<Q', record_bytes[:8])[0]
                zone = struct.unpack('B', record_bytes[8:9])[0]
                radiance = struct.unpack('<f', record_bytes[9:13])[0]
                sqm = struct.unpack('<f', record_bytes[13:17])[0]
                
                # Format string for SQL
                # Use replace to handle potential float weirdness, though struct.unpack gives standard floats
                batch.append(f"({h3_int}, {zone}, {radiance:.6f}, {sqm:.2f})")
                written += 1
                
                if len(batch) >= batch_size:
                    flush_batch()
            
            pbar.update(num_in_chunk)
            
        # Flush remaining
        flush_batch()
        pbar.close()
        
    f_sql.close()
    if written != count:
        print(f"Error: header says {count:,} records but {written:,} were written")
        sys.exit(1)
    print(f"\nSuccess! Created {current_chunk} SQL files in {output_dir}")
    write_meta(output_dir, written)

def main():
    script_dir = Path(__file__).parent
    zones_dir = script_dir.parent / 'data' / 'zones'
    
    parser = argparse.ArgumentParser(description='Convert zones.db to SQL')
    parser.add_argument('--db', type=str, default=str(zones_dir / 'zones.db'))
    parser.add_argument('--out', type=str, default=str(zones_dir))
    parser.add_argument('--meta-only', action='store_true',
                        help='write only zones_meta.sql, from the zones.db header count')

    args = parser.parse_args()

    if args.meta_only:
        write_meta(Path(args.out), header_count(Path(args.db)))
    else:
        export_to_sql(Path(args.db), Path(args.out))

if __name__ == '__main__':
    main()
