#!/usr/bin/env python3
"""Статические контракты v40: всё из v39 плюс резервный доступ к SystemGroup
через hotd0g (PhotosFileProvider), если worse_query/App Group вернул отказ.
Не заменяет Xcode."""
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
check("dependencies present", len(dependency_entries) >= 5, repr(dependency_entries))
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

# 3. Исключения источников: референс, dylib, документация и служебные файлы.
excludes = block(project, "excludes", 8)
for pattern in ["Resources/**", "lib/**", "LaraReference/**", "**/*.md", "FUNCTIONS-v34.md", "project.yml", ".gitignore", "TendiesMaker-Bridging-Header.h", "TendiesMaker.entitlements"]:
    check(f"exclude {pattern}", pattern in excludes)

# 4. Все kexploit/*.m исключены из компиляции симулятора.
kexploit_sources = sorted((src / "kexploit").rglob("*.m"))
check("kexploit sources found", len(kexploit_sources) >= 18, f"count={len(kexploit_sources)}")
excluded_setting = block(project, "EXCLUDED_SOURCE_FILE_NAMES[sdk=iphonesimulator*]", 8)
for source in kexploit_sources:
    check(f"simulator excludes {source.name}", not excluded_setting or source.name in excluded_setting)

# 5. Device-only встраивание и подпись dylib выполняются post-build скриптом.
post_build = block(project, "postBuildScripts", 4)
check("postBuildScripts present", bool(post_build))
check("embed script device-only", 'if [ "${PLATFORM_NAME:-}" != "iphoneos" ]' in post_build)
for lib in ["libxpf.dylib", "libgrabkernel2.dylib"]:
    check(f"embed {lib}", lib in post_build and (src / "lib" / lib).is_file())

# 6. Заголовки и мост: kexploit скрыт от симулятора, pflara_* имеет stub.
bridging = (src / "TendiesMaker-Bridging-Header.h").read_text(encoding="utf-8")
guard = bridging.find("#if !TARGET_OS_SIMULATOR")
check("bridging simulator guard", guard >= 0 and bridging.find('#import "darksword.h"') > guard)
check("bridging guard closed", bridging.find("#endif", guard) > guard)
check("bridging exposes LaraBridge", '#import "Utils/LaraBridge.h"' in bridging)
check("bridging exposes VarCleanBridge", '#import "Utils/LaraVarCleanBridge.h"' in bridging)

lara_bridge = (src / "Utils/LaraBridge.m").read_text(encoding="utf-8")
sim_branch = lara_bridge.find("#if TARGET_OS_SIMULATOR")
device_branch = lara_bridge.find("#else", sim_branch)
check("LaraBridge simulator/device branches", 0 <= sim_branch < device_branch and lara_bridge.rstrip().endswith("#endif"))
sim_code = lara_bridge[sim_branch:device_branch]
for symbol in ["long pflara_device_supported(void)", "NSDictionary *_Nullable pflara_status(void)", "BOOL pflara_prepare(BOOL allowUnsafe)", "BOOL pflara_run_exploit(void)", "NSDictionary *_Nullable pflara_step(BOOL sbx, BOOL vfs)", "void pflara_shutdown(void)"]:
    check(f"simulator stub {symbol}", symbol in sim_code)

varclean = (src / "Utils/LaraVarCleanBridge.m").read_text(encoding="utf-8")
check("VarClean imports existing header", '#import "LaraVarCleanBridge.h"' in varclean)
check("VarClean no missing header", "lara-Bridging-Header.h" not in varclean)
check("VarClean header exists", (src / "Utils/LaraVarCleanBridge.h").is_file())

# 7. Все локальные #import/#include "..." разрешаются в известных каталогах.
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

for required in ["kexploit/pe/vnode.h", "kexploit/pe/xpaci.h", "lib/choma/PatchFinder.h", "lib/choma/Fat.h"]:
    check(f"upstream file {required}", (src / required).is_file())

# 8. Если проект уже сгенерирован (CI), сверим pbxproj с ожидаемыми настройками.
pbxproj = root / "TendiesMaker.xcodeproj" / "project.pbxproj"
if pbxproj.exists():
    pbx = pbxproj.read_text(encoding="utf-8", errors="replace")
    check("pbxproj -lxpf", "-lxpf" in pbx)
    check("pbxproj -lgrabkernel2", "-lgrabkernel2" in pbx)
    check("pbxproj EXCLUDED_SOURCE_FILE_NAMES", "EXCLUDED_SOURCE_FILE_NAMES" in pbx)
    check("pbxproj has no LaraReference", "LaraReference" not in pbx)
    check("pbxproj has no linked path dylib", not re.search(r"isa = PBXFileReference;[^\n]*(?:libxpf|libgrabkernel2)\.dylib", pbx))
    for source in kexploit_sources:
        check(f"pbxproj includes {source.name}", source.name in pbx)
    check("pbxproj keeps version", "2.8.4" in pbx)

# 9. v38 version and Swift regression: escaping onLog inside runBackground.
for line in project.splitlines():
    if "MARKETING_VERSION:" in line:
        check("version 2.8.4", '"2.8.4"' in line, line.strip())
    if "CURRENT_PROJECT_VERSION:" in line:
        check("build 40", '"40"' in line, line.strip())
draft_tools = (src / "Views/DraftToolsView.swift").read_text(encoding="utf-8")
check(
    "runBackground log parameter is escaping",
    "work: @escaping (@escaping (String) -> Void) throws -> StatusBarApplyResult" in draft_tools,
)
check(
    "StatusBar apply/restore use onLog",
    "onLog: log" in draft_tools,
)

# 10. v39 Hotd0g regression: макросы HG_NUM/HG_READ обращаются только к реальным
# полям HDStatusBarOverrideData (флаги) и HDStatusBarRawData (values.*).
shim_path = src / "Hotd0g" / "Hotd0gShim.m"
shim = shim_path.read_text(encoding="utf-8")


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

# 11. v40: резервный доступ к MobileGestalt SystemGroup через hotd0g, когда
# worse_query/App Group возвращает отказ containermanagerd (-5 и т. п.).
gestalt = (src / "Utils" / "MobileGestaltManager.swift").read_text(encoding="utf-8")
hotd0g = (src / "Utils" / "Hotd0gEngine.swift").read_text(encoding="utf-8")
tweaks_view = (src / "Views" / "TweaksView.swift").read_text(encoding="utf-8")
check("Gestalt fallback helper present", "private func withSystemGroupAccess<T>(" in gestalt)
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
check(
    "Hotd0gShim photos traversal reaches SystemGroup",
    'NSString *systemGroupRoot = @"/private/var/containers/Shared/SystemGroup";' in shim
    and '@"../../../../../../containers/Shared/SystemGroup"' in shim,
)
check("Hotd0gShim photos error mentions SystemGroup", "Containers or Shared/SystemGroup" in shim)
check("Tweaks notice mentions hotd0g fallback", "резервный доступ" in tweaks_view and "PhotosFileProvider" in tweaks_view)

if errors:
    print("FAIL: v40 static checks")
    for error in errors:
        print(" -", error)
    sys.exit(1)
print("PASS: v40 static checks (not a native build)")
