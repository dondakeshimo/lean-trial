"""JSON 値の意味論的な比較。

辞書のキー順やリテラル表記に依存せず、JSON の値として等しいかを判定する。
`==` をそのまま使うと `True == 1` や `1 == 1.0` が成立してしまい、
検証器として甘くなるためここで明示的に扱う。
"""

from __future__ import annotations


def json_equal(a: object, b: object) -> bool:
    """JSON の値として等しいか。

    - `bool` と数値は区別する（`True != 1`）
    - 数値同士は値で比較する（`1 == 1.0`）
    - オブジェクトはキー集合と各値の等しさで比較する（順序は無視）
    """
    # bool は int のサブクラスなので先に判定する
    if isinstance(a, bool) or isinstance(b, bool):
        return isinstance(a, bool) and isinstance(b, bool) and a is b

    if a is None or b is None:
        return a is None and b is None

    if isinstance(a, (int, float)) and isinstance(b, (int, float)):
        return a == b

    if isinstance(a, str) and isinstance(b, str):
        return a == b

    if isinstance(a, list) and isinstance(b, list):
        return len(a) == len(b) and all(json_equal(x, y) for x, y in zip(a, b, strict=True))

    if isinstance(a, dict) and isinstance(b, dict):
        if a.keys() != b.keys():
            return False
        return all(json_equal(a[key], b[key]) for key in a)

    return False
