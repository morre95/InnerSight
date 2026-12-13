import json
from pathlib import Path

import numpy as np
import torch

from innersight.cards import RANKS, Box
from innersight.dataset import CardDataset, LabeledCard
from training.frames import load_frames


def test_training_uses_only_guided_bursts_and_letterboxes_the_card(tmp_path: Path) -> None:
    data = CardDataset(tmp_path)
    image = np.full((100, 200, 3), (0, 0, 255), dtype=np.uint8)
    card = LabeledCard("7", Box(50, 20, 150, 80))
    data.write_example("train", "red_7_p0_f0", image, [card])
    data.write_example("train", "background_p0_f0", image, [])
    data.write_example("train", "red_7_inbox_123", image, [card])
    data.write_example("train", "red_7_p0_f0_turned", image, [card])
    data.write_example("valid", "red_7_p5_f0", image, [card])

    frames = load_frames([tmp_path], "train", size=64)
    assert sorted(frames.ranks.tolist()) == [-1, 7]
    index = frames.ranks.tolist().index(7)
    assert frames.images.shape == (2, 3, 64, 64)
    assert frames.images[index, :, 32, 32].tolist() == [254, 0, 0]
    assert frames.images[index, :, 0, 0].tolist() == [114, 114, 114]
    torch.testing.assert_close(frames.boxes[index], torch.tensor([0.5, 0.5, 0.5, 0.3]))


def test_training_exports_one_box_and_rank_scores_in_mobile_pixels(tmp_path: Path) -> None:
    import onnxruntime as ort

    from training.frames import Frames
    from training.train import export, train

    torch.set_num_threads(2)
    frames = Frames(
        torch.randint(0, 256, (4, 3, 64, 64), dtype=torch.uint8),
        torch.tensor([7, 7, 7, -1]),
        torch.tensor([[0.5, 0.5, 0.4, 0.6]] * 3 + [[0.0] * 4]),
    )
    model = train(frames, epochs=1, batch_size=4)
    export(model, tmp_path)
    config = json.loads((tmp_path / "model_config.json").read_text())
    assert config["ranks"] == list(RANKS)
    assert config["input_size"] == 64
    assert config["output_shape"] == [1, 22]
    session = ort.InferenceSession(str(tmp_path / "card.onnx"), providers=["CPUExecutionProvider"])
    image = frames.images[:1].float() / 255
    (result,) = session.run(None, {"image": image.numpy()})
    assert result.shape == (1, 22)
    assert np.all((result[:, :4] >= 0) & (result[:, :4] <= 64))
    assert 0 < result[:, 4:].sum() <= 1
    np.testing.assert_allclose(result, model(image).detach().numpy(), atol=1e-4)


def test_collected_examples_are_opt_in_and_cannot_pull_in_validation(tmp_path: Path) -> None:
    data = CardDataset(tmp_path)
    image = np.zeros((100, 100, 3), dtype=np.uint8)
    card = LabeledCard("skip", Box(5, 5, 80, 90))
    data.write_example("train", "red_skip_inbox_123", image, [card])
    data.write_example("train", "red_skip_game_456_r1", image, [card])
    data.write_example("valid", "red_skip_inbox_789", image, [card])
    frames = load_frames([tmp_path], "train", size=64, include_collected=True)
    assert frames.ranks.tolist() == [10, 10]


def test_training_keeps_the_whole_tilted_card_inside_its_box_and_frame() -> None:
    from training.frames import Frames
    from training.train import augment

    # A tall red card on black. Its box becomes nearly square at a large tilt.
    images = torch.zeros((32, 3, 96, 96), dtype=torch.uint8)
    images[:, 0, 12:84, 36:60] = 255
    frames = Frames(images, torch.full((32,), 7), torch.tensor([[0.5, 0.5, 0.25, 0.75]] * 32))
    with torch.random.fork_rng(devices=[]):
        torch.random.default_generator.manual_seed(42)
        batch = augment(frames)

    assert (batch.boxes[:, 2] > 0.8 * batch.boxes[:, 3]).any()
    for image, box in zip(batch.images, batch.boxes, strict=True):
        cx, cy, width, height = (box * 96).tolist()
        assert 0 <= cx - width / 2 < cx + width / 2 <= 96
        assert 0 <= cy - height / 2 < cy + height / 2 <= 96
        # Check the label against the visible pixels, allowing for blur at the edges.
        y, x = torch.where(image[0] - image[1] > 0.35)
        assert x.numel() > 0
        assert (x + 0.5 - cx).abs().max() <= width / 2 + 3
        assert (y + 0.5 - cy).abs().max() <= height / 2 + 3
