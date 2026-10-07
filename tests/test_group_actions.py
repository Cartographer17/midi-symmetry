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


def _without_factorized_transitions(rows: list[dict]) -> list[dict]:
    """Keep the pre-Step-11 snapshot focused on its original row contract."""
    return [
        {
            key: value
            for key, value in row.items()
            if not key.startswith(("occupy_", "continuation_"))
        }
        for row in rows
    ]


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
        "preservation_aaaa": ("b9fb6a71b01f3751109a2964134e305b49219a7f7638844dcddb71778ef25c88", "5be3ab6e970df36dae14436aa5f7cdcf9b0738c407235fa408c6da2324c0010d", "7d0908d973a83f1f6399756cc329ba8312923c92d65d685d11bebdfd77d215b7"),
        "break_aaab": ("d8cf1566eb3ae6eb31e73fbba7827f371f2f97d1665b32a8917933c9110a5090", "7fc0b8ff7a7ea8f7ed511b88f40b4d1f4037d95c252f543d6c500b8065307b46", "2810d7c02a2247753298d9c2810ccc9907a4ded0ae76f59c6d1fce37d068232b"),
        "new_irregular_then_aaaa": ("66e435c3d1f4582b3cb95588ab5832a7171038feed3d603d6dbc1e75f6f2013f", "8537ef1d93690ffeaaaa8f15a0e3e3dd77140160861a167b5129ff91506a3cda", "a02063a0e4f734f8cec1fb17275776e08059aacf25f2a34d68769e5d1e4340e1"),
        "transform_sequence": ("56e7f38a5a24cb8fa0b6ac3cf0787e0470a77c8b4d80309102881dabbc0cfc10", "879ea140e455162eee397a5145f744da6a4250f2474fdc1d19d89972928262f5", "15bc5cff3d22638ffff01cfc698c89d670ce0710e2c361301478ccb332d36b5f"),
        "transform_then_repeat": ("788abbbc9a5705db180603361c7b273f207d3b0995f867ff628f812c6f6af32b", "230f258bba9d2fd5c60b654d19778e42b32d84b4c4122d76b4a71637de93b573", "c376419181d4ba0443154cabe7b8ed1c8a84b94a68ead3a97254e01dfaf22224"),
        "invert_sequence": ("75e667f394370713f4832fc9220852a65aa222366e4506d7c518e6928f1a9f3d", "80cc9e739696c33441c20746d74ea468a5875c0ece7c892bef831ba2b9a98672", "2f06cf60560681593ebb0ddb874c4d41fb99869a62aba2fcd346881c7b713aa9"),
        "rotation_to_reflection": ("bfe5edecc3ca198c785269fc3a0f68608eeb21aee4f9409cea09eb7ee6fa9f85", "31d2bf4a3cd177cde29bc5f38cbbaf6261f787bbb2e83d4af9a79994567a3b01", "3ed47ed1907ce22f9f508535f53e0e7d967568771337d40ea7d73e6cd0273421"),
        "transient_break": ("caab94675ba9842abf471333b506adc985aed92726a73dedc99f0c7a3fe60766", "8f8d045f857a766b4cf434a139a37696cb8122eb96815ad3caf79e17bf79c628", "48e02f6d888308f64c68d9c57c13539802e52ecffbb31f8ff0e77cf99a258512"),
        "permanent_regime": ("6079f0b9671ac829d825c3fa900fa4553fb45faedef1db51c7d16fa1f0f5fede", "ae5e9b16dda36d3e141c1dc4f86d36097fbf85b6938a50b1769614c4cb3b306d", "b323855d0c5ad6ffbed553553a463e4383b0df274007cb2ea5e726721011dbcd"),
        "ambiguous_multi": ("3a0384305f529701b33c540caa3156af2122a2be76745168f788100c70ab4517", "154d94ce6bfc18eb866c3a5453df64abc083ce359195b4c790b71f207d417d37", "e753f183917e8403d6c097db7037d9fd01ba6574d70acf377e2a85af66cf0624"),
    }
    assert set(snapshots) == set(STATE_CASES)
    for name, (builder, _expected) in STATE_CASES.items():
        states, transitions = score_state_case(name)
        breaking = evaluate_transform_breaking(builder())
        assert (
            _digest(states),
            _digest(_without_factorized_transitions(transitions)),
            _digest(breaking),
        ) == snapshots[name]
