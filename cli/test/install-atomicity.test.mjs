import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { installAppBundleAtomically } from "../bin/nataclean.mjs";

function makeFakeApp(rootDir, name, versionText) {
  const appPath = path.join(rootDir, name);
  const macosDir = path.join(appPath, "Contents", "MacOS");
  fs.mkdirSync(macosDir, { recursive: true });
  fs.writeFileSync(path.join(appPath, "Contents", "Info.plist"), versionText);
  const binPath = path.join(macosDir, "NataClean");
  fs.writeFileSync(binPath, `#!/bin/sh\necho "${versionText}"\n`, { mode: 0o755 });
  return appPath;
}

test("installAppBundleAtomically swaps new version cleanly and cleans staging/backup", () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "nataclean-cli-test-"));
  try {
    const appsDir = path.join(tmp, "Applications");
    const dmgDir = path.join(tmp, "dmg");
    fs.mkdirSync(appsDir, { recursive: true });
    fs.mkdirSync(dmgDir, { recursive: true });

    const destApp = makeFakeApp(appsDir, "NataClean.app", "old-3.1.0");
    const sourceApp = makeFakeApp(dmgDir, "NataClean.app", "new-3.1.1");

    let quitCount = 0;
    installAppBundleAtomically({
      sourceApp,
      destApp,
      copyBundle: (src, dst) => fs.cpSync(src, dst, { recursive: true }),
      validateBundle: (bundle) => {
        assert.equal(fs.existsSync(path.join(bundle, "Contents", "MacOS", "NataClean")), true);
      },
      quitApp: () => {
        quitCount += 1;
      }
    });

    assert.equal(quitCount, 1);
    const installedPlist = fs.readFileSync(path.join(destApp, "Contents", "Info.plist"), "utf8");
    assert.equal(installedPlist, "new-3.1.1");
    assert.deepEqual(fs.readdirSync(appsDir), ["NataClean.app"]);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});

test("installAppBundleAtomically preserves old version if copy fails", () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "nataclean-cli-test-"));
  try {
    const appsDir = path.join(tmp, "Applications");
    const dmgDir = path.join(tmp, "dmg");
    fs.mkdirSync(appsDir, { recursive: true });
    fs.mkdirSync(dmgDir, { recursive: true });

    const destApp = makeFakeApp(appsDir, "NataClean.app", "old-3.1.0");
    const sourceApp = makeFakeApp(dmgDir, "NataClean.app", "new-3.1.1");

    assert.throws(
      () =>
        installAppBundleAtomically({
          sourceApp,
          destApp,
          copyBundle: (_src, dst) => {
            fs.mkdirSync(dst, { recursive: true });
            throw new Error("Simulated disk full");
          },
          validateBundle: () => {
            assert.fail("validateBundle should not run after copy failure");
          },
          quitApp: () => {
            assert.fail("quitApp should not run after copy failure");
          }
        }),
      /Simulated disk full/
    );

    const installedPlist = fs.readFileSync(path.join(destApp, "Contents", "Info.plist"), "utf8");
    assert.equal(installedPlist, "old-3.1.0");
    assert.deepEqual(fs.readdirSync(appsDir), ["NataClean.app"]);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});

test("installAppBundleAtomically preserves old version if validation fails", () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "nataclean-cli-test-"));
  try {
    const appsDir = path.join(tmp, "Applications");
    const dmgDir = path.join(tmp, "dmg");
    fs.mkdirSync(appsDir, { recursive: true });
    fs.mkdirSync(dmgDir, { recursive: true });

    const destApp = makeFakeApp(appsDir, "NataClean.app", "old-3.1.0");
    const sourceApp = makeFakeApp(dmgDir, "NataClean.app", "corrupt-3.1.1");

    assert.throws(
      () =>
        installAppBundleAtomically({
          sourceApp,
          destApp,
          copyBundle: (src, dst) => fs.cpSync(src, dst, { recursive: true }),
          validateBundle: () => {
            throw new Error("Simulated invalid signature");
          },
          quitApp: () => {
            assert.fail("quitApp should not run after validation failure");
          }
        }),
      /Simulated invalid signature/
    );

    const installedPlist = fs.readFileSync(path.join(destApp, "Contents", "Info.plist"), "utf8");
    assert.equal(installedPlist, "old-3.1.0");
    assert.deepEqual(fs.readdirSync(appsDir), ["NataClean.app"]);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});

test("installAppBundleAtomically restores old version if replacing active app fails", () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "nataclean-cli-test-"));
  try {
    const appsDir = path.join(tmp, "Applications");
    const dmgDir = path.join(tmp, "dmg");
    fs.mkdirSync(appsDir, { recursive: true });
    fs.mkdirSync(dmgDir, { recursive: true });

    const destApp = makeFakeApp(appsDir, "NataClean.app", "old-3.1.0");
    const sourceApp = makeFakeApp(dmgDir, "NataClean.app", "new-3.1.1");

    let renameCall = 0;
    assert.throws(
      () =>
        installAppBundleAtomically({
          sourceApp,
          destApp,
          copyBundle: (src, dst) => fs.cpSync(src, dst, { recursive: true }),
          validateBundle: () => {},
          quitApp: () => {},
          renamePath: (src, dst) => {
            renameCall += 1;
            if (renameCall === 2) {
              throw new Error("Simulated swap EPERM");
            }
            fs.renameSync(src, dst);
          }
        }),
      /Versi sebelumnya dipulihkan/
    );

    const installedPlist = fs.readFileSync(path.join(destApp, "Contents", "Info.plist"), "utf8");
    assert.equal(installedPlist, "old-3.1.0");
    assert.deepEqual(fs.readdirSync(appsDir), ["NataClean.app"]);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});
