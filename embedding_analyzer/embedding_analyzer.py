"""Smaug AI image detector wrapper."""

import math

import torch
from huggingface_hub.utils import disable_progress_bars
from PIL import Image, ImageOps
from sentence_transformers import SentenceTransformer
from transformers.utils import logging as hf_logging

CROP, SIDE, BUDGET = 528, 576, 140

torch.set_num_threads(8)

def views(img, crops=3):
    """Prepare one center crop or three long-axis crops for inference."""
    if crops not in (1, 3):
        raise ValueError('crops must be 1 or 3')

    img = ImageOps.exif_transpose(img).convert('RGB')
    width, height = img.size
    if min(width, height) > SIDE:
        scale = SIDE / min(width, height)
        img = img.resize((round(width * scale), round(height * scale)), Image.LANCZOS)
    elif min(width, height) < CROP:
        scale = CROP / min(width, height)
        img = img.resize((math.ceil(width * scale), math.ceil(height * scale)), Image.BICUBIC)

    width, height = img.size
    cx, cy = (width - CROP) // 2, (height - CROP) // 2
    if crops == 1:
        return [img.crop((cx, cy, cx + CROP, cy + CROP))]
    if width >= height:
        return [img.crop((x, cy, x + CROP, cy + CROP)) for x in (0, cx, width - CROP)]
    return [img.crop((cx, y, cx + CROP, y + CROP)) for y in (0, cy, height - CROP)]


class EmbeddingAnalyzer:
    def __init__(self, sentence_transformer):
        self.st = sentence_transformer
        image_processor = self.st[0].processor.image_processor
        image_processor.max_soft_tokens = image_processor.image_seq_length = BUDGET

    @torch.no_grad()
    def __call__(self, images, crops=3, batch_size=16):
        if crops not in (1, 3):
            raise ValueError('crops must be 1 or 3')

        single = not isinstance(images, (list, tuple))
        image_list = [
            Image.open(item) if isinstance(item, str) else item
            for item in ([images] if single else images)
        ]
        image_views = [view for image in image_list for view in views(image, crops)]
        model_inputs = [{'image': view} for view in image_views]
        logits = self.st.encode(
            model_inputs,
            batch_size=batch_size,
            convert_to_tensor=True,
        ).float().view(len(image_list), crops)
        probabilities = torch.sigmoid(logits.mean(1)).tolist()
        return probabilities[0] if single else probabilities


def from_pretrained(
    name_or_path='abacusai/Smaug-AI-Image-Detector',
    device=None,
):
    """Load and return the detector, with model-loading progress disabled."""
    disable_progress_bars()
    hf_logging.disable_progress_bar()
    hf_logging.set_verbosity_error()

    if device is None:
        device = (
            'cuda' if torch.cuda.is_available()
            else 'mps' if torch.backends.mps.is_available()
            else 'cpu'
        )

    sentence_transformer = SentenceTransformer(
        name_or_path,
        device=device,
        config_kwargs={'audio_config': None},
        model_kwargs={
            'torch_dtype': torch.bfloat16 if device == 'cuda' else torch.float32,
        },
    )
    return EmbeddingAnalyzer(sentence_transformer)


def embedding_analyze(image_path):
    """Load the detector, analyze an image, and return its AI score."""
    detector = from_pretrained()
    return detector(image_path)
