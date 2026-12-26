#!/usr/bin/env python3
"""Статические контракты v41: Terminus/lara-f2 (ANE F2) для iOS 27.0–27.2.1,
подписанные профили (кэш + встроенные), три функции (VFS-шрифт, док >4, сетка)
и сохранённые исправления v37–v40. Не заменяет Xcode."""
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parents[1]
src = root / "TendiesMaker"
errors = []


def check(name, condition, detail=""):
    if not condition:
        errors.append(f"{name}: {detail}")


def block(text, key, indent):
    """Строки YAML-блока key: на заданном отступе до следующего ключа <= indent."""
    lines = text.splitlines()
    for index, line in enumerate(lines):
        stripped = line.strip()
        if stripped in (key + ":", f'"{key}":', f"'{key}':") and len(line) - len(line.lstrip()) == indent:
            result = []
            for following in lines[index + 1:]:
                if following.strip() and len(following) - len(following.lstrip()) <= indent:
                    break
                result.append(following)
            return "\n".join(result)
    return ""


project_path = root / "project.yml"
check("root project.yml", project_path.is_file())
check("no nested project.yml", not (src / "project.yml").exists())
project = project_path.read_text(encoding="utf-8")

# 1. dependencies: только допустимые XcodeGen 2.49.1 ключи, без path/copyFiles.
dependency_entries = []
in_dependencies = False
for line in project.splitlines():
    if re.match(r"^    dependencies:\s*$", line):
        in_dependencies = True
        continue
    if in_dependencies:
        if line.strip() and len(line) - len(line.lstrip()) <= 4:
            in_dependencies = False
            continue
        match = re.match(r"^\s+-\s+(.*)$", line)
        if match:
            dependency_entries.append(match.group(1).strip())
check("dependencies present", len(dependency_entries) >= 7, repr(dependency_entries))
for entry in dependency_entries:
    check(
        "valid dependency key",
        bool(re.match(r"^(target|framework|carthage|sdk|package|bundle):\s*\S+", entry)),
        entry,
    )
    check(
        "no path/copyFiles/embed/codeSign in dependency",
        not re.search(r"\b(path|copyFiles|embed|codeSign)\s*:", entry),
        entry,
    )
check("IOKit framework linked", any(e == "sdk: IOKit.framework" for e in dependency_entries), repr(dependency_entries))
check("libcompression linked", any(e == "sdk: libcompression.tbd" for e in dependency_entries), repr(dependency_entries))
check("no copyFiles anywhere in spec", "copyFiles" not in project)

# 2. Линковка dylib только для iphoneos; симулятор ничего не линкует.
device_ldflags = block(project, "OTHER_LDFLAGS[sdk=iphoneos*]", 8)
simulator_ldflags = block(project, "OTHER_LDFLAGS[sdk=iphonesimulator*]", 8)
check("device-only -lxpf", "-lxpf" in device_ldflags, device_ldflags)
check("device-only -lgrabkernel2", "-lgrabkernel2" in device_ldflags, device_ldflags)
check("simulator ldflags without Lara", "-lxpf" not in simulator_ldflags and "-lgrabkernel2" not in simulator_ldflags, simulator_ldflags)
check("no unconditional OTHER_LDFLAGS", not re.search(r"^        OTHER_LDFLAGS:\s*$", project, re.M))
library_paths = block(project, "LIBRARY_SEARCH_PATHS", 8)
check("library search path", "$(PROJECT_DIR)/TendiesMaker/lib" in library_paths)
header_paths = block(project, "HEADER_SEARCH_PATHS", 8)
for required in ["TendiesMaker/headers", "TendiesMaker/kexploit", "TendiesMaker/kexploit/pe", "TendiesMaker/kexploit/TaskRop", "TendiesMaker/lib/choma"]:
    check(f"header path {required}", required in header_paths)

# 3. Исключения источников: референс, dylib, документация, HWX и служебные файлы.
excludes = block(project, "excludes", 8)
for pattern in ["Resources/**", "lib/**", "LaraReference/**", "**/*.hwx", "**/*.md", "FUNCTIONS-v34.md", "project.yml", ".gitignore", "TendiesMaker-Bridging-Header.h", "TendiesMaker.entitlements"]:
    check(f"exclude {pattern}", pattern in excludes)

# 4. Ресурсы Terminus: шаблоны HWX и каталог подписанных профилей как folder.
for resource_line in [
    "- path: TendiesMaker/Resources/OffsetsProfiles",
    "- path: TendiesMaker/kexploit/f2leak_tpl.hwx",
    "- path: TendiesMaker/kexploit/leak23.hwx",
]:
    check(f"resource {resource_line}", resource_line in project)
check("OffsetsProfiles is folder resource", re.search(r"- path: TendiesMaker/Resources/OffsetsProfiles\s*\n\s+type: folder\s*\n\s+buildPhase: resources", project) is not None)
for hwx in ["f2leak_tpl.hwx", "leak23.hwx"]:
    p = src / "kexploit" / hwx
    check(f"HWX template {hwx}", p.is_file() and p.stat().st_size >= 0x4800, f"size={p.stat().st_size if p.is_file() else 'missing'}")

# 5. Все kexploit/*.m исключены из компиляции симулятора; darksword удалён.
kexploit_sources = sorted((src / "kexploit").rglob("*.m"))
check("kexploit sources found", len(kexploit_sources) >= 20, f"count={len(kexploit_sources)}")
for removed in ["darksword.m", "darksword.h"]:
    check(f"removed {removed}", not (src / "kexploit" / removed).exists())
for required in ["krw_bridge.m", "libkrw.m", "offsets_profile.m", "rctest.m", "pe/sbx.m", "pe/vfs.m", "pe/rc.m", "TaskRop/RemoteCall.m", "TaskRop/exc.m"]:
    check(f"lara-f2 source {required}", (src / "kexploit" / required).is_file())
excluded_setting = block(project, "EXCLUDED_SOURCE_FILE_NAMES[sdk=iphonesimulator*]", 8)
for source in kexploit_sources:
    check(f"simulator excludes {source.name}", not excluded_setting or source.name in excluded_setting)

# 6. Device-only встраивание и подпись dylib выполняются post-build скриптом.
post_build = block(project, "postBuildScripts", 4)
check("postBuildScripts present", bool(post_build))
check("embed script device-only", 'if [ "${PLATFORM_NAME:-}" != "iphoneos" ]' in post_build)
for lib in ["libxpf.dylib", "libgrabkernel2.dylib"]:
    check(f"embed {lib}", lib in post_build and (src / "lib" / lib).is_file())

# 7. Заголовки и мост: kexploit скрыт от симулятора, pflara_*/pfterm_* имеют stub.
bridging = (src / "TendiesMaker-Bridging-Header.h").read_text(encoding="utf-8")
guard = bridging.find("#if !TARGET_OS_SIMULATOR")
check("bridging simulator guard", guard >= 0 and bridging.find('#import "krw_bridge.h"') > guard)
check("bridging imports profile header", guard >= 0 and bridging.find('#import "offsets_profile.h"') > guard)
check("bridging guard closed", bridging.find("#endif", guard) > guard)
check("bridging exposes LaraBridge", '#import "Utils/LaraBridge.h"' in bridging)
check("bridging exposes VarCleanBridge", '#import "Utils/LaraVarCleanBridge.h"' in bridging)
check("bridging has no darksword", "darksword" not in bridging.lower())

lara_bridge = (src / "Utils/LaraBridge.m").read_text(encoding="utf-8")
sim_branch = lara_bridge.find("#if TARGET_OS_SIMULATOR")
device_branch = lara_bridge.find("#else", sim_branch)
check("LaraBridge simulator/device branches", 0 <= sim_branch < device_branch and lara_bridge.rstrip().endswith("#endif"))
sim_code = lara_bridge[sim_branch:device_branch]
device_code = lara_bridge[device_branch:]
for symbol in [
    "long pflara_device_supported(void)",
    "NSDictionary *_Nullable pflara_status(void)",
    "BOOL pflara_prepare(BOOL allowUnsafe)",
    "BOOL pflara_run_exploit(void)",
    "NSDictionary *_Nullable pflara_step(BOOL sbx, BOOL vfs)",
    "void pflara_shutdown(void)",
    "NSData *_Nullable pfterm_read_vfs_file(NSString *path)",
    "BOOL pfterm_overwrite_file(NSString *target, NSString *source)",
    "BOOL pfterm_set_dock_icons(NSInteger count)",
    "BOOL pfterm_set_home_grid(NSInteger cols, NSInteger rows)",
    "NSString *_Nullable pfterm_last_error(void)",
    "void pfterm_rc_shutdown(void)",
]:
    check(f"simulator stub {symbol}", symbol in sim_code)

# 8. Device-ветка моста реально вызывает ANE/lara-f2, VFS и RemoteCall.
for needle in [
    '#import "krw_bridge.h"',
    '#import "offsets_profile.h"',
    '#import "pe/sbx.h"',
    '#import "pe/vfs.h"',
    '#import "pe/rc.h"',
    "lara_profile_supported(machine.UTF8String, build.UTF8String)",
    "offsets_init();",
    "init_offsets();",
    "ds_run()",
    "ds_fini()",
    "ds_get_our_proc()",
    "sbx_escape(",
    "vfs_init()",
    "vfs_filesize(",
    "vfs_read(",
    "vfs_overwritefile(",
    '[[RemoteCall alloc] initWithProcess:@"SpringBoard" useMigFilterBypass:NO]',
    "[RemoteCall lastInitError]",
    "[rc destroyRemoteCall]",
    "set_dock_icon_count(rc, (int)count)",
    "patch_homescreen_grid(rc, (int)cols, (int)rows)",
]:
    check(f"device bridge uses {needle}", needle in device_code)
check("IOS 27 upper bound 27.2.1", "majorTarget = 27" in device_code and "minor == 2 && patch > 1" in device_code)
check("prepare requires explicit allowUnsafe", "if (!allowUnsafe)" in device_code)
check("font backup size guard", "size > 96 * 1024 * 1024" in device_code and "read != size" in device_code)
check("overwrite checks return code", "int r = vfs_overwritefile(target.UTF8String, source.UTF8String);" in device_code and "if (r != 0)" in device_code)
check("dock clamps 4..50", "if (count < 4) count = 4;" in device_code and "if (count > 50) count = 50;" in device_code)
check("grid clamps columns/rows", "if (cols < 2) cols = 2;" in device_code and "if (cols > 8) cols = 8;" in device_code and "if (rows < 3) rows = 3;" in device_code and "if (rows > 12) rows = 12;" in device_code)

# 9. Подписанные профили: встроенный fallback в offsets_profile.m, порядок кэш -> bundle.
offsets_profile = (src / "kexploit" / "offsets_profile.m").read_text(encoding="utf-8")
check("bundled profile lookup", "static NSData *lara_profile_bundled_data(const char *machine, const char *build)" in offsets_profile)
check("bundled profile dir", '@"OffsetsProfiles"' in offsets_profile and '"%s-%s.signed.json"' in offsets_profile)
check("bundled profile verified by Ed25519 path", offsets_profile.count("lara_profile_verify_signed_bytes((const uint8_t *)bundled.bytes") >= 2)
init_pos = offsets_profile.find("bool lara_profile_init(const char *machine, const char *build)")
init_body = offsets_profile[init_pos:]
check("init tries cached first", init_body.find("lara_profile_load_cached_signed") < init_body.find("lara_profile_bundled_data"))
check("init reports bundled source", '"bundled-signed"' in init_body)
check("init fails closed", '"no valid cached or bundled profile"' in init_body)
supported_pos = offsets_profile.find("bool lara_profile_supported(const char *machine, const char *build)")
supported_body = offsets_profile[supported_pos:init_pos]
check("supported checks cached then bundled", supported_body.find("lara_profile_load_cached_signed") < supported_body.find("lara_profile_bundled_data") and "lara_profile_verify_signed_bytes" in supported_body)

profiles_dir = src / "Resources" / "OffsetsProfiles"
profile_files = sorted(profiles_dir.glob("*.signed.json")) if profiles_dir.is_dir() else []
check("bundled signed profiles present", len(profile_files) >= 40, f"count={len(profile_files)}")
import json
for pf in profile_files:
    check(f"profile name matches machine/build {pf.name}", re.match(r"^[A-Za-z0-9,]+-[A-Za-z0-9]+\.signed\.json$", pf.name) is not None, pf.name)
    try:
        obj = json.loads(pf.read_text(encoding="utf-8"))
    except Exception as exc:
        errors.append(f"profile JSON {pf.name}: {exc}")
        continue
    machine, build = pf.name[:-len(".signed.json")].split("-", 1)
    check(f"profile identity {pf.name}", obj.get("machine") == machine and obj.get("build") == build and bool(obj.get("signature_ed25519")) and bool(obj.get("profile")), "machine/build/signature/profile")
for expected in ["iPhone12,1-24A437.signed.json", "iPad12,1-24A437.signed.json", "iPad12,2-24A437.signed.json"]:
    check(f"profile 24A437 {expected}", (profiles_dir / expected).is_file())

# 10. RemoteProfileUpdater: Swift-проверка Ed25519, кэш, simulator stub.
updater_path = src / "Utils" / "RemoteProfileUpdater.swift"
check("RemoteProfileUpdater exists", updater_path.is_file())
updater = updater_path.read_text(encoding="utf-8")
check("updater simulator branch", "#if targetEnvironment(simulator)" in updater and updater.rstrip().endswith("#endif"))
check("updater Ed25519 @_cdecl", '@_cdecl("lara_swift_ed25519_verify")' in updater and "Curve25519.Signing.PublicKey" in updater and "isValidSignature" in updater)
check("updater primary endpoint", 'https://lara-f2.pages.dev/v1' in updater)
check("updater verifies before cache write", updater.find("verifySigned(body, machine: machine, build: build, apply: false)") < updater.find("try body.write(to: paths.profile, options: .atomic)"))
check("updater fetches only profile endpoint", "/profile/\\(m)/\\(b).json" in updater)
check("updater startup cache then fetch", "func ensureProfileForStartup() -> Bool" in updater and "func startAsync()" in updater)

# 11. UI: три функции видимы в разделе «Terminus · iOS 27» и честно описаны.
beta = (src / "Views" / "LaraBetaView.swift").read_text(encoding="utf-8")
for needle in [
    'title: "Terminus · iOS 27"',
    'Text("Системный шрифт (VFS)")',
    'Text("Иконки в доке (RemoteCall)")',
    'Text("Сетка иконок (аналог «гравитации»)")',
    '"/System/Library/Fonts/Core/SFUI.ttf"',
    '"/System/Library/Fonts/Core/SFUIItalic.ttf"',
    '"/System/Library/Fonts/Core/SFUIMono.ttf"',
    "SFUI.ttf.orig",
    "SFUIItalic.ttf.orig",
    "SFUIMono.ttf.orig",
    "TerminusFontBackups",
    "pfterm_read_vfs_file(target.systemPath)",
    "pfterm_overwrite_file(target.systemPath, sourcePath)",
    "pfterm_overwrite_file(target.systemPath, backup.path)",
    "pfterm_set_dock_icons(count)",
    "pfterm_set_home_grid(cols, rows)",
    "Stepper(value: $model.dockIcons, in: 4...10)",
    "Stepper(value: $model.gridCols, in: 2...8)",
    "Stepper(value: $model.gridRows, in: 3...12)",
    "В lara нет отдельной функции icon gravity",
    "iOS 27.0–27.2.1",
    "sourceSize <= backup.size",
    "Нужен подписанный профиль ровно для пары «модель + сборка»",
    "Разрешить работу с ядром",
    "@AppStorage(\"terminus.allowUnsafe\")",
]:
    check(f"Terminus UI contains {needle}", needle in beta)

home = (src / "Views" / "ReferenceHomeView.swift").read_text(encoding="utf-8")
check("Tools entry renamed Terminus", 'case .lara: return "Terminus · iOS 27"' in home)
check("Tools subtitle describes three functions", 'Шрифт, док >4 и сетка иконок: ANE kernel R/W, iOS 27.0–27.2.1' in home)
check("Tools no stale DarkSword subtitle", "DarkSword-функции" not in home)

catalog = (src / "Utils" / "LaraFunctionCatalog.swift").read_text(encoding="utf-8")
check("catalog mentions lara-f2/Terminus", "lara-f2 · Terminus (ANE F2) · iOS 27.0–27.2.1" in catalog and "availableForiOS27" in catalog)
check("catalog honest about gravity", "Отдельной «гравитации иконок» при тряске телефона в lara нет" in catalog)
check("catalog font/dock/grid marked available", catalog.count("Доступно в v41") >= 4)
check("catalog no stale DarkSword root", "kexploit: DarkSword" not in catalog)

# 12. VarClean bridge (v37).
varclean = (src / "Utils" / "LaraVarCleanBridge.m").read_text(encoding="utf-8")
check("VarClean imports existing header", '#import "LaraVarCleanBridge.h"' in varclean)
check("VarClean no missing header", "lara-Bridging-Header.h" not in varclean)
check("VarClean header exists", (src / "Utils" / "LaraVarCleanBridge.h").is_file())

# 13. Все локальные #import/#include "..." разрешаются в известных каталогах.
search_dirs = [
    src,
    src / "headers",
    src / "kexploit",
    src / "kexploit" / "pe",
    src / "kexploit" / "TaskRop",
    src / "lib" / "choma",
]
missing = []
for path in sorted(list(src.rglob("*.m")) + list(src.rglob("*.h"))):
    if "LaraReference" in path.parts:
        continue
    text = path.read_text(encoding="utf-8", errors="replace")
    for match in re.finditer(r'^\s*#\s*(?:include|import)\s+"([^"]+)"', text, re.M):
        name = match.group(1)
        candidates = [path.parent / name] + [directory / name for directory in search_dirs]
        if not any(candidate.is_file() for candidate in candidates):
            missing.append(f"{path.relative_to(root).as_posix()} -> {name}")
check("all quoted includes resolve", not missing, "; ".join(missing[:10]))

for required in ["kexploit/pe/vnode.h", "kexploit/pe/xpaci.h", "lib/choma/PatchFinder.h", "lib/choma/Fat.h", "headers/xpf.h", "headers/libgrabkernel2.h", "headers/fileport.h", "headers/IconServices.h"]:
    check(f"upstream file {required}", (src / required).is_file())

# 14. Если проект уже сгенерирован (CI), сверим pbxproj с ожидаемыми настройками.
pbxproj = root / "TendiesMaker.xcodeproj" / "project.pbxproj"
if pbxproj.exists():
    pbx = pbxproj.read_text(encoding="utf-8", errors="replace")
    check("pbxproj -lxpf", "-lxpf" in pbx)
    check("pbxproj -lgrabkernel2", "-lgrabkernel2" in pbx)
    check("pbxproj IOKit", "IOKit.framework" in pbx)
    check("pbxproj libcompression", "libcompression.tbd" in pbx)
    check("pbxproj EXCLUDED_SOURCE_FILE_NAMES", "EXCLUDED_SOURCE_FILE_NAMES" in pbx)
    check("pbxproj has no LaraReference", "LaraReference" not in pbx)
    check("pbxproj has no darksword", "darksword" not in pbx.lower())
    check("pbxproj has OffsetsProfiles", "OffsetsProfiles" in pbx)
    check("pbxproj has f2leak_tpl", "f2leak_tpl.hwx" in pbx and "leak23.hwx" in pbx)
    check("pbxproj has RemoteProfileUpdater", "RemoteProfileUpdater.swift" in pbx)
    check("pbxproj has no linked path dylib", not re.search(r"isa = PBXFileReference;[^\n]*(?:libxpf|libgrabkernel2)\.dylib", pbx))
    for source in kexploit_sources:
        check(f"pbxproj includes {source.name}", source.name in pbx)
    check("pbxproj keeps version", "2.8.5" in pbx)

# 15. Версия и проверки v38–v40 (сохранены).
for line in project.splitlines():
    if "MARKETING_VERSION:" in line:
        check("version 2.8.5", '"2.8.5"' in line, line.strip())
    if "CURRENT_PROJECT_VERSION:" in line:
        check("build 41", '"41"' in line, line.strip())
draft_tools = (src / "Views/DraftToolsView.swift").read_text(encoding="utf-8")
check(
    "runBackground log parameter is escaping",
    "work: @escaping (@escaping (String) -> Void) throws -> StatusBarApplyResult" in draft_tools,
)
check("StatusBar apply/restore use onLog", "onLog: log" in draft_tools)

shim = (src / "Hotd0g" / "Hotd0gShim.m").read_text(encoding="utf-8")


def struct_fields(text, name):
    match = re.search(r"typedef\s+struct\s*\{(.*?)\}\s*" + re.escape(name) + r"\s*;", text, re.S)
    if not match:
        return None
    fields = set()
    for line in match.group(1).splitlines():
        line = line.strip()
        if not line or line.startswith("//") or line.startswith("#"):
            continue
        decl = re.match(r"(?:unsigned\s+)?(?:int|bool|char|double|float|long|short)\s+(.+?);", line)
        if not decl:
            continue
        for part in decl.group(1).split(","):
            field = part.strip().split("[")[0].split(":")[0].strip().lstrip("*")
            if field:
                fields.add(field)
    return fields


raw_fields = struct_fields(shim, "HDStatusBarRawData")
override_fields = struct_fields(shim, "HDStatusBarOverrideData")
check("HDStatusBarRawData parsed", bool(raw_fields) and "wifiSearching" in raw_fields, repr(raw_fields))
check("HDStatusBarOverrideData parsed", bool(override_fields) and "overrideWifiLinkWarning" in override_fields, repr(override_fields))
check("Nugget layout has no overrideWifiSearching", not override_fields or "overrideWifiSearching" not in override_fields)

macro_uses = []
for macro, arg_count in (("HG_NUM", 6), ("HG_READ", 3)):
    for match in re.finditer(r"^\s*" + macro + r"\((.+?)\);\s*$", shim, re.M):
        args = [arg.strip() for arg in match.group(1).split(",")]
        line_no = shim.count("\n", 0, match.start()) + 1
        check(f"{macro} arity at line {line_no}", len(args) == arg_count, match.group(0).strip())
        if len(args) == arg_count:
            macro_uses.append((macro, line_no, args))
for macro, line_no, args in macro_uses:
    key, flag, field = args[0], args[1], args[2]
    check(f"{macro} flag {flag} at line {line_no}", bool(override_fields) and flag in override_fields, key)
    check(f"{macro} field {field} at line {line_no}", bool(raw_fields) and field in raw_fields, key)
check("HG_NUM/HG_READ found", len(macro_uses) >= 28, f"count={len(macro_uses)}")
check("no overrideWifiSearching anywhere in Hotd0g", "overrideWifiSearching" not in shim)
check("no wifiSearching option in ObjC API", '@"wifiSearching"' not in shim)
check("wifiSearching raw field kept for binary layout", "unsigned int wifiSearching : 1;" in shim)
status_manager = (src / "Utils" / "StatusBarManager.swift").read_text(encoding="utf-8")
check("Swift StatusBarSettings has no unsupported wifiSearching", "wifiSearching" not in status_manager)
check("Swift DraftTools has no unsupported wifi.searching wiring", "wifi.searching" not in draft_tools and "wifiSearching" not in draft_tools)

gestalt = (src / "Utils" / "MobileGestaltManager.swift").read_text(encoding="utf-8")
hotd0g = (src / "Utils" / "Hotd0gEngine.swift").read_text(encoding="utf-8")
tweaks_view = (src / "Views" / "TweaksView.swift").read_text(encoding="utf-8")
check("Gestalt fallback helper present (v40 preserved)", "private func withSystemGroupAccess<T>(" in gestalt)
check("Gestalt fallback helper catches WorseQueryError", "catch let error as WorseQueryError" in gestalt)
check("Gestalt fallback does not skip sandbox-hidden target", "if case .targetMissing" not in gestalt)
check("Gestalt fallback tries hotd0g", "Hotd0gEngine.withAccess(" in gestalt)
check("Gestalt fallback requires writable", "requireWritable: true" in gestalt)
check(
    "Gestalt load/apply/revert use fallback helper",
    gestalt.count("withSystemGroupAccess(onLog:") == 3 and gestalt.count("WorseQueryEngine.withAccess(") == 1,
    f"helper_calls={gestalt.count('withSystemGroupAccess(onLog:')} direct={gestalt.count('WorseQueryEngine.withAccess(')}",
)
check("Hotd0gEngine allows SystemGroup root", 'privateSystemGroupRoot = "/private/var/containers/Shared/SystemGroup"' in hotd0g)
check("Hotd0gEngine isAllowed includes SystemGroup", "privateContainersRoot, privateMediaRoot, privateLibraryRoot, privateSystemGroupRoot" in hotd0g)
check("Hotd0gShim photos traversal reaches SystemGroup", 'NSString *systemGroupRoot = @"/private/var/containers/Shared/SystemGroup";' in shim and '@"../../../../../../containers/Shared/SystemGroup"' in shim)
check("Hotd0gShim photos error mentions SystemGroup", "Containers or Shared/SystemGroup" in shim)
check("Tweaks notice mentions hotd0g fallback", "резервный доступ" in tweaks_view and "PhotosFileProvider" in tweaks_view)

# 16. CI вызывает check-v41.py.
for ci_name in ["codemagic.yaml", ".github/workflows/build.yml"]:
    ci_path = root / ci_name
    check(f"CI file {ci_name}", ci_path.is_file())
    if ci_path.is_file():
        ci_text = ci_path.read_text(encoding="utf-8")
        check(f"{ci_name} runs check-v41", "scripts/check-v41.py" in ci_text)
        check(f"{ci_name} no stale check-v40", "check-v40.py" not in ci_text)

if errors:
    print("FAIL: v41 static checks")
    for error in errors:
        print(" -", error)
    sys.exit(1)
print("PASS: v41 static checks (not a native build)")
