"""Verify upstream package metadata against the approved digest before a release."""
import json, urllib.request
repo = 'unsloth/Qwen3-0.6B-GGUF'
with urllib.request.urlopen('https://huggingface.co/api/models/'+repo+'?blobs=true', timeout=20) as resp:
    meta=json.load(resp)
item=next(x for x in meta['siblings'] if x['rfilename']=='Qwen3-0.6B-Q4_K_M.gguf')
assert item['lfs']['sha256']=='ac2d97712095a558e31573f62f466a3f9d93990898b0ec79d7c974c1780d524a'
print('Compact verified',meta['sha'],item['size'])
