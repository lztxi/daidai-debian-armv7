#!/usr/bin/env node
/**
 * impers 32 位 ARM (armv7l) 兼容性补丁 —— 幂等，可重复执行
 *
 * 问题：impers@0.1.2 的 curl_multi_info_read 按 64 位布局解析 CURLMsg 结构体，
 *       在 32 位 ARM 上取到错误的 easy_handle 地址，导致异步请求永远不 resolve。
 *       32 位真实布局：msg(0) + easy_handle(4) + data(8) = 12 字节
 *
 * 用法（青龙面板 / 终端均可）：
 *   node /ql/data/scripts/impers_armv7_patch.js
 */

const fs = require("fs");
const path = require("path");

const PSYDUCK = (process.argv[2] || "/ql/data/scripts/qitoqito_psyduck").replace(/[\\/]+$/, "");
const MARK = "armv7 fix";

// ---------- 1. 定位 impers 的 libcurl.js ----------
function findTargets() {
  const found = [];
  const roots = [
    path.join(PSYDUCK, "node_modules", ".pnpm"),
    path.join(PSYDUCK, "node_modules"),
  ];
  for (const root of roots) {
    if (!fs.existsSync(root)) continue;
    walk(root, found, 0);
  }
  return [...new Set(found)].filter(
    (f) => f.includes("impers") && f.endsWith(path.join("dist", "ffi", "libcurl.js"))
  );
}

function walk(dir, out, depth) {
  if (depth > 6) return;
  let entries = [];
  try {
    entries = fs.readdirSync(dir, { withFileTypes: true });
  } catch {
    return;
  }
  for (const e of entries) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) {
      walk(p, out, depth + 1);
    } else if (e.name === "libcurl.js") {
      out.push(p);
    }
  }
}

// ---------- 2. 补丁内容 ----------
const OLD_STRUCT = `const CURLMsg = koffi.struct(\`CURLMsg_\${koffiTypeSuffix}\`, {
    msg: "int",
    _pad: "int", // 4 bytes padding for 64-bit alignment
    easy_handle: "void *", // 8 bytes
    data: "void *", // Union as void* for proper 64-bit alignment (result is in low 4 bytes)
});`;

const NEW_STRUCT = `// [armv7 fix] CURLMsg layout differs between 32-bit and 64-bit:
//   32-bit: int msg(0) + void* easy_handle(4) + union data(8)   = 12 bytes
//   64-bit: int msg(0) + pad(4) + void* easy_handle(8) + union data(16) = 24 bytes
const IS_32BIT_PTR = process.arch === "arm" || process.arch === "ia32";
const CURLMsg = koffi.struct(\`CURLMsg_\${koffiTypeSuffix}\`, IS_32BIT_PTR
    ? { msg: "int", easy_handle: "void *", data: "void *" }
    : { msg: "int", _pad: "int", easy_handle: "void *", data: "void *" });`;

const OLD_RESULT = `    const result = buffer.readInt32LE(16); // Result is at offset 16 (first 4 bytes of union)`;
const NEW_RESULT = `    // [armv7 fix] union data offset: 8 on 32-bit, 16 on 64-bit
    const result = buffer.readInt32LE(IS_32BIT_PTR ? 8 : 16);`;

// ---------- 3. 执行 ----------
console.log("架构:", process.arch, "| 32 位指针:", process.arch === "arm" || process.arch === "ia32");

const targets = findTargets();
if (targets.length === 0) {
  console.log("❌ 未找到 impers 的 libcurl.js，请先确保 psyduck 已安装依赖");
  process.exit(1);
}

let patched = 0;
let skipped = 0;
let failed = 0;

for (const file of targets) {
  let src;
  try {
    src = fs.readFileSync(file, "utf8");
  } catch (e) {
    console.log("❌ 读取失败:", file, e.message);
    failed++;
    continue;
  }

  if (src.includes(MARK)) {
    console.log("✔ 已打过补丁，跳过:", file);
    skipped++;
    continue;
  }

  if (!src.includes(OLD_STRUCT) || !src.includes(OLD_RESULT)) {
    console.log("⚠ 结构不匹配（impers 版本可能已变化），跳过:", file);
    failed++;
    continue;
  }

  const bak = file + ".bak";
  if (!fs.existsSync(bak)) {
    fs.writeFileSync(bak, src);
  }
  fs.writeFileSync(
    file,
    src.replace(OLD_STRUCT, NEW_STRUCT).replace(OLD_RESULT, NEW_RESULT)
  );
  console.log("✅ 补丁已应用:", file);
  console.log("   原文件备份:", bak);
  patched++;
}

console.log(
  `完成：新增补丁 ${patched} 个，已存在 ${skipped} 个，异常 ${failed} 个`
);
process.exit(failed > 0 && patched === 0 && skipped === 0 ? 1 : 0);
