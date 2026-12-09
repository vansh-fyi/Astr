import legacyIndex from './legacy-unversioned/index.bin';
import legacyCrc from './legacy-unversioned/crc.bin';
import legacyMeta from './legacy-unversioned/release.json' with { type: 'json' };

export function buildBundledReleases(loadRelease) {
    return { [legacyMeta.id]: loadRelease(legacyMeta, legacyIndex, legacyCrc) };
}
