#!/bin/sh
python3 -c 'import sys,json,base64; p=json.loads(base64.b64decode(sys.stdin.read())); exec(compile(p.pop("script"),"company-cache-deploy","exec"))'