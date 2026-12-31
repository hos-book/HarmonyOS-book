// Validate and package a read-only checkout of qingye-plugin-reader.
const fs = require('node:fs');
const path = require('node:path');
const childProcess = require('node:child_process');

function argument(name) {
  const index = process.argv.indexOf(name);
  return index >= 0 ? process.argv[index + 1] : '';
}

const source = path.resolve(argument('--source'));
const output = path.resolve(argument('--output') || path.join(process.cwd(), 'artifacts/plugins/qingye-reader.qyplugin'));
if (!source || !fs.existsSync(path.join(source, 'manifest.json'))) {
  throw new Error('Usage: node scripts/sync-qingye-plugin.cjs --source <qingye-plugin-reader-checkout> [--output <qyplugin>]');
}
const manifest = JSON.parse(fs.readFileSync(path.join(source, 'manifest.json'), 'utf8'));
if (manifest.format !== 'qyplugin') throw new Error('manifest.format must be qyplugin');
const git = childProcess.spawnSync('git', ['-C', source, 'rev-parse', 'HEAD'], { encoding: 'utf8' });
const commit = git.status === 0 ? git.stdout.trim() : '';
const metadataPath = path.join(process.cwd(), 'third_party/qingye-plugin/upstream.json');
const metadata = JSON.parse(fs.readFileSync(metadataPath, 'utf8'));
metadata.pluginId = manifest.id;
metadata.upstreamVersion = manifest.version || '';
if (commit) metadata.commit = commit;
metadata.syncedAt = new Date().toISOString();
fs.writeFileSync(metadataPath, JSON.stringify(metadata, null, 2) + '\n');
const python = process.env.PYTHON || 'python';
const result = childProcess.spawnSync(python, [
  path.join(process.cwd(), 'scripts/package-qingye-plugin.py'), '--source', source, '--output', output,
], { stdio: 'inherit' });
if (result.status !== 0) process.exit(result.status || 1);
