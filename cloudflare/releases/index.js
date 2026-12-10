import legacyIndex from './legacy-unversioned/index.bin';
import legacyCrc from './legacy-unversioned/crc.bin';
import legacyMeta from './legacy-unversioned/release.json' with { type: 'json' };
import zr20261210Legacy1Index from './zr-20261210-legacy-1/index.bin';
import zr20261210Legacy1Crc from './zr-20261210-legacy-1/crc.bin';
import zr20261210Legacy1Meta from './zr-20261210-legacy-1/release.json' with { type: 'json' };

export function buildBundledReleases(loadRelease) {
    return {
        [legacyMeta.id]: loadRelease(legacyMeta, legacyIndex, legacyCrc),
        [zr20261210Legacy1Meta.id]: loadRelease(zr20261210Legacy1Meta, zr20261210Legacy1Index, zr20261210Legacy1Crc),
    };
}
