// Run the compiled Dart numerical probe on V8 with a checksum-verified kernel.
const fs = require('node:fs');
const vm = require('node:vm');
const crypto = require('node:crypto');
if (process.argv.length !== 5) {
  throw new Error('Usage: node run_web_probe.cjs COMPILED_JS KERNEL REFERENCE_JSON');
}
const [, , compiled, kernel, reference] = process.argv;
const bytes = fs.readFileSync(kernel);
const referenceJson = fs.readFileSync(reference, 'utf8');
const expected = JSON.parse(referenceJson).kernel;
if (bytes.length !== expected.bytes || crypto.createHash('sha256').update(bytes).digest('hex') !== expected.sha256) {
  throw new Error('Kernel differs from pinned reference');
}
globalThis.self = globalThis;
globalThis.kernelBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
globalThis.referenceJson = referenceJson;
globalThis.report = message => console.log(message);
vm.runInThisContext(fs.readFileSync(compiled, 'utf8'), { filename: compiled });
