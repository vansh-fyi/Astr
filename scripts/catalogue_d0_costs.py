#!/usr/bin/env python3
"""Scenario calculator, not a quote. Rates checked 2026-10-10; USD/month."""
import json
import math


def scenario(dau, hit_rate):
    searches = dau * 8 * 30
    details = searches * 0.5
    downloads = dau * 0.2  # requests, not bytes; 0.2 packs/DAU/month
    requests = searches + details + downloads
    misses = (searches + details) * (1-hit_rate)
    reads = misses * 3 + downloads  # cold manifest + block + metadata upper scenario
    cpu_ms = requests * 7  # deliberately includes cache hits; provisional
    d1_read_rows = misses * 50
    d1_write_rows = 60e6  # includes index write amplification; assumption
    r2_storage = max(0,500-10)*.015
    r2_a = math.ceil(max(0,2e6-1e6)/1e6)*4.5
    r2_b = math.ceil(max(0,reads-10e6)/1e6)*.36
    worker_requests = max(0,requests-10e6)/1e6*.30
    worker_cpu = max(0,cpu_ms-30e6)/1e6*.02
    d1 = max(0,d1_read_rows-25e9)/1e6*.001 + max(0,d1_write_rows-50e6)/1e6
    # Selected 5 GB D1 footprint falls inside included storage for this isolated model.
    components = {"workers_base":5,"worker_requests":worker_requests,"worker_cpu":worker_cpu,
                  "r2_storage":r2_storage,"r2_class_a":r2_a,"r2_class_b":r2_b,"d1":d1}
    return {"dau":dau,"cache_hit_rate":hit_rate,"monthly_requests":requests,
            "r2_reads":reads,"d1_rows_read":d1_read_rows,
            "components_usd":{k:round(v,2) for k,v in components.items()},
            "cloudflare_subtotal_usd":round(sum(components.values()),2),
            "planning_reserve_usd":50,
            "planning_total_usd":round(sum(components.values())+50,2)}


if __name__ == "__main__":
    print(json.dumps({
        "status":"Illustrative workload model; not measured production usage or authorised spend",
        "assumptions": {"searches_per_dau_day":8,"details_per_search":.5,"days":30,
                        "pack_requests_per_dau_month":.2,"cpu_ms_per_request":7,
                        "r2_stored_gb":500,"r2_class_a_per_month":2000000,
                        "r2_reads_per_uncached_request":3,"d1_stored_gb":5,
                        "d1_rows_per_uncached_request":50,"d1_writes_month":60000000,
                        "reserve":"$30 batch compute + $10 independent backup + $10 monitoring, placeholders not vendor quotes"},
        "exclusions":["initial full import compute", "taxes", "paid source licences", "dedicated search service",
                      "engineering", "other Astr usage consumes shared allowances", "request retries/abuse beyond model"],
        "sources":["https://developers.cloudflare.com/r2/pricing/",
                   "https://developers.cloudflare.com/workers/platform/pricing/",
                   "https://developers.cloudflare.com/d1/platform/pricing/"],
        "scenarios":[scenario(dau,hit) for dau in (1000,10000,100000) for hit in (.8,.2)]
    },indent=2))
