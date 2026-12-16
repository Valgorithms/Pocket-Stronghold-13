/**
 * Storey maps: the authored Fortress maps stay in z-levels; this builds the one-level storey map
 * of each with byond-devtools' `storeys` converter (profile ps13): cave levels fold into rock
 * storeys, sky levels into storeys over the surface, and only the surface level is kept.
 *
 * byond-devtools (github.com/Civ13/byond-devtools, AGPL-3.0) is fetched at the commit
 * dependencies.sh pins, into tools/build/.cache; it is not vendored. The map is written only by
 * the devtools' own edit/resize commands, on a copy next to the authored map.
 */
import fs from 'fs';
import os from 'os';
import path from 'path';
import { spawnSync } from 'child_process';
import Juke from '../juke/index.js';
import { getDmBinDir } from './byond.js';

/** Authored map -> storey map, and the map config that names its levels. */
export const STOREY_MAPS = [
  { config: '_maps/df.json', map: '_maps/map_files/Fortress/Fortress.dmm', out: '_maps/map_files/Fortress/Fortress.storeys.dmm' },
  { config: '_maps/df_small.json', map: '_maps/map_files/Fortress/Fortress_small.dmm', out: '_maps/map_files/Fortress/Fortress_small.storeys.dmm' },
];

const DEVTOOLS_REPO = 'https://github.com/Civ13/byond-devtools.git';

const pinnedVersion = () => {
  if (process.env.BYOND_DEVTOOLS_VERSION) {
    return process.env.BYOND_DEVTOOLS_VERSION;
  }
  const match = fs.readFileSync('dependencies.sh', 'utf-8').match(/BYOND_DEVTOOLS_VERSION=(\w+)/);
  if (!match) {
    Juke.logger.error('dependencies.sh does not pin BYOND_DEVTOOLS_VERSION');
    throw new Juke.ExitCode(1);
  }
  return match[1];
};

const run = (command, args, options = {}) => {
  const result = spawnSync(command, args, { encoding: 'utf-8', maxBuffer: 256 * 1024 * 1024, ...options });
  if (result.error || result.status !== 0) {
    Juke.logger.error(`${command} ${args.join(' ')} failed: ${result.error || ''}${result.stderr || ''}${result.stdout?.slice(-2000) || ''}`);
    throw new Juke.ExitCode(1);
  }
  return result.stdout;
};

/** The pinned byond-devtools checkout, fetched once. */
const devtools = () => {
  const version = pinnedVersion();
  const dir = path.resolve('tools/build/.cache', `byond-devtools-${version}`);
  if (fs.existsSync(path.join(dir, 'src', 'cli.js'))) {
    return dir;
  }
  Juke.logger.info(`Fetching byond-devtools ${version}`);
  const tmp = `${dir}.tmp`;
  fs.rmSync(tmp, { recursive: true, force: true });
  fs.mkdirSync(tmp, { recursive: true });
  run('git', ['init', '-q'], { cwd: tmp });
  run('git', ['fetch', '-q', '--depth', '1', DEVTOOLS_REPO, version], { cwd: tmp });
  run('git', ['-c', 'advice.detachedHead=false', 'checkout', '-q', 'FETCH_HEAD'], { cwd: tmp });
  fs.renameSync(tmp, dir);
  return dir;
};

/** Level number of the map config's surface (the level with "Surface": true). */
const surfaceOf = (config) => {
  const traits = JSON.parse(fs.readFileSync(config, 'utf-8')).traits || [];
  const index = traits.findIndex((level) => level.Surface);
  if (index < 0) {
    Juke.logger.error(`${config} names no surface level`);
    throw new Juke.ExitCode(1);
  }
  return index + 1;
};

const cli = (dir, args) => JSON.parse(run(process.execPath, [path.join(dir, 'src', 'cli.js'), ...args]));

export const buildStoreyMaps = async () => {
  const dir = devtools();
  const byond = await getDmBinDir();
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'ps13-storeys-'));
  try {
    for (const { config, map, out } of STOREY_MAPS) {
      const surface = surfaceOf(config);
      fs.rmSync(out, { force: true });
      fs.copyFileSync(map, out);
      const patch = path.join(tmp, `${path.basename(out)}.json`);
      const common = ['--root', '.', '--map', out];
      const plan = cli(dir, ['storeys', ...common, '--dme', 'tgstation.dme', '--byond', byond, '--surface', String(surface), '--profile', 'ps13', '--out', patch]).data;
      if (plan.unresolvedCount) {
        Juke.logger.error(`${map}: types the converter could not read: ${plan.unresolved.join(', ')}`);
        throw new Juke.ExitCode(1);
      }
      if (plan.edits) {
        cli(dir, ['edit', ...common, '--patch', patch, '--apply']);
      }
      const resize = ['--max-z', String(plan.resize.maxZ)];
      if (plan.resize.offsetZ) {
        resize.push('--offset-z', String(plan.resize.offsetZ));
      }
      cli(dir, ['resize', ...common, ...resize, '--apply']);
      // Every type and var the storey map names must exist in the code.
      const lint = cli(dir, ['lint', ...common, '--dme', 'tgstation.dme', '--byond', byond]).data;
      if (lint.problems.length || lint.parserDiagnostics.length) {
        Juke.logger.error(`${out}: ${JSON.stringify([...lint.problems, ...lint.parserDiagnostics].slice(0, 20))}`);
        throw new Juke.ExitCode(1);
      }
      Juke.logger.info(`${out}: surface ${surface}, ${plan.rockStoreys} rock storeys, ${plan.storeys} storeys over it, `
        + `${plan.edits} tiles with pieces, ${plan.leftBehindCount} things left behind, ${plan.unsupportedCount} unsupported`);
    }
  }
  catch (err) {
    for (const { out } of STOREY_MAPS) {
      fs.rmSync(out, { force: true });
    }
    throw err;
  }
  finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
};
