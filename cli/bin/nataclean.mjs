#!/usr/bin/env node

import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { Readable } from "node:stream";
import { pipeline } from "node:stream/promises";
import { fileURLToPath } from "node:url";

const REPO = "pandupradana2323/NataClean";
const LATEST_RELEASE_API = `https://api.github.com/repos/${REPO}/releases/latest`;
const BUNDLE_ID = "com.nataclean.app";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const pkg = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "package.json"), "utf8"));

function printHelp() {
  console.log(`NataClean CLI v${pkg.version} — Installer & Updater untuk macOS

Penggunaan:
  npx nataclean [opsi]

Opsi:
  --install, --update   Pasang atau perbarui NataClean ke versi terbaru (default)
  --check               Cek versi terpasang vs rilis terbaru di GitHub
  --force               Pasang ulang meskipun versi sudah terbaru
  --no-open             Jangan buka aplikasi setelah selesai dipasang
  --uninstall           Hapus NataClean.app dari Applications
  -v, --version         Tampilkan versi CLI
  -h, --help            Tampilkan bantuan ini

Repositori: https://github.com/${REPO}
`);
}

function parseArgs(argv) {
  const flags = {
    help: false,
    version: false,
    check: false,
    force: false,
    noOpen: false,
    uninstall: false
  };

  for (const arg of argv) {
    switch (arg) {
      case "-h":
      case "--help":
        flags.help = true;
        break;
      case "-v":
      case "--version":
        flags.version = true;
        break;
      case "--check":
        flags.check = true;
        break;
      case "--install":
      case "--update":
        break;
      case "--force":
        flags.force = true;
        break;
      case "--no-open":
        flags.noOpen = true;
        break;
      case "--uninstall":
        flags.uninstall = true;
        break;
      default:
        console.error(`Opsi tidak dikenal: ${arg}`);
        console.error("Jalankan 'npx nataclean --help' untuk melihat daftar opsi.");
        process.exit(1);
    }
  }

  return flags;
}

function ensureMacOS() {
  if (process.platform !== "darwin") {
    console.error("NataClean hanya tersedia untuk macOS (Apple Silicon & Intel, macOS 14+).");
    process.exit(1);
  }

  try {
    const productVersion = execFileSync("/usr/bin/sw_vers", ["-productVersion"], {
      encoding: "utf8"
    }).trim();
    const major = Number.parseInt(productVersion.split(".")[0] ?? "0", 10);
    if (Number.isFinite(major) && major > 0 && major < 14) {
      console.error(`NataClean membutuhkan macOS 14.0+ (terdeteksi macOS ${productVersion}).`);
      process.exit(1);
    }
  } catch {
    // Ignore sw_vers lookup failures on non-standard environments
  }
}

function getAppCandidates() {
  return [
    "/Applications/NataClean.app",
    path.join(os.homedir(), "Applications", "NataClean.app")
  ];
}

function findInstalledApp() {
  for (const appPath of getAppCandidates()) {
    if (fs.existsSync(appPath)) {
      const plistPath = path.join(appPath, "Contents", "Info.plist");
      let version = null;
      if (fs.existsSync(plistPath)) {
        try {
          version = execFileSync(
            "/usr/bin/plutil",
            ["-extract", "CFBundleShortVersionString", "raw", plistPath],
            { encoding: "utf8" }
          ).trim();
        } catch {
          version = null;
        }
      }
      return { appPath, version };
    }
  }
  return null;
}

function normalizeVersion(tagOrVersion) {
  return String(tagOrVersion ?? "").trim().replace(/^v/i, "");
}

function compareSemver(a, b) {
  const pa = normalizeVersion(a).split(".").map((n) => Number.parseInt(n, 10) || 0);
  const pb = normalizeVersion(b).split(".").map((n) => Number.parseInt(n, 10) || 0);
  const len = Math.max(pa.length, pb.length);
  for (let i = 0; i < len; i++) {
    const da = pa[i] ?? 0;
    const db = pb[i] ?? 0;
    if (da > db) return 1;
    if (da < db) return -1;
  }
  return 0;
}

function formatMB(bytes) {
  return `${(bytes / (1024 * 1024)).toFixed(2)} MB`;
}

async function fetchLatestRelease() {
  const response = await fetch(LATEST_RELEASE_API, {
    headers: {
      "Accept": "application/vnd.github+json",
      "User-Agent": `nataclean-cli/${pkg.version}`
    }
  });

  if (!response.ok) {
    throw new Error(`Gagal mengambil info rilis dari GitHub (HTTP ${response.status}).`);
  }

  const data = await response.json();
  const assets = Array.isArray(data.assets) ? data.assets : [];
  const dmgAsset =
    assets.find((a) => typeof a.name === "string" && /universal.*\.dmg$/i.test(a.name)) ??
    assets.find((a) => typeof a.name === "string" && /\.dmg$/i.test(a.name));

  if (!dmgAsset || !dmgAsset.browser_download_url) {
    throw new Error("Aset installer .dmg tidak ditemukan pada rilis GitHub terbaru.");
  }

  return {
    tagName: data.tag_name ?? "",
    version: normalizeVersion(data.tag_name ?? ""),
    releaseUrl: data.html_url ?? `https://github.com/${REPO}/releases/latest`,
    assetName: dmgAsset.name,
    assetSize: Number(dmgAsset.size) || 0,
    downloadUrl: dmgAsset.browser_download_url
  };
}

function quitRunningNataClean() {
  spawnSync("/usr/bin/osascript", ["-e", `tell application id "${BUNDLE_ID}" to quit`], {
    stdio: "ignore"
  });
  spawnSync("/bin/sleep", ["0.5"]);
  spawnSync("/usr/bin/pkill", ["-x", "NataClean"], { stdio: "ignore" });
  spawnSync("/bin/sleep", ["0.3"]);
}

function resolveInstallDestination() {
  const globalDir = "/Applications";
  try {
    fs.accessSync(globalDir, fs.constants.W_OK);
    return path.join(globalDir, "NataClean.app");
  } catch {
    const userApps = path.join(os.homedir(), "Applications");
    fs.mkdirSync(userApps, { recursive: true });
    return path.join(userApps, "NataClean.app");
  }
}

async function downloadFile(url, destPath) {
  const response = await fetch(url, {
    headers: {
      "User-Agent": `nataclean-cli/${pkg.version}`
    },
    redirect: "follow"
  });

  if (!response.ok || !response.body) {
    throw new Error(`Gagal mengunduh installer (HTTP ${response.status}).`);
  }

  const fileStream = fs.createWriteStream(destPath);
  await pipeline(Readable.fromWeb(response.body), fileStream);
}

export function validateAppBundle(bundlePath) {
  if (!fs.existsSync(bundlePath) || !fs.statSync(bundlePath).isDirectory()) {
    throw new Error(`Bundle aplikasi tidak valid: ${bundlePath}`);
  }

  const infoPlist = path.join(bundlePath, "Contents", "Info.plist");
  if (!fs.existsSync(infoPlist)) {
    throw new Error("Info.plist tidak ditemukan di dalam bundle hasil salinan.");
  }
  execFileSync("/usr/bin/plutil", ["-lint", infoPlist], { stdio: "pipe" });

  const executable = path.join(bundlePath, "Contents", "MacOS", "NataClean");
  if (!fs.existsSync(executable)) {
    throw new Error("Binary utama NataClean tidak ditemukan di dalam bundle hasil salinan.");
  }
  fs.accessSync(executable, fs.constants.X_OK);

  spawnSync("/usr/bin/xattr", ["-cr", bundlePath], { stdio: "ignore" });
  execFileSync("/usr/bin/codesign", ["--verify", "--deep", "--strict", bundlePath], { stdio: "pipe" });
}

export function installAppBundleAtomically({
  sourceApp,
  destApp,
  copyBundle = (src, dst) => {
    execFileSync("/usr/bin/ditto", [src, dst], { stdio: "inherit" });
  },
  validateBundle = validateAppBundle,
  quitApp = quitRunningNataClean,
  renamePath = (src, dst) => fs.renameSync(src, dst),
  removePath = (target) => fs.rmSync(target, { recursive: true, force: true })
}) {
  const destDir = path.dirname(destApp);
  fs.mkdirSync(destDir, { recursive: true });

  const suffix = `${process.pid}.${Date.now()}.${Math.random().toString(16).slice(2, 8)}`;
  const stagedApp = path.join(destDir, `.NataClean.app.staging.${suffix}`);
  const backupApp = path.join(destDir, `.NataClean.app.backup.${suffix}`);

  try {
    copyBundle(sourceApp, stagedApp);
  } catch (copyErr) {
    removePath(stagedApp);
    throw new Error(`Gagal menyalin versi baru ke lokasi sementara: ${copyErr.message}`);
  }

  try {
    validateBundle(stagedApp);
  } catch (valErr) {
    removePath(stagedApp);
    throw new Error(`Validasi bundle versi baru gagal: ${valErr.message}`);
  }

  quitApp();

  let hasBackup = false;
  let swapped = false;
  try {
    if (fs.existsSync(destApp)) {
      renamePath(destApp, backupApp);
      hasBackup = true;
    }
    renamePath(stagedApp, destApp);
    swapped = true;
  } catch (swapErr) {
    if (!swapped && hasBackup && !fs.existsSync(destApp) && fs.existsSync(backupApp)) {
      try {
        renamePath(backupApp, destApp);
      } catch (restoreErr) {
        throw new Error(
          `Gagal mengganti aplikasi (${swapErr.message}) dan gagal memulihkan cadangan (${restoreErr.message}).`
        );
      }
    }
    throw new Error(`Gagal mengganti aplikasi (${swapErr.message}). Versi sebelumnya dipulihkan.`);
  } finally {
    if (!swapped && hasBackup && !fs.existsSync(destApp) && fs.existsSync(backupApp)) {
      try {
        renamePath(backupApp, destApp);
      } catch {
        // Best-effort safety net
      }
    }
    removePath(stagedApp);
    if (swapped && hasBackup) {
      removePath(backupApp);
    }
  }
}

function runUninstall() {
  const candidates = getAppCandidates().filter((p) => fs.existsSync(p));
  if (candidates.length === 0) {
    console.log("NataClean.app tidak ditemukan di /Applications maupun ~/Applications.");
    return;
  }

  console.log("==> Menutup NataClean jika sedang berjalan...");
  quitRunningNataClean();

  for (const target of candidates) {
    console.log(`==> Menghapus ${target}...`);
    fs.rmSync(target, { recursive: true, force: true });
  }
  console.log("NataClean berhasil dihapus.");
}

async function main() {
  const flags = parseArgs(process.argv.slice(2));

  if (flags.help) {
    printHelp();
    return;
  }
  if (flags.version) {
    console.log(pkg.version);
    return;
  }

  ensureMacOS();

  if (flags.uninstall) {
    runUninstall();
    return;
  }

  const installed = findInstalledApp();
  console.log("==> Memeriksa rilis NataClean terbaru di GitHub...");
  const latest = await fetchLatestRelease();

  if (flags.check) {
    console.log(`Terpasang : ${installed ? `v${installed.version ?? "tidak diketahui"} (${installed.appPath})` : "Belum terpasang"}`);
    console.log(`Terbaru   : v${latest.version} (${latest.assetName}, ${formatMB(latest.assetSize)})`);
    console.log(`Release   : ${latest.releaseUrl}`);
    if (installed?.version && compareSemver(installed.version, latest.version) >= 0) {
      console.log("Status    : Sudah versi terbaru.");
    } else {
      console.log("Status    : Update tersedia — jalankan 'npx nataclean' untuk memasang.");
    }
    return;
  }

  if (!flags.force && installed?.version && compareSemver(installed.version, latest.version) >= 0) {
    console.log(`NataClean sudah versi terbaru (v${installed.version}) di ${installed.appPath}.`);
    console.log("Gunakan 'npx nataclean --force' jika ingin memasang ulang.");
    if (!flags.noOpen) {
      spawnSync("/usr/bin/open", [installed.appPath], { stdio: "ignore" });
    }
    return;
  }

  const tempDir = fs.mkdtempSync(path.join(os.tmpdir(), "nataclean-cli-"));
  const dmgPath = path.join(tempDir, latest.assetName);
  const mountPoint = path.join(tempDir, "mnt");
  let mounted = false;

  try {
    fs.mkdirSync(mountPoint, { recursive: true });
    console.log(`==> Mengunduh ${latest.assetName} (${formatMB(latest.assetSize)})...`);
    await downloadFile(latest.downloadUrl, dmgPath);

    console.log("==> Membuka image DMG...");
    execFileSync(
      "/usr/bin/hdiutil",
      ["attach", dmgPath, "-nobrowse", "-readonly", "-mountpoint", mountPoint],
      { stdio: "ignore" }
    );
    mounted = true;

    const sourceApp = path.join(mountPoint, "NataClean.app");
    if (!fs.existsSync(sourceApp)) {
      throw new Error("NataClean.app tidak ditemukan di dalam file DMG.");
    }

    const destApp = resolveInstallDestination();
    console.log(`==> Menyiapkan & memvalidasi pembaruan di ${path.dirname(destApp)}...`);
    installAppBundleAtomically({
      sourceApp,
      destApp,
      quitApp: () => {
        console.log("==> Menutup instance NataClean yang sedang berjalan...");
        quitRunningNataClean();
      }
    });

    console.log(`\nBerhasil! NataClean v${latest.version} terpasang di ${destApp}.`);
    if (!flags.noOpen) {
      console.log("==> Membuka NataClean...");
      spawnSync("/usr/bin/open", [destApp], { stdio: "ignore" });
    }
  } finally {
    if (mounted) {
      spawnSync("/usr/bin/hdiutil", ["detach", mountPoint, "-quiet"], { stdio: "ignore" });
    }
    fs.rmSync(tempDir, { recursive: true, force: true });
  }
}

function isExecutedDirectly() {
  try {
    if (!process.argv[1]) return false;
    return fs.realpathSync(process.argv[1]) === fs.realpathSync(fileURLToPath(import.meta.url));
  } catch {
    return false;
  }
}

if (isExecutedDirectly()) {
  main().catch((err) => {
    console.error(`Error: ${err instanceof Error ? err.message : String(err)}`);
    process.exit(1);
  });
}
