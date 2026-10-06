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
        "preservation_aaaa": ("b3e495a12082f8f094723484245f2bb92baf3723658eb1899cc0051a3b0766b3", "5be3ab6e970df36dae14436aa5f7cdcf9b0738c407235fa408c6da2324c0010d", "7d0908d973a83f1f6399756cc329ba8312923c92d65d685d11bebdfd77d215b7"),
        "break_aaab": ("9dcdbb596f51814bdb4dafb2fa2e849ef95bb1113640b1e71f4bcf3608d51363", "7fc0b8ff7a7ea8f7ed511b88f40b4d1f4037d95c252f543d6c500b8065307b46", "2810d7c02a2247753298d9c2810ccc9907a4ded0ae76f59c6d1fce37d068232b"),
        "new_irregular_then_aaaa": ("adf2093ff0a6979c7b9b13e87034b80b001258eb2f7382ddba6d19ec0ead1a5a", "c8e809b48df0d39bd330c5f79edcd3e1c6a865fc291507fed13d65d64e08b53a", "a02063a0e4f734f8cec1fb17275776e08059aacf25f2a34d68769e5d1e4340e1"),
        "transform_sequence": ("9714aff0e4f988c112f309881bd3e9dbda96c421224f32f49309b79334b163d1", "879ea140e455162eee397a5145f744da6a4250f2474fdc1d19d89972928262f5", "15bc5cff3d22638ffff01cfc698c89d670ce0710e2c361301478ccb332d36b5f"),
        "transform_then_repeat": ("1da22c12fe6e680f51024554726766e36c51420d3e3b3ce40018064c7b9f88c0", "230f258bba9d2fd5c60b654d19778e42b32d84b4c4122d76b4a71637de93b573", "c376419181d4ba0443154cabe7b8ed1c8a84b94a68ead3a97254e01dfaf22224"),
        "invert_sequence": ("af92d5db1f3799656919c303b00c12d536b683768a87c52a9ce4301d64528cb6", "80cc9e739696c33441c20746d74ea468a5875c0ece7c892bef831ba2b9a98672", "2f06cf60560681593ebb0ddb874c4d41fb99869a62aba2fcd346881c7b713aa9"),
        "rotation_to_reflection": ("93fa754f6bdb0b3e83534e100cee9a5bf0f18e3f2b99749e3dbac1679b20f83c", "45d1d09be159de66e2e215a8d1d2ebaf195b1b899a2b74480f117a07134f2248", "3ed47ed1907ce22f9f508535f53e0e7d967568771337d40ea7d73e6cd0273421"),
        "transient_break": ("36095b563ba63db1720521fa5900173ce137927574f9407369d438b9e6383e63", "8f8d045f857a766b4cf434a139a37696cb8122eb96815ad3caf79e17bf79c628", "48e02f6d888308f64c68d9c57c13539802e52ecffbb31f8ff0e77cf99a258512"),
        "permanent_regime": ("2bfa1a13e09e002b1ff99d5979764916594e04a5d5da1b4872727f1d5a315ab2", "ae5e9b16dda36d3e141c1dc4f86d36097fbf85b6938a50b1769614c4cb3b306d", "b323855d0c5ad6ffbed553553a463e4383b0df274007cb2ea5e726721011dbcd"),
        "ambiguous_multi": ("98b088844694a18df47b353ee9dc8c83e658b488edeee16256f49d0844a4cfcf", "154d94ce6bfc18eb866c3a5453df64abc083ce359195b4c790b71f207d417d37", "e753f183917e8403d6c097db7037d9fd01ba6574d70acf377e2a85af66cf0624"),
    }
    assert set(snapshots) == set(STATE_CASES)
    for name, (builder, _expected) in STATE_CASES.items():
        states, transitions = score_state_case(name)
        breaking = evaluate_transform_breaking(builder())
        assert (_digest(states), _digest(transitions), _digest(breaking)) == snapshots[name]
