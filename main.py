from metadata_analyzer.metadata_analyzer import metadata_analysis_details
from embedding_analyzer.embedding_analyzer import from_pretrained
from pathlib import Path


PATH = Path(__file__).resolve().parent / "uploaded_images"

def analyze(name, level):
    image_path = PATH / name
    if not image_path.is_file():
        raise FileNotFoundError(f"Image not found: {image_path}")
    if level == 1:
        metadata = metadata_analysis_details(image_path)
        return [metadata["detected"], None, metadata["identified_sources"]]
    elif level == 2:
        metadata = metadata_analysis_details(image_path)
        if metadata["detected"]:
            # Confirmed metadata evidence is sufficient; avoid loading the visual model.
            return [True, None, metadata["identified_sources"]]
        detector = from_pretrained()
        score = detector(str(image_path))
        return [False, score, metadata["identified_sources"]]
    else:
        raise ValueError(f"Wrong level {level}; expected 1 or 2")

if __name__ == '__main__':
    import sys
    if len(sys.argv) != 3:
        raise SystemExit("Usage: python main.py <image_name> <level>")
    name = sys.argv[1]
    level = int(sys.argv[2])
    results = analyze(name, level)
    print(results)
