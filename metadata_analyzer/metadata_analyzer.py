
import json
import re
import subprocess
from pathlib import Path
from datetime import datetime
from PIL import Image, ExifTags


# ============================================================
# SETTINGS
# ============================================================

SCRIPT_DIR = Path(__file__).resolve().parent

C2PA_TOOL = SCRIPT_DIR / "c2patool.exe"

JSON_REPORT = SCRIPT_DIR / "authenticity_report.json"
CSV_REPORT = SCRIPT_DIR / "authenticity_summary.csv"

SUPPORTED_EXTENSIONS = {
    ".jpg", ".jpeg", ".png", ".webp",
    ".tif", ".tiff", ".bmp"
}

FILE_START_BYTES = 4 * 1024 * 1024
FILE_END_BYTES = 2 * 1024 * 1024
C2PA_TIMEOUT = 30


# ============================================================
# AI TOOLS
# ============================================================

AI_TOOLS = {
    "openai": "OpenAI",
    "dall-e": "DALL-E",
    "dalle": "DALL-E",
    "chatgpt": "ChatGPT",
    "sora": "Sora",
    "midjourney": "Midjourney",
    "stable diffusion": "Stable Diffusion",
    "stablediffusion": "Stable Diffusion",
    "automatic1111": "AUTOMATIC1111",
    "comfyui": "ComfyUI",
    "fooocus": "Fooocus",
    "invokeai": "InvokeAI",
    "novelai": "NovelAI",
    "adobe firefly": "Adobe Firefly",
    "firefly": "Adobe Firefly",
    "imagen": "Imagen",
    "flux": "FLUX",
    "leonardo ai": "Leonardo AI",
    "ideogram": "Ideogram",
    "recraft": "Recraft",
    "generative fill": "Generative Fill",
    "generative expand": "Generative Expand",
}

GENERATION_MARKERS = [
    "trainedalgorithmicmedia",
    "algorithmicmedia",
    "text-to-image",
    "text2image",
    "txt2img",
    "text to image",
    "generated image",
    "ai generated",
    "generation prompt",
    "diffusion model",
]

EDITING_MARKERS = [
    "compositewithtrainedalgorithmicmedia",
    "generative fill",
    "generative expand",
    "generative erase",
    "generative remove",
    "generative replace",
    "generative edit",
    "ai edited",
    "edited with ai",
    "image-to-image",
    "image to image",
    "img2img",
    "inpainting",
    "outpainting",
    "content-aware fill",
    "content aware fill",
    "ai enhancement",
    "ai upscaling",
    "ai upscale",
    "background replacement",
]

GENERATION_PARAMETERS = [
    "negative prompt",
    "positive prompt",
    "steps:",
    "sampler:",
    "cfg scale",
    "seed:",
    "model hash",
    "denoising strength",
    "clip skip",
    "controlnet",
    "adetailer",
    "hires upscale",
]

EDITING_SOFTWARE = {
    "photoshop": "Adobe Photoshop",
    "lightroom": "Adobe Lightroom",
    "gimp": "GIMP",
    "affinity photo": "Affinity Photo",
    "capture one": "Capture One",
    "darktable": "Darktable",
    "pixelmator": "Pixelmator",
    "snapseed": "Snapseed",
    "paint.net": "Paint.NET",
}

CAMERA_EXIF_FIELDS = [
    "Make",
    "Model",
    "LensModel",
    "LensMake",
    "DateTimeOriginal",
    "DateTimeDigitized",
    "ExposureTime",
    "FNumber",
    "ISOSpeedRatings",
    "PhotographicSensitivity",
    "FocalLength",
    "Flash",
    "WhiteBalance",
]

C2PA_AI_SOURCE_TYPES = [
    "trainedalgorithmicmedia",
    "compositewithtrainedalgorithmicmedia",
    "algorithmicmedia",
]


# ============================================================
# HELPERS
# ============================================================

def safe_string(value):
    if value is None:
        return ""   
    if isinstance(value, bytes):
        return value.decode("utf-8", errors="replace")  
    if isinstance(value, (dict, list, tuple)):
        return json.dumps(
            value,
            ensure_ascii=False,
            default=str
    )   
    return str(value)   

def normalize(value):
    return safe_string(value).lower().strip()   

def flatten_dict(data, prefix=""):
    result = [] 
    if not isinstance(data, dict):
        return result   
    for key, value in data.items():
        full_key = (
            f"{prefix}.{key}" if prefix else str(key)
        )   
        if isinstance(value, dict):
            result.extend(flatten_dict(value, full_key))    
        elif isinstance(value, (list, tuple)):
            for index, item in enumerate(value):
                if isinstance(item, dict):
                    result.extend(
                        flatten_dict(item, f"{full_key}[{index}]")
                    )
                else:
                    result.append((
                        f"{full_key}[{index}]",
                        safe_string(item)
                    ))  
        else:
            result.append((full_key, safe_string(value)))   
    return result   

def add_evidence(evidence, category, strength, source, description):
    item = {
        "category": category,
        "strength": strength,
        "source": source,
        "description": description,
    }   
    if item not in evidence:
        evidence.append(item)   

def find_markers(text, marker_dictionary):
    text = normalize(text)  
    return [
        (marker, name)
        for marker, name in marker_dictionary.items()
        if marker in text
    ]   
    # ============================================================
    # IMAGE METADATA
    # ============================================================  
def extract_metadata(file_path):
    metadata = []
    errors = [] 
    try:
        with Image.open(file_path) as img:  
            metadata.append(("Image.Format", safe_string(img.format)))
            metadata.append(("Image.Mode", safe_string(img.mode)))
            metadata.append(("Image.Size", safe_string(img.size)))  
            # Pillow image information
            for key, value in img.info.items():
                metadata.append((
                    f"Image.Info.{key}",
                    safe_string(value)
                ))  
            # EXIF
            try:
                exif = img.getexif()    
                for tag_id, value in exif.items():
                    tag_name = ExifTags.TAGS.get(
                        tag_id,
                        str(tag_id)
                    )   
                    metadata.append((
                        f"EXIF.{tag_name}",
                        safe_string(value)
                    ))  
                # GPS
                try:
                    gps = exif.get_ifd(ExifTags.IFD.GPSInfo)    
                    for tag_id, value in gps.items():
                        tag_name = ExifTags.GPSTAGS.get(
                            tag_id,
                            str(tag_id)
                        )   
                        metadata.append((
                            f"EXIF.GPS.{tag_name}",
                            safe_string(value)
                        ))  
                except Exception:
                    pass    
            except Exception as exc:
                errors.append(f"EXIF: {exc}")   
            # XMP
            try:
                if hasattr(img, "getxmp"):
                    xmp = img.getxmp()  
                    if xmp:
                        for key, value in flatten_dict(xmp):
                            metadata.append((
                                f"XMP.{key}",
                                value
                            ))  
            except Exception as exc:
                errors.append(f"XMP: {exc}")    
    except Exception as exc:
        errors.append(f"Image reading: {exc}")  
    return metadata, errors 
# ============================================================
# RAW FILE SCAN
# ============================================================  
def extract_raw_strings(file_path):
    strings = []    
    try:
        file_size = file_path.stat().st_size    
        with open(file_path, "rb") as file:
            beginning = file.read(FILE_START_BYTES) 
            ending = b""    
            if file_size > FILE_START_BYTES:
                file.seek(max(0, file_size - FILE_END_BYTES))
                ending = file.read(FILE_END_BYTES)  
        data = beginning + b"\n" + ending   
        matches = re.findall(rb"[\x20-\x7E]{5,}", data) 
        strings = [
            match.decode("ascii", errors="ignore").strip()
            for match in matches
        ]   
    except Exception:
        pass    
    return strings  
# ============================================================
# C2PA
# ============================================================  
def run_c2pa(file_path, args=None):
    if not C2PA_TOOL.exists():
        return {
            "available": False,
            "error": "c2patool.exe not found"
        }   
    command = [str(C2PA_TOOL), str(file_path)]  
    if args:
        command.extend(args)    
    try:
        result = subprocess.run(
            command,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=C2PA_TIMEOUT,
            check=False
        )   
        return {
            "available": True,
            "return_code": result.returncode,
            "stdout": result.stdout.strip(),
            "stderr": result.stderr.strip(),
        }   
    except subprocess.TimeoutExpired:
        return {
            "available": True,
            "error": "C2PA timeout"
        }   
    except Exception as exc:
        return {
        "available": True,
        "error": str(exc)
    }   

def extract_c2pa(file_path):
    result = {
        "available": C2PA_TOOL.exists(),
        "manifest": None,
        "info": None,
        "trust": None,
        "certificates": None,
        "errors": [],
    }   
    if not C2PA_TOOL.exists():
        result["errors"].append("c2patool.exe not found")
        return result   
    commands = {
        "manifest": [],
        "info": ["--info"],
        "trust": ["trust"],
        "certificates": ["--certs"],
    }   
    for name, args in commands.items():
        output = run_c2pa(file_path, args)  
        if output.get("error"):
            result["errors"].append(
                f"{name}: {output['error']}"
            )
            result[name] = output
            continue    
        stdout = output.get("stdout", "")   
        if name == "manifest" and stdout:
            try:
                result[name] = json.loads(stdout)
            except json.JSONDecodeError:
                result[name] = stdout
        else:
            result[name] = output   
    return result


    # ============================================================
    # AUTHENTICITY ANALYSIS
    # ============================================================

def analyze_authenticity(metadata, raw_strings, c2pa):
    evidence = []
    ai_tools = set()
    editing_tools = set()
    confirmed_ai_sources = set()
    ai_generation = False
    ai_editing = False
    ordinary_editing = False
    possible_raw_ai_markers = set()
    camera_fields = set()
    # --------------------------------------------------------
    # METADATA ANALYSIS
    # --------------------------------------------------------
    for key, value in metadata:
        key_lower = normalize(key)
        value_lower = normalize(value)
        combined = f"{key_lower} {value_lower}"
        # Camera evidence
        for field in CAMERA_EXIF_FIELDS:
            if field.lower() in key_lower and value_lower:
                camera_fields.add(field)
                add_evidence(
                    evidence,
                    "CAMERA_METADATA",
                    "SUPPORTING",
                    key,
                    f"Camera-related metadata: {field}."
                )
        # Only EXIF and XMP are treated as confirmed
        # metadata locations for the AI-tool rule.
        is_exif_or_xmp = (
            key_lower.startswith("exif.")
            or key_lower.startswith("xmp.")
        )
        # AI tool detection in EXIF/XMP
        if is_exif_or_xmp:
            for marker, tool_name in find_markers(
                combined, AI_TOOLS
            ):
                ai_tools.add(tool_name)
                confirmed_ai_sources.add(tool_name)
                add_evidence(
                    evidence,
                    "AI_TOOL_METADATA",
                    "STRONG",
                    key,
                    f"AI tool name found in EXIF/XMP: {tool_name}."
                )
        # AI generation markers in metadata
        if is_exif_or_xmp:
            for marker in GENERATION_MARKERS:
                if marker in combined:
                    ai_generation = True
                    add_evidence(
                        evidence,
                        "AI_GENERATION_METADATA",
                        "STRONG",
                        key,
                        f"AI generation marker found: {marker}."
                    )
        # AI editing markers in metadata
        if is_exif_or_xmp:
            for marker in EDITING_MARKERS:
                if marker in combined:
                    ai_editing = True
                    add_evidence(
                        evidence,
                        "AI_EDITING_METADATA",
                        "STRONG",
                        key,
                        f"AI editing marker found: {marker}."
                    )
        # Generation parameters
        for marker in GENERATION_PARAMETERS:
            if marker in combined:
                add_evidence(
                    evidence,
                    "AI_PARAMETERS",
                    "SUPPORTING",
                    key,
                    f"AI-related parameter: {marker}."
                )
        # Ordinary editing software
        for marker, tool_name in EDITING_SOFTWARE.items():
            if marker in combined:
                editing_tools.add(tool_name)
                ordinary_editing = True
                add_evidence(
                    evidence,
                    "EDITING_SOFTWARE",
                    "SUPPORTING",
                    key,
                    f"Editing software reference: {tool_name}."
                )
    # --------------------------------------------------------
    # C2PA ANALYSIS
    # --------------------------------------------------------
    c2pa_text = normalize(c2pa)
    # Any known AI tool in C2PA is a confirmed AI marker
    for marker, tool_name in find_markers(
        c2pa_text, AI_TOOLS
    ):
        ai_tools.add(tool_name)
        confirmed_ai_sources.add(tool_name)
        add_evidence(
            evidence,
            "C2PA_AI_TOOL",
            "STRONG",
            "C2PA",
            f"AI tool name found in C2PA: {tool_name}."
        )
    # C2PA generation source types
    for marker in C2PA_AI_SOURCE_TYPES:
        if marker in c2pa_text:
            if marker == "compositewithtrainedalgorithmicmedia":
                ai_editing = True
                add_evidence(
                    evidence,
                    "C2PA_AI_EDITING",
                    "STRONG",
                    "C2PA",
                    "C2PA indicates a composite containing "
                    "trained algorithmic media."
                )
            else:
                ai_generation = True
                add_evidence(
                    evidence,
                    "C2PA_AI_GENERATION",
                    "STRONG",
                    "C2PA",
                    f"C2PA AI source type: {marker}."
                )
    # Other C2PA generation/editing markers
    for marker in GENERATION_MARKERS:
        if marker in c2pa_text:
            ai_generation = True
            add_evidence(
                evidence,
                "C2PA_AI_GENERATION",
                "STRONG",
                "C2PA",
                f"C2PA generation marker: {marker}."
            )
    for marker in EDITING_MARKERS:
        if marker in c2pa_text:
            ai_editing = True
            add_evidence(
                evidence,
                "C2PA_AI_EDITING",
                "STRONG",
                "C2PA",
                f"C2PA editing marker: {marker}."
            )
    # --------------------------------------------------------
    # RAW FILE SCAN
    # --------------------------------------------------------
    raw_text = "\n".join(raw_strings).lower()
    for marker, tool_name in find_markers(raw_text, AI_TOOLS):
        possible_raw_ai_markers.add(tool_name)
        add_evidence(
            evidence,
            "RAW_AI_TOOL",
            "WEAK",
            "Raw file strings",
            f"Possible AI tool reference in raw data: {tool_name}."
        )
    for marker in GENERATION_MARKERS:
        if marker in raw_text:
            possible_raw_ai_markers.add(marker)
            add_evidence(
                evidence,
                "RAW_AI_GENERATION",
                "WEAK",
                "Raw file strings",
                f"Possible generation marker: {marker}."
            )
    for marker in EDITING_MARKERS:
        if marker in raw_text:
            possible_raw_ai_markers.add(marker)
            add_evidence(
                evidence,
                "RAW_AI_EDITING",
                "WEAK",
                "Raw file strings",
                f"Possible editing marker: {marker}."
            )
    # --------------------------------------------------------
    # FINAL AI CLASSIFICATION
    # --------------------------------------------------------
    # Confirmed metadata/C2PA markers automatically produce 100.
    confirmed_ai = (
        bool(confirmed_ai_sources)
        or ai_generation
        or ai_editing
    )
    if confirmed_ai:
        ai_intervention_score = 100
        ai_intervention_indicated = True
    else:
        ai_intervention_score = 0
        ai_intervention_indicated = False
    # Raw strings alone do not confirm AI intervention.
    possible_ai_marker = bool(possible_raw_ai_markers)
    if ai_generation and ai_editing:
        activity = "GENERATION_AND_EDITING"
    elif ai_generation:
        activity = "GENERATION"
    elif ai_editing:
        activity = "EDITING"
    elif confirmed_ai_sources:
        activity = "AI_TOOL_DETECTED"
    elif possible_ai_marker:
        activity = "POSSIBLE_AI_MARKER"
    else:
        activity = "NO_CONFIRMED_AI_MARKERS"
    # --------------------------------------------------------
    # CAMERA EVIDENCE
    # --------------------------------------------------------
    camera_score = min(len(camera_fields) * 15, 100)
    # --------------------------------------------------------
    # FINAL AUTHENTICITY STATUS
    # --------------------------------------------------------
    if ai_intervention_indicated:
        if ai_generation and ai_editing:
            status = "AI_GENERATED_AND_MODIFIED"
        elif ai_generation:
            status = "AI_GENERATED"
        elif ai_editing:
            status = "AI_MODIFIED"
        else:
            status = "AI_INTERVENTION_INDICATED"
    elif possible_ai_marker:
        status = "POSSIBLE_AI_INTERVENTION"
    elif ordinary_editing:
        status = "EDITED"
    elif camera_score > 0:
        status = "CAMERA_ORIGIN_INDICATED"
    else:
        status = "AUTHENTICITY_UNVERIFIED"
    if ai_intervention_indicated:
        authenticity = "AI_INTERVENTION_INDICATED"
    elif possible_ai_marker:
        authenticity = "POSSIBLE_AI_INTERVENTION"
    elif camera_score > 0:
        authenticity = "CAMERA_ORIGIN_INDICATED"
    else:
        authenticity = "UNVERIFIED"
    return {
        "AUTHENTICITY_STATUS": status,
        "AUTHENTICITY": authenticity,
        "AI_INTERVENTION_INDICATED": ai_intervention_indicated,
        "AI_ACTIVITY": activity,
        "AI_GENERATED": ai_generation,
        "AI_MODIFIED": ai_editing,
        "AI_INTERVENTION_SCORE": ai_intervention_score,
        "CAMERA_ORIGIN_SCORE": camera_score,
        "AI_TOOLS": sorted(ai_tools),
        "CONFIRMED_AI_SOURCES": sorted(confirmed_ai_sources),
        "POSSIBLE_RAW_AI_MARKERS": sorted(
            possible_raw_ai_markers
        ),
        "CAMERA_METADATA_FIELDS": sorted(camera_fields),
        "EDITING_TOOLS": sorted(editing_tools),
        "EVIDENCE": evidence,
    }
# ============================================================
# SCAN FILE
# ============================================================
def scan_file(file_path):
    metadata, errors = extract_metadata(file_path)
    raw_strings = extract_raw_strings(file_path)
    c2pa = extract_c2pa(file_path)
    analysis = analyze_authenticity(
        metadata,
        raw_strings,
        c2pa
    )
    return {
        #"file": str(file_path),
        #"file_name": file_path.name,
        #"file_size": file_path.stat().st_size,
        #"last_modified": datetime.fromtimestamp(
        #    file_path.stat().st_mtime
        #).isoformat(),
        **analysis,
        "METADATA": [
            {"key": key, "value": value}
            for key, value in metadata
        ],
        "METADATA_ERRORS": errors,
        "C2PA": c2pa,
        #"RAW_STRINGS_COUNT": len(raw_strings),
    }

def metadata_analysis_details(image_path) -> dict:
    """Return the metadata analysis result for one image.

    Args:
        image_path: A string or pathlib.Path for one supported image file.

    Raises:
        FileNotFoundError: If the image path does not exist.
        ValueError: If the path is not a file or has an unsupported extension.
    """
    path = Path(image_path).expanduser()
    if not path.is_absolute():
        path = path.resolve()

    if not path.exists():
        raise FileNotFoundError(f"Image does not exist: {path}")
    if not path.is_file():
        raise ValueError(f"Expected an image file, got: {path}")
    if path.suffix.lower() not in SUPPORTED_EXTENSIONS:
        supported = ", ".join(sorted(SUPPORTED_EXTENSIONS))
        raise ValueError(
            f"Unsupported image extension '{path.suffix}'. Supported: {supported}"
        )

    result = scan_file(path)
    return {
        "detected": bool(result.get("AI_INTERVENTION_INDICATED", False)),
        # Return the literal AI tool/source names found in confirmed metadata.
        # These may name a provider or tool rather than an exact model version.
        "identified_sources": result.get("CONFIRMED_AI_SOURCES", []),
    }


def metadata_analyze(image_path) -> bool:
    """Return whether AI intervention was detected in one image."""
    return metadata_analysis_details(image_path)["detected"]


