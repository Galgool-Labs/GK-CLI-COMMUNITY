#!/usr/bin/env python3
"""Build wrappers around an existing verified Community standalone package.
Python stdlib only; NSIS/dpkg-dev are optional build-time tools, never bundled.
"""
import argparse
import hashlib
import json
import pathlib
import re
import shutil
import subprocess
import tarfile
import io
import zipfile
import datetime

ROOT = pathlib.Path(__file__).resolve().parents[1]

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest().upper()

def verify_payload(payload):
    data = json.loads((payload / 'SHA256SUMS.json').read_text(encoding='utf-8-sig'))
    for item in data['files']:
        rel = pathlib.PurePosixPath(item['path'])
        if rel.is_absolute() or '..' in rel.parts or '\\' in str(rel):
            raise ValueError('Unsafe payload hash path')
        target=payload/rel
        if target.is_symlink() or not target.resolve().is_relative_to(payload.resolve()):
            raise ValueError('Linked payload refused')
        if sha(payload / rel) != item['sha256'].upper():
            raise ValueError('Payload hash mismatch: ' + str(rel))
    return data

def tar_bytes(files):
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode='w:gz', format=tarfile.PAX_FORMAT) as tar:
        directories=set()
        for name, _, _ in files:
            for parent in pathlib.PurePosixPath(name).parents:
                if str(parent) != '.': directories.add(str(parent))
        for name in sorted(directories, key=lambda x:(x.count('/'),x)):
            info=tarfile.TarInfo(name+'/');info.type=tarfile.DIRTYPE;info.mode=0o755;info.mtime=0
            info.uid=info.gid=0;info.uname=info.gname='root';tar.addfile(info)
        for name, content, mode in sorted(files):
            info = tarfile.TarInfo(name)
            info.size = len(content); info.mode = mode; info.mtime = 0
            info.uid = info.gid = 0; info.uname = info.gname = 'root'
            tar.addfile(info, io.BytesIO(content))
    return buf.getvalue()

def write_deb(path, control, files):
    with path.open('xb') as out:
        out.write(b'!<arch>\n')
        for name, content in [('debian-binary', b'2.0\n'),
                              ('control.tar.gz', tar_bytes([('control', control.encode(), 0o644)])),
                              ('data.tar.gz', tar_bytes(files))]:
            header = f'{name + "/":<16}{0:<12}{0:<6}{0:<6}{"100644":<8}{len(content):<10}`\n'
            out.write(header.encode('ascii')); out.write(content)
            if len(content) % 2: out.write(b'\n')

def build(args):
    package = args.package.resolve(); payload = args.payload.resolve()
    manifest = json.loads((package / 'pilot-manifest.json').read_text(encoding='utf-8-sig'))
    if set(manifest['editions']) != {'Community'} or not (payload / 'COMMUNITY').is_file():
        raise ValueError('Community-only packaging; never bundle Private source')
    version = manifest['version']; commit = manifest['sourceCommit']
    if not re.fullmatch(r'\d+\.\d+\.\d+-beta\.\d+', version) or not re.fullmatch('[a-f0-9]{40}', commit):
        raise ValueError('Invalid immutable source identity')
    inner = manifest['editions']['Community']
    if not re.fullmatch(r'[\w.-]+\.zip', inner['archive']) or sha(package / inner['archive']) != inner['sha256'].upper():
        raise ValueError('Standalone payload mismatch')
    sums = verify_payload(payload)
    if sums['version'] != version: raise ValueError('Version mismatch')
    # All wrapper formats must contain the exact same reviewed payload, not merely
    # a different self-consistent tree bearing the same version/receipt.
    with zipfile.ZipFile(package / inner['archive']) as archive:
        names=archive.namelist()
        expected={item['path'] for item in sums['files']}|{'SHA256SUMS.json'}
        if set(names)!=expected or len(names)!=len(expected):raise ValueError('Payload/archive inventory differs')
        for name in names:
            if hashlib.sha256(archive.read(name)).hexdigest().upper()!=sha(payload/name):
                raise ValueError('Payload/archive bytes differ: '+name)
    out = args.output.resolve(); out.mkdir(parents=True, exist_ok=False)
    debversion = version.replace('-beta.', '~beta.') + '-1'
    files = []
    for item in sums['files']:
        rel = item['path']; p = payload / rel
        files.append(('usr/share/gk-cli-community/' + rel, p.read_bytes(), 0o644))
    files.append(('usr/share/gk-cli-community/DISTRIBUTION.json', json.dumps({'schemaVersion':1,'manager':'apt','edition':'Community','version':version,'sourceCommit':commit}).encode(), 0o644))
    launcher = '#!/bin/sh\nset -eu\nexport GK_LAUNCHER_NAME=gkc GK_LAUNCHER_EDITION=Community\nexec pwsh -NoProfile -File /usr/share/gk-cli-community/gk.ps1 "$@"\n'
    files.append(('usr/bin/gkc', launcher.encode(), 0o755))
    files.append(('usr/share/doc/gk-cli-community/copyright', (payload / 'LICENSE').read_bytes(), 0o644))
    control = f'Package: gk-cli-community\nVersion: {debversion}\nArchitecture: all\nMaintainer: Galgool Labs <krichelilawfirm@gmail.com>\nDepends: powershell (>= 7.0)\nSection: utils\nPriority: optional\nHomepage: https://github.com/Galgool-Labs/GK-CLI-COMMUNITY\nDescription: Local-first developer toolbox\n Diagnostics, CLI discovery, reports and optional integrations.\n'
    deb = out / f'gk-cli-community_{debversion}_all.deb'
    write_deb(deb, control, files)
    # Source package assembly uses reviewed system dpkg tooling if available.
    source = out / f'gk-cli-community-{version.replace("-beta.", "~beta.")}'
    source.mkdir()
    for item in sums['files']:
        target=source / item['path']; target.parent.mkdir(parents=True,exist_ok=True)
        target.write_bytes((payload / item['path']).read_bytes())
    orig = out / f'gk-cli-community_{version.replace("-beta.", "~beta.")}.orig.tar.gz'
    with tarfile.open(orig, 'w:gz') as tar:
        for p in sorted(source.rglob('*')):
            if p.is_file():
                info=tar.gettarinfo(str(p), arcname=source.name+'/'+p.relative_to(source).as_posix())
                info.uid=info.gid=0;info.uname=info.gname='root';info.mtime=0;info.mode=0o644
                with p.open('rb') as content: tar.addfile(info,content)
    debian=source/'debian'; (debian/'source').mkdir(parents=True)
    (debian/'source/format').write_text('3.0 (quilt)\n')
    (debian/'control').write_text('Source: gk-cli-community\nSection: utils\nPriority: optional\nMaintainer: Galgool Labs <krichelilawfirm@gmail.com>\nBuild-Depends: debhelper-compat (= 13)\nStandards-Version: 4.7.4\nRules-Requires-Root: no\nHomepage: https://github.com/Galgool-Labs/GK-CLI-COMMUNITY\n\n'+control.replace(f'Version: {debversion}\n','').replace('Maintainer: Galgool Labs <krichelilawfirm@gmail.com>\n','').replace('Section: utils\nPriority: optional\n',''))
    date=datetime.datetime.now(datetime.timezone.utc).strftime('%a, %d %b %Y %H:%M:%S +0000')
    (debian/'changelog').write_text(f'gk-cli-community ({debversion}) jammy; urgency=medium\n\n  * Beta distribution candidate; no PPA publication.\n\n -- Galgool Labs <krichelilawfirm@gmail.com>  {date}\n')
    (debian/'copyright').write_bytes((payload/'LICENSE').read_bytes())
    staging=debian/'payload'
    for name,content,mode in files:
        target=staging/name;target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(content);target.chmod(mode)
    (debian/'install').write_text('debian/payload/usr/* usr/\n')
    rules=debian/'rules';rules.write_text('#!/usr/bin/make -f\n%:\n\tdh $@\noverride_dh_auto_build:\n\noverride_dh_auto_test:\n\noverride_dh_auto_install:\n\n');rules.chmod(0o755)
    if args.source_package:
        subprocess.run(['dpkg-buildpackage','-S','-us','-uc','-d'],cwd=source,check=True)
    exe=out/f'GK-CLI-Community-Setup-{version}.exe'
    if args.nsis:
        subprocess.run([args.nsis, '-DVERSION='+version, '-DPACKAGE='+str(package), '-DSOURCE='+str(ROOT/'packaging/windows'), '-DOUTPUT='+str(exe), str(ROOT/'packaging/windows/installer.nsi')],check=True)
        winget=out/'winget';winget.mkdir()
        identity='PackageIdentifier: GalgoolLabs.GKCLICommunity\nPackageVersion: '+version+'\n'
        (winget/'GalgoolLabs.GKCLICommunity.yaml').write_text(identity+'DefaultLocale: en-US\nManifestType: version\nManifestVersion: 1.10.0\n')
        (winget/'GalgoolLabs.GKCLICommunity.locale.en-US.yaml').write_text(identity+'PackageLocale: en-US\nPublisher: Galgool Labs\nPackageName: GK-CLI Community\nLicense: Apache-2.0\nLicenseUrl: https://github.com/Galgool-Labs/GK-CLI-COMMUNITY/blob/main/LICENSE\nShortDescription: Local-first developer and CLI toolbox\nManifestType: defaultLocale\nManifestVersion: 1.10.0\n')
        (winget/'GalgoolLabs.GKCLICommunity.installer.yaml').write_text(identity+'InstallerType: nullsoft\nScope: user\nUpgradeBehavior: install\nInstallerSwitches:\n  Silent: /S\n  SilentWithProgress: /S\n  Custom: /CommandName=gkc /ManagedBy=winget\nDependencies:\n  PackageDependencies:\n    - PackageIdentifier: Microsoft.PowerShell\n      MinimumVersion: 7.0.0\nInstallers:\n  - Architecture: x64\n    InstallerUrl: https://github.com/Galgool-Labs/GK-CLI-COMMUNITY/releases/download/v'+version+'/'+exe.name+'\n    InstallerSha256: '+sha(exe)+'\nManifestType: installer\nManifestVersion: 1.10.0\n')
        for path in winget.glob('*.yaml'):
            kind='installer' if path.name.endswith('.installer.yaml') else 'defaultLocale' if '.locale.' in path.name else 'version'
            text=path.read_text();path.write_text('# yaml-language-server: $schema=https://aka.ms/winget-manifest.'+kind+'.1.10.0.schema.json\n'+text)
    assets=[p for p in sorted(out.iterdir()) if p.is_file()]
    (out/'SHA256SUMS').write_text(''.join(sha(p)+'  '+p.name+'\n' for p in assets))
    (out/'distribution-receipt.json').write_text(json.dumps({'schemaVersion':1,'edition':'Community','version':version,'sourceCommit':commit,'artifacts':[{'path':p.name,'sha256':sha(p)} for p in assets],'publicationApproved':False},indent=2))
    print(json.dumps({'version':version,'files':[p.name for p in assets],'nsisBuilt':exe.exists(),'sourcePackageBuilt':args.source_package}))

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--package',required=True,type=pathlib.Path)
    parser.add_argument('--payload',required=True,type=pathlib.Path)
    parser.add_argument('--output',required=True,type=pathlib.Path)
    parser.add_argument('--nsis',help='Reviewed makensis executable, normally makensis on Linux')
    parser.add_argument('--source-package',action='store_true')
    build(parser.parse_args())
