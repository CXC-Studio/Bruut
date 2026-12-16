#!/usr/bin/env python3
"""Read a generated project, resolved build settings and unsigned products locally."""
import hashlib
import json
import plistlib
import sys
from collections import Counter
from pathlib import Path

APP = 'GymMaxx'
WIDGET = 'GymMaxxWidgets'
WATCH = 'BruutWatch'
TESTS = 'GymMaxxTests'
UI = 'GymMaxxUITests'
IDS = {APP: '', WIDGET: '.widgets', WATCH: '.watchkitapp', TESTS: '.tests', UI: '.uitests'}
BASE = 'com.skyhuddle.bruut'


def require(ok, message):
    if not ok:
        raise ValueError(message)


def manifest():
    # Hash the exact build inputs, including scripts and media, before generation.
    for root in sorted([*IDS, 'Scripts', 'StoreKit', 'project.yml']):
        directory = Path(root)
        paths = sorted(directory.rglob('*')) if directory.is_dir() else [directory]
        require(not directory.is_symlink(), 'unexpected symlink ' + root)
        for p in paths:
            require(not p.is_symlink(), 'unexpected symlink ' + str(p))
            if not p.is_dir():
                print(hashlib.sha256(p.read_bytes()).hexdigest(), p)


def sources(project):
    objects = json.loads(Path(project).read_text())['objects']
    parents = {}
    for group_id, group in objects.items():
        if group.get('isa') == 'PBXGroup':
            for child in group.get('children', []):
                require(child not in parents, 'ambiguous generated group')
                parents[child] = group_id

    def relative_path(ref):
        seen = set()
        path = Path()
        while ref is not None:
            require(ref not in seen, 'group cycle')
            seen.add(ref)
            file = objects[ref]
            origin = file.get('sourceTree', '<group>')
            require(origin in ('<group>', 'SOURCE_ROOT', '<absolute>'), 'unexpected source origin')
            path = Path(file.get('path', '')) / path
            ref = parents.get(ref) if origin == '<group>' else None
        return path.resolve().relative_to(Path.cwd())

    targets = {x['name']: x for x in objects.values() if x.get('isa') == 'PBXNativeTarget'}
    require(set(targets) == set(IDS), 'unexpected project targets')
    for name, target in targets.items():
        actual = []
        for phase in target['buildPhases']:
            source = objects[phase]
            if source['isa'] == 'PBXSourcesBuildPhase':
                for ref in source['files']:
                    actual.append(relative_path(objects[ref]['fileRef']))
        expected = list(Path(name).rglob('*.swift'))
        if name == WIDGET:
            expected.extend(Path(APP, 'Shared').rglob('*.swift'))
        require(Counter(expected) == Counter(actual),
                name + ' generated source mismatch: ' + str(sorted(set(expected) ^ set(actual))))
        print(name, len(actual), 'source references')


def settings(path, variant, config):
    rows = json.loads(Path(path).read_text())
    require(len(rows) == len(IDS) and {row['target'] for row in rows} == set(IDS), 'missing build settings')
    for row in rows:
        name, values = row['target'], row['buildSettings']
        require(values['CONFIGURATION'] == config and values['PRODUCT_BUNDLE_IDENTIFIER'] == BASE + IDS[name],
                name + ' wrong configuration or bundle ID')
        flags = values.get('SWIFT_ACTIVE_COMPILATION_CONDITIONS', '').split()
        require(('DEBUG' in flags) == (config == 'Debug')
                and ('BRUUT_LOG_ONLY' in flags) == (variant == 'manual')
                and 'BRUUT_TEST_SPARSE' not in flags, name + ' wrong Swift conditions')
        require(not values.get('EXCLUDED_SOURCE_FILE_NAMES') and values.get('INCLUDED_SOURCE_FILE_NAMES', '') in ('', '*'),
                name + ' source inclusion override')
        require(values['SWIFT_VERSION'] == ('5.0' if name in (TESTS, UI) else '6.0'), name + ' Swift version')
        deployment = 'WATCHOS_DEPLOYMENT_TARGET' if name == WATCH else 'IPHONEOS_DEPLOYMENT_TARGET'
        require(float(values[deployment]) == 26, name + ' deployment target')
        if name in (APP, WIDGET, WATCH):
            require(values.get('SWIFT_APPROACHABLE_CONCURRENCY') == 'YES', name + ' concurrency')
        if name in (APP, WATCH):
            require(values.get('SWIFT_DEFAULT_ACTOR_ISOLATION') == 'MainActor', name + ' actor isolation')
        if name == TESTS:
            require(values['TEST_HOST'].endswith('/GymMaxx') and values['BUNDLE_LOADER'] == values['TEST_HOST'],
                    name + ' host')
        if name == UI:
            require(values['TEST_TARGET_NAME'] == APP, name + ' target app')
        if name in (APP, WIDGET):
            path = Path(values['CODE_SIGN_ENTITLEMENTS'])
            ent = plistlib.loads(path.read_bytes())
            require(ent.get('com.apple.security.application-groups') == ['group.' + BASE]
                    and ent.get('com.apple.developer.healthkit') is True, name + ' entitlements')
            if name == APP:
                for key in ('healthkit.background-delivery', 'usernotifications.time-sensitive'):
                    require(ent.get('com.apple.developer.' + key) is True, name + ' ' + key)
                require((values.get('ENABLE_TESTABILITY') == 'YES') == (config == 'Debug'),
                        name + ' testability')
        print(name, variant, config, 'resolved settings checked')


def archives(phone, watch):
    app = Path(phone, 'Products/Applications/GymMaxx.app')
    widget = app / 'PlugIns/GymMaxxWidgets.appex'
    wrist = Path(watch, 'Products/Applications/BruutWatch.app')
    versions = set()
    for target, path in ((APP, app), (WIDGET, widget), (WATCH, wrist)):
        info = plistlib.loads((path / 'Info.plist').read_bytes())
        require(info['CFBundleIdentifier'] == BASE + IDS[target], target + ' product identifier')
        versions.add((info['CFBundleVersion'], info['CFBundleShortVersionString']))
        platform = 'WatchOS' if target == WATCH else 'iPhoneOS'
        require(info['CFBundleSupportedPlatforms'] == [platform], target + ' device platform')
        resources = ['PrivacyInfo.xcprivacy', 'Assets.car', info['CFBundleExecutable']]
        if target == WATCH:
            require(info.get('WKCompanionAppBundleIdentifier') == BASE, 'Watch companion')
        else:
            resources += ['Unbounded-Bold.ttf']
            require(info.get('NSHealthShareUsageDescription') and 'Unbounded-Bold.ttf' in info['UIAppFonts'],
                    target + ' usage or font')
        if target == WIDGET:
            require(info['NSExtension']['NSExtensionPointIdentifier'] == 'com.apple.widgetkit-extension',
                    'widget extension')
        if target == APP:
            for key in ('NSHealthUpdateUsageDescription', 'NSAlarmKitUsageDescription',
                        'NSPhotoLibraryAddUsageDescription', 'NSCameraUsageDescription',
                        'NSSupportsLiveActivities'):
                require(info.get(key), 'missing ' + key)
            require('NSPhotoLibraryUsageDescription' not in info, 'unneeded photo library read access')
            require(info['UILaunchScreen']['UIColorName'] and info['UILaunchScreen']['UIImageName'], 'launch assets')
            icons = info['CFBundleIcons']
            expected = {p.stem for p in Path('GymMaxx/Resources/AppIcons.xcassets').glob('AppIcon*.appiconset')}
            require(icons['CFBundlePrimaryIcon'] and set(icons['CFBundleAlternateIcons']) == expected - {'AppIcon'},
                    'alternate icons')
        for item in resources:
            require((path / item).stat().st_size > 0, target + ' ' + item)
        require(plistlib.loads((path / 'PrivacyInfo.xcprivacy').read_bytes()) ==
                plistlib.loads(Path(target, 'PrivacyInfo.xcprivacy').read_bytes()), target + ' privacy manifest')
        print(target, platform, 'unsigned product checked')
    require(len(versions) == 1, 'product version mismatch')


if __name__ == '__main__':
    try:
        action, *args = sys.argv[1:]
        {'manifest': manifest, 'settings': settings, 'sources': sources, 'archives': archives}[action](*args)
    except (ValueError, KeyError, TypeError, OSError, AttributeError) as error:
        raise SystemExit('STOP: ' + str(error))
