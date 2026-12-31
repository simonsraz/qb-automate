"""Back up and replace the running n8n editor favicon without restarting n8n."""
import datetime
import hashlib
import json
import os
import pathlib
import struct
import subprocess
import urllib.request

def docker(*args, **kwargs):
    return subprocess.check_output(['docker', 'exec', 'n8n-n8n-1', *args], **kwargs)

paths = docker('sh', '-c', 'find /usr/local/lib/node_modules/n8n -path "*/n8n-editor-ui/dist/favicon.ico"', text=True).splitlines()
assert len(paths) == 1, 'Expected one editor favicon'
path = paths[0]
old = docker('cat', path)
backup = pathlib.Path('/root/qb-automate-backups') / ('before-editor-icon-' + datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '.ico')
with os.fdopen(os.open(backup, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), 'wb') as f:
    f.write(old)

# Blue chip silhouette based on the user's reference, on a transparent background.
size = 32
pixels = bytearray()
def segment_distance(x, y, ax, ay, bx, by):
    t = max(0, min(1, ((x-ax)*(bx-ax)+(y-ay)*(by-ay))/((bx-ax)**2+(by-ay)**2)))
    return ((x-ax-t*(bx-ax))**2+(y-ay-t*(by-ay))**2)**0.5
branches = [
    [(6,5),(9,8),(9,11)], [(14,5),(14,11)],
    [(23,6),(19,6),(18,8),(18,11)],
    [(28,12),(25,12),(23,14),(21,14)],
    [(26,17),(21,17)], [(28,22),(25,22),(23,20),(21,20)],
    [(23,27),(19,27),(18,25),(18,22)],
    [(14,29),(14,22)], [(6,28),(9,25),(9,22)],
    [(1,17),(9,17)],
]
terminals = [points[0] for points in branches]
for y in reversed(range(size)):
    for x in range(size):
        px, py = x + .5, y + .5
        chip = (max(10-px, 0, px-19)**2 + max(12-py, 0, py-21)**2)**.5 <= 1.6
        line = any(segment_distance(px,py,*a,*b) <= .65 for points in branches for a,b in zip(points,points[1:]))
        node = any((px-a)**2+(py-b)**2 <= 1.9**2 for a,b in terminals)
        alpha = 255 if chip or line or node else 0
        color = (37,99,235)
        pixels.extend((*reversed(color),alpha))
mask = bytes(4*size)
bmp = struct.pack('<IiiHHIIiiII',40,size,size*2,1,32,0,len(pixels),0,0,0,0) + pixels + mask
icon = struct.pack('<HHH',0,1,1) + struct.pack('<BBBBHHII',size,size,0,0,1,32,len(bmp),22) + bmp
result = subprocess.run(['docker','exec','-i','-u','0','n8n-n8n-1','sh','-c','cat > "$1"','sh',path],input=icon,capture_output=True)
assert result.returncode == 0, result.stderr.decode()
assert docker('cat',path) == icon
with urllib.request.urlopen('https://n8n.rezzentech.com/favicon.ico?brand=automation-20261231', timeout=30) as response:
    live = response.read()
    assert response.status == 200 and live == icon, 'Live favicon differs'
print(json.dumps({'updated':'n8n editor favicon','live_status':200,'sha256':hashlib.sha256(icon).hexdigest(),'backup':str(backup),'restart_required':False}))
