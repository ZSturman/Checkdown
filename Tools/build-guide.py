#!/usr/bin/env python3
"""Puts the pictures inside the guide so it can be sent as one file: release/Checkdown-Guide.html"""
import base64, pathlib, re
root = pathlib.Path(__file__).resolve().parent.parent
source = root / "Docs/guide"
def embed(match):
    data = base64.b64encode((source / match.group(1)).read_bytes()).decode()
    return f'src="data:image/jpeg;base64,{data}"'
page = re.sub(r'src="([\w.-]+\.jpg)"', embed, (source / "guide.html").read_text())
target = root / "release/Checkdown-Guide.html"
target.parent.mkdir(exist_ok=True)
target.write_text(page)
print(target, f"{len(page) // 1024} KB")
