"""One authored geometry/configuration source for Python and the browser."""
import json
from pathlib import Path

GEOMETRY=json.loads(Path(__file__).with_suffix('.json').read_text(encoding='utf8'))
