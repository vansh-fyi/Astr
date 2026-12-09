import { readFileSync } from 'node:fs';
import { defineConfig } from 'vitest/config';

export default defineConfig({
    plugins: [{
        name: 'worker-data-rule',
        enforce: 'pre',
        load(id) {
            if (!id.endsWith('.bin')) return null;
            const bytes = Array.from(readFileSync(id));
            return `export default Uint8Array.from(${JSON.stringify(bytes)}).buffer;`;
        },
    }],
});
