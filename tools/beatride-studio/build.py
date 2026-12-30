"""Build an offline, standalone Studio page without external dependencies."""
from pathlib import Path
root = Path(__file__).resolve().parent
html = (root / "index.html").read_text()
core = (root / "core.js").read_text()
worker = (root / "worker.js").read_text().replace('importScripts("core.js");', core)
studio = (root / "studio.js").read_text()
# Worker source is encoded as JSON text to avoid injecting executable script tags.
import json
worker_literal = json.dumps(worker).replace("<", "\\u003c")
studio = studio.replace('worker=new Worker("worker.js");',
    f'const workerUrl=URL.createObjectURL(new Blob([{worker_literal}],{{type:"text/javascript"}}));worker=new Worker(workerUrl);URL.revokeObjectURL(workerUrl);')
html = html.replace('<link rel="stylesheet" href="style.css">', '<style>'+ (root / "style.css").read_text() + '</style>')
html = html.replace('<script defer src="core.js"></script><script defer src="studio.js"></script>', '')
html = html.replace('</body>', '<script>'+core+'</script><script>'+studio+'</script></body>')
(root / "BeatRideStudio.html").write_text(html, encoding="utf-8")
