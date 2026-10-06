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
        "preservation_aaaa": ("f411bea9ab6400303a62b45ba94bc189c06fcbc79e0cb8ebf04c840ed32e6e2e", "5be3ab6e970df36dae14436aa5f7cdcf9b0738c407235fa408c6da2324c0010d", "7d0908d973a83f1f6399756cc329ba8312923c92d65d685d11bebdfd77d215b7"),
        "break_aaab": ("405c5592b30a2a464049f4a0745e469463e398a4cb6129539c474496f8737dbf", "7fc0b8ff7a7ea8f7ed511b88f40b4d1f4037d95c252f543d6c500b8065307b46", "2810d7c02a2247753298d9c2810ccc9907a4ded0ae76f59c6d1fce37d068232b"),
        "new_irregular_then_aaaa": ("8e9f8020dca0a3356c0956e304730ae9c10ac2715b442f3df905408391cf64f6", "c8e809b48df0d39bd330c5f79edcd3e1c6a865fc291507fed13d65d64e08b53a", "a02063a0e4f734f8cec1fb17275776e08059aacf25f2a34d68769e5d1e4340e1"),
        "transform_sequence": ("388f6e0cb817fba239eb9305facf5d1bf217b69bcbb24b124491d14316f94523", "879ea140e455162eee397a5145f744da6a4250f2474fdc1d19d89972928262f5", "15bc5cff3d22638ffff01cfc698c89d670ce0710e2c361301478ccb332d36b5f"),
        "transform_then_repeat": ("83f186b27576b1ef77e5886fa05ca86b5f6d336756ba54d44a097124e6e3cc30", "230f258bba9d2fd5c60b654d19778e42b32d84b4c4122d76b4a71637de93b573", "c376419181d4ba0443154cabe7b8ed1c8a84b94a68ead3a97254e01dfaf22224"),
        "invert_sequence": ("c8ebe8d4584e9cd290be486e4cbf4ae36989dc7a761df4956bb9e8a26aad6c94", "80cc9e739696c33441c20746d74ea468a5875c0ece7c892bef831ba2b9a98672", "2f06cf60560681593ebb0ddb874c4d41fb99869a62aba2fcd346881c7b713aa9"),
        "rotation_to_reflection": ("2b125ccb1840d34b4bd5dba713d10b1045b25f12fc00cb8aab49501124ef408e", "45d1d09be159de66e2e215a8d1d2ebaf195b1b899a2b74480f117a07134f2248", "3ed47ed1907ce22f9f508535f53e0e7d967568771337d40ea7d73e6cd0273421"),
        "transient_break": ("ed616bb928ca12787d5d1517573bf685519b65ce9b7f065dbea0cc96fcf4fe71", "8f8d045f857a766b4cf434a139a37696cb8122eb96815ad3caf79e17bf79c628", "48e02f6d888308f64c68d9c57c13539802e52ecffbb31f8ff0e77cf99a258512"),
        "permanent_regime": ("017d5705991ddc5cb28a10472f56771a31863d2a2927e92bae73f8b0fc77cc34", "ae5e9b16dda36d3e141c1dc4f86d36097fbf85b6938a50b1769614c4cb3b306d", "b323855d0c5ad6ffbed553553a463e4383b0df274007cb2ea5e726721011dbcd"),
        "ambiguous_multi": ("4788fbafc2eb8db1dd798f40d85cc488f4ec12660a0d88f616dece0b978b34cb", "154d94ce6bfc18eb866c3a5453df64abc083ce359195b4c790b71f207d417d37", "e753f183917e8403d6c097db7037d9fd01ba6574d70acf377e2a85af66cf0624"),
    }
    assert set(snapshots) == set(STATE_CASES)
    for name, (builder, _expected) in STATE_CASES.items():
        states, transitions = score_state_case(name)
        breaking = evaluate_transform_breaking(builder())
        assert (_digest(states), _digest(transitions), _digest(breaking)) == snapshots[name]
