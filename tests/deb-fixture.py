"""Synthetic prior-version DEB for native package-manager upgrade/rollback tests.
Never distribute this fixture as a real prior release.
"""
import importlib.util
import io
import pathlib
import sys
import tarfile

root=pathlib.Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('packager',root/'tools/build-packages.py')
module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
data=pathlib.Path(sys.argv[1]).read_bytes()
if data[:8]!=b'!<arch>\n':raise ValueError('Not a DEB')
offset=8;members={}
while offset<len(data):
    header=data[offset:offset+60];size=int(header[48:58]);name=header[:16].decode().strip().rstrip('/')
    members[name]=data[offset+60:offset+60+size];offset+=60+size+size%2
with tarfile.open(fileobj=io.BytesIO(members['control.tar.gz'])) as archive:
    control=archive.extractfile('control').read().decode().replace('0.4.0~beta.7-1','0.4.0~beta.6-1')
files=[]
with tarfile.open(fileobj=io.BytesIO(members['data.tar.gz'])) as archive:
    for entry in archive:
        if not entry.isfile():continue
        content=archive.extractfile(entry).read()
        if entry.name.endswith('/VERSION'):content=b'0.4.0-beta.6\n'
        files.append((entry.name,content,entry.mode))
module.write_deb(pathlib.Path(sys.argv[2]),control,files)
print('Synthetic previous DEB fixture created; not a historical release.')
