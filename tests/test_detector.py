from pathlib import Path

import numpy as np
from onnx import TensorProto, helper, numpy_helper, save

from innersight.cards import RANKS, Box, Detection
from innersight.detector import OnnxCardDetector


def test_detector_unpads_the_box_and_rejects_a_weak_reading(tmp_path: Path) -> None:
    result = np.zeros((1, 4 + len(RANKS)), dtype=np.float32)
    result[0, :4] = [140, 150, 50, 80]
    result[0, 4 + RANKS.index("7")] = 0.75
    graph = helper.make_graph(
        [helper.make_node("Constant", [], ["card"], value=numpy_helper.from_array(result))],
        "test",
        [helper.make_tensor_value_info("image", TensorProto.FLOAT, [1, 3, 320, 320])],
        [helper.make_tensor_value_info("card", TensorProto.FLOAT, [1, 4 + len(RANKS)])],
    )
    model = helper.make_model(graph, opset_imports=[helper.make_opsetid("", 17)], ir_version=8)
    path = tmp_path / "card.onnx"
    save(model, path)
    image = np.zeros((640, 480, 3), dtype=np.uint8)
    assert OnnxCardDetector(path, 0.75).detect(image) == [
        Detection(rank="7", confidence=0.75, box=Box(150, 220, 250, 380))
    ]
    assert OnnxCardDetector(path, 0.76).detect(image) == []
