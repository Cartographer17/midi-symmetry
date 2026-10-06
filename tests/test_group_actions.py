"""Equality locks for the group-action relocation."""

import hashlib
import json

from midi_symmetry.group_actions import (
    _best_reflection,
    _best_rotation,
    _energy,
    _ready,
    _reflect,
    _rotate,
)
from midi_symmetry.transform_breaking import evaluate_transform_breaking
from midi_symmetry.validation.state_prototype import STATE_CASES, score_state_case


def _digest(rows: list[dict]) -> str:
    payload = json.dumps(rows, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(payload.encode()).hexdigest()


def test_group_action_equality_snapshots():
    histograms = [
        [],
        [0.0],
        [1.0, 0.0, 0.0, 0.0],
        [0.0, 2.0, 0.0, 1.0],
        [1.0, -2.0, 3.0, -4.0],
    ]
    assert [_energy(row) for row in histograms] == [0, 0.0, 1.0, 3.0, 10.0]
    assert [_ready(row) for row in histograms] == [
        [],
        [0.0],
        [1.0, 0.0, 0.0, 0.0],
        [0.0, 2 / 3, 0.0, 1 / 3],
        [0.25, 0.0, 0.75, 0.0],
    ]
    assert _rotate([1.0, 2.0, 3.0, 4.0], 1) == [4.0, 1.0, 2.0, 3.0]
    assert _reflect([1.0, 2.0, 3.0, 4.0], 2) == [3.0, 2.0, 1.0, 4.0]
    assert _best_rotation([1.0, 0.0, 0.0, 0.0], [0.0, 1.0, 0.0, 0.0]) == (1, 1.0)
    assert _best_reflection([1.0, 0.0, 0.0, 0.0], [0.0, 1.0, 0.0, 0.0]) == (1, 1.0)


def test_state_and_breaking_rows_match_pre_move_snapshots():
    snapshots = {
        "preservation_aaaa": ("482539fece858e65dfe5f75b9f189fffd87a5a2a2be893573200c2041ac0a7b2", "5be3ab6e970df36dae14436aa5f7cdcf9b0738c407235fa408c6da2324c0010d", "7d0908d973a83f1f6399756cc329ba8312923c92d65d685d11bebdfd77d215b7"),
        "break_aaab": ("4813fc615070197b1ba0d88862d51e37a3b3ea34959f5c1dc02eb1d56c4ea02a", "7fc0b8ff7a7ea8f7ed511b88f40b4d1f4037d95c252f543d6c500b8065307b46", "2810d7c02a2247753298d9c2810ccc9907a4ded0ae76f59c6d1fce37d068232b"),
        "new_irregular_then_aaaa": ("aeedfb4b202472b7deefac5956127927e6d86b600034bc5aefe8448f09b1c1fa", "c8e809b48df0d39bd330c5f79edcd3e1c6a865fc291507fed13d65d64e08b53a", "a02063a0e4f734f8cec1fb17275776e08059aacf25f2a34d68769e5d1e4340e1"),
        "transform_sequence": ("63fcb10026f1b002c191278e345e3e7d794ee275d4888fbd69522664feec0ea3", "879ea140e455162eee397a5145f744da6a4250f2474fdc1d19d89972928262f5", "15bc5cff3d22638ffff01cfc698c89d670ce0710e2c361301478ccb332d36b5f"),
        "transform_then_repeat": ("b89fcd5115554564ad9368e100ea42850b20eecffe331f5dc016754c2aa9cc6d", "230f258bba9d2fd5c60b654d19778e42b32d84b4c4122d76b4a71637de93b573", "c376419181d4ba0443154cabe7b8ed1c8a84b94a68ead3a97254e01dfaf22224"),
        "invert_sequence": ("9c42e34ce5ca7c35b09705c9f0639ea1a1e47a1e399df40753b18b206ebf25cb", "80cc9e739696c33441c20746d74ea468a5875c0ece7c892bef831ba2b9a98672", "2f06cf60560681593ebb0ddb874c4d41fb99869a62aba2fcd346881c7b713aa9"),
        "rotation_to_reflection": ("80c93440d13ab1352b0a05603e9856fcef9d9d5db82d4edd801ea685d85fd499", "31d2bf4a3cd177cde29bc5f38cbbaf6261f787bbb2e83d4af9a79994567a3b01", "3ed47ed1907ce22f9f508535f53e0e7d967568771337d40ea7d73e6cd0273421"),
        "transient_break": ("d24631cba02a2a9c18f9379439987623b46829eb022e40d90f627729e7ef2e8f", "8f8d045f857a766b4cf434a139a37696cb8122eb96815ad3caf79e17bf79c628", "48e02f6d888308f64c68d9c57c13539802e52ecffbb31f8ff0e77cf99a258512"),
        "permanent_regime": ("79efe9780eb58247815814b5af2df31d347846ccd825ac9044eb271e2ea6294f", "ae5e9b16dda36d3e141c1dc4f86d36097fbf85b6938a50b1769614c4cb3b306d", "b323855d0c5ad6ffbed553553a463e4383b0df274007cb2ea5e726721011dbcd"),
        "ambiguous_multi": ("ca2b06a04df3ae2fac829532fbdb8f9417cc8970550c1ccc91b35db802096c30", "154d94ce6bfc18eb866c3a5453df64abc083ce359195b4c790b71f207d417d37", "e753f183917e8403d6c097db7037d9fd01ba6574d70acf377e2a85af66cf0624"),
    }
    assert set(snapshots) == set(STATE_CASES)
    for name, (builder, _expected) in STATE_CASES.items():
        states, transitions = score_state_case(name)
        breaking = evaluate_transform_breaking(builder())
        assert (_digest(states), _digest(transitions), _digest(breaking)) == snapshots[name]
