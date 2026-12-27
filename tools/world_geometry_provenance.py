"""Exact prior geometry projection across one reviewed default-off species extension.
This is not a semantic hash bypass. Both full source editions and the exact
611-byte insertion are pinned; every prior byte is recovered and hashed.
"""
import hashlib
from pathlib import Path
PREDECESSOR='d191faa97beaff179b275a20520ad3d6d1a1e4e863d044fc9af94f1dd57f517d'
CURRENT='156225ba679c65a46830b75d187660c3834f6c26b458eba5cef8fef8340a25b3'
ZEBRA_INSERTION='aacc9f4f50c56dd10a8e2a14ca4ddc1d4fc45df12a86936a2b7d5ed1fc208698'
sha=lambda b:hashlib.sha256(b).hexdigest()
def predecessor_geometry_sha(source:bytes)->str:
    actual=sha(source)
    if actual==PREDECESSOR:return actual
    assert actual==CURRENT,'Unknown WorldConfig source bytes; do not admit geometry.'
    begin=b'-- Optional compatibility-stage fish.'
    end=b'local spawnByZone={}'
    assert source.count(begin)==source.count(end)==1
    i=source.index(begin);j=source.index(end,i)
    assert j-i==611 and sha(source[i:j])==ZEBRA_INSERTION
    previous=sha(source[:i]+source[j:])
    assert previous==PREDECESSOR,'Non-Zebra geometry or existing spawn data changed.'
    return previous
def verify_world_geometry(path:Path,expected:str)->None:
    assert predecessor_geometry_sha(path.read_bytes())==expected
