"""Read the one card held up to the camera with the shared InnerSight model."""

from pathlib import Path

import cv2
import numpy as np
import onnxruntime as ort

from innersight.cards import RANKS, Box, Detection
from innersight.errors import InnerSightError

DEFAULT_WEIGHTS_FILE = Path("mobile/assets/models/card.onnx")


def letterbox(image_bgr: np.ndarray, size: int) -> tuple[np.ndarray, float, int, int]:
    """Match the square RGB input and padding in mobile/lib/src/frame_prep.dart."""
    h, w = image_bgr.shape[:2]
    scale = size / max(w, h)
    width, height = max(1, int(w * scale + 0.5)), max(1, int(h * scale + 0.5))
    left, top = (size - width) // 2, (size - height) // 2
    rgb = np.full((size, size, 3), 114, dtype=np.uint8)
    resized = cv2.resize(image_bgr, (width, height))
    rgb[top : top + height, left : left + width] = resized[:, :, ::-1]
    return rgb, scale, left, top


class OnnxCardDetector:
    def __init__(self, weights_path: Path, min_confidence: float) -> None:
        options = ort.SessionOptions()
        options.intra_op_num_threads = 4
        self._session = ort.InferenceSession(
            str(weights_path), options, providers=["CPUExecutionProvider"]
        )
        (image,) = self._session.get_inputs()
        (card,) = self._session.get_outputs()
        self._size = image.shape[-1]
        if image.shape != [1, 3, self._size, self._size] or card.shape != [1, 4 + len(RANKS)]:
            raise InnerSightError(f"Unexpected card model shape in {weights_path}")
        self._input = image.name
        self._min_confidence = min_confidence

    def detect(self, frame_bgr: np.ndarray) -> list[Detection]:
        rgb, scale, left, top = letterbox(frame_bgr, self._size)
        image = rgb.transpose(2, 0, 1)[None].astype(np.float32) / 255
        (output,) = self._session.run(None, {self._input: image})
        result = output[0]
        rank = int(result[4:].argmax())
        score = float(result[4 + rank])
        if score < self._min_confidence or not np.isfinite(result).all():
            return []
        cx, cy, width, height = map(float, result[:4])
        h, w = frame_bgr.shape[:2]
        box = Box(
            max(0, round((cx - left - width / 2) / scale)),
            max(0, round((cy - top - height / 2) / scale)),
            min(w, round((cx - left + width / 2) / scale)),
            min(h, round((cy - top + height / 2) / scale)),
        )
        if box.x1 >= box.x2 or box.y1 >= box.y2:
            return []
        return [Detection(rank=RANKS[rank], confidence=score, box=box)]
