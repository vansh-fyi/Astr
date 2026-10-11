#!/usr/bin/env python3
"""Offline search experiment on OpenNGC aliases, not a production search engine.

Builds a one-edit deletion index, validates candidates by edit distance, and
measures a possible static sharding layout. No network calls or raw-data export.
"""
import argparse
import bisect
import csv
import gzip
import hashlib
import json
import re
from collections import defaultdict
from pathlib import Path


def key(text):
    return re.sub(r'[^A-Z0-9]', '', text.upper())


def deletions(text):
    return {text} | {text[:i] + text[i+1:] for i in range(len(text))}


def one_edit(a, b):
    """Exact or one insertion/deletion/substitution/adjacent transposition."""
    if a == b:
        return True
    if abs(len(a)-len(b)) > 1:
        return False
    if len(a) == len(b):
        positions = [i for i in range(len(a)) if a[i] != b[i]]
        return len(positions) == 1 or (len(positions) == 2 and
               positions[1] == positions[0]+1 and
               a[positions[0]] == b[positions[1]] and a[positions[1]] == b[positions[0]])
    short, long = (a,b) if len(a) < len(b) else (b,a)
    return any(long[:i]+long[i+1:] == short for i in range(len(long)))


def serialise(value):
    return json.dumps(value, separators=(',', ':'), sort_keys=True).encode()


def run(folder):
    aliases = defaultdict(set)
    provenance = {}
    for filename in ('NGC.csv','addendum.csv'):
        p = folder/filename
        provenance[filename] = hashlib.sha256(p.read_bytes()).hexdigest()
        with p.open() as stream:
            for row in csv.DictReader(stream, delimiter=';'):
                names = [row['Name']] + (['M'+row['M']] if row['M'] else [])
                names += row['Identifiers'].split(',') + row['Common names'].split(',')
                for name in names:
                    k = key(name)
                    if k:
                        aliases[k].add(row['Name'])
    terms = sorted(aliases)
    index = defaultdict(list)
    for term in terms:
        for variant in deletions(term):
            index[variant].append(term)

    def search(query, cap=200):
        q = key(query)
        candidates = set()
        for variant in sorted(deletions(q)):
            # A posting list could be much larger at survey scale. Mark truncation.
            for term in index.get(variant, []):
                candidates.add(term)
                if len(candidates) > cap:
                    return {'truncated':True, 'objects':[], 'candidate_terms':len(candidates)}
        hits = sorted({oid for term in candidates if one_edit(q,term) for oid in aliases[term]})
        return {'truncated':False, 'objects':hits[:50], 'candidate_terms':len(candidates),
                'results_truncated':len(hits)>50}

    cases = []
    for query, expected in [('Andromeda Galaxy','NGC0224'),('Andromdea Galaxy','NGC0224'),
                            ('Andromeda Galaxi','NGC0224'),('Pleiades','Mel022'),
                            ('Pleiads','Mel022'),('M31','NGC0224')]:
        result = search(query)
        assert expected in result['objects'], (query, expected, result)
        cases.append({'query':query,'expected':expected,**result})
    # Test all one-edit mutations for a bounded deterministic sample against an
    # independent dynamic-programming distance oracle, not only happy examples.
    def distance(a,b):
        d = [[0]*(len(b)+1) for _ in range(len(a)+1)]
        for i in range(len(a)+1): d[i][0]=i
        for j in range(len(b)+1): d[0][j]=j
        for i in range(1,len(a)+1):
            for j in range(1,len(b)+1):
                d[i][j]=min(d[i-1][j]+1,d[i][j-1]+1,d[i-1][j-1]+(a[i-1]!=b[j-1]))
                if i>1 and j>1 and a[i-1]==b[j-2] and a[i-2]==b[j-1]:
                    d[i][j]=min(d[i][j],d[i-2][j-2]+1)
        return d[-1][-1]
    checks=0
    for a in ['ABC','ABCD','M31','ANDROMEDA','PLEIADES','12345']:
        for b in deletions(a) | {a+'X', 'X'+a, a[::-1], a[:1]+'X'+a[2:], a[1:2]+a[:1]+a[2:]}:
            assert one_edit(a,b) == (distance(a,b)<=1),(a,b)
            checks+=1
    assert search('ZZZZUNRELATEDOBJECTZZZZ')['objects']==[]
    assert search('M31',cap=0)['truncated']
    # Hash variant keys into 256 compressed static shards. IDs and aliases live
    # in postings here; this is a deliberately simple size model, not shipped data.
    shards=defaultdict(dict)
    for variant, postings in index.items():
        shard=hashlib.sha256(variant.encode()).digest()[0]
        shards[shard][variant]=[[term,sorted(aliases[term])] for term in postings]
    sizes=[len(gzip.compress(serialise(v),mtime=0)) for v in shards.values()]
    query='ANDROMDEAGALAXY'
    touched={hashlib.sha256(v.encode()).digest()[0] for v in deletions(query)}
    ordered=sorted(sizes)
    prefix='ANDRO'
    start=bisect.bisect_left(terms,prefix)
    prefix_terms=terms[start:start+51]
    prefix_terms=[t for t in prefix_terms if t.startswith(prefix)]
    assert any('NGC0224' in aliases[t] for t in prefix_terms)
    return {'scope':'OpenNGC sample only; no cloud/mobile timing or global coverage proof',
            'input_sha256':provenance,'unique_normalised_aliases':len(terms),
            'alias_object_pairs':sum(map(len,aliases.values())),
            'deletion_keys':len(index),'postings':sum(map(len,index.values())),
            'largest_posting_terms':max(map(len,index.values())),
            'static_shards':len(shards),'shards_gzip_bytes':sum(sizes),
            'max_shard_gzip_bytes':max(sizes),'median_shard_gzip_bytes':ordered[len(ordered)//2],
            'example_typo_shard_reads':len(touched),
            'example_typo_download_bytes':sum(len(gzip.compress(serialise(shards[n]),mtime=0)) for n in touched if n in shards),
            'distance_oracle_checks':checks,'cases':cases,
            'checks':'passed positive aliases/typos, prefix, negative, truncation, independent distance oracle',
            'limitations':['ASCII-normalised retrieval keys only; never use these as canonical identity',
                           'one-edit whole-name matching only, not multiple errors or multilingual search',
                           'no source reconciliation; OpenNGC duplicates remain candidates',
                           'numeric near matches are suggestions and must never replace exact IDs',
                           'shard compression does not bound memory or download sizes for other sources']}


if __name__ == '__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--inputs',type=Path,required=True)
    parser.add_argument('--output',type=Path,required=True)
    args=parser.parse_args()
    result=run(args.inputs)
    args.output.write_text(json.dumps(result,indent=2)+'\n')
    print(json.dumps({k:v for k,v in result.items() if k not in ('cases','input_sha256')},indent=2))
