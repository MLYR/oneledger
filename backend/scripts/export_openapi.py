"""导出 FastAPI OpenAPI Schema 至 docs/openapi.json，供前端生成 schema.d.ts 契约。"""

import json
from pathlib import Path

from app.main import app


def main() -> None:
    # 脚本位于 backend/scripts/，向上两级定位仓库根目录并输出统一 UTF-8 JSON。
    root = Path(__file__).resolve().parents[2]
    out_path = root / "docs" / "openapi.json"
    schema = app.openapi()
    out_path.write_text(json.dumps(schema, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Exported OpenAPI schema to {out_path}")


if __name__ == "__main__":
    main()
