import os
import shutil
import math

# Automatically get the directory where this script is located
script_path = os.path.abspath(__file__)
script_name = os.path.basename(script_path)
current_dir = os.path.dirname(script_path)

dir1 = os.path.join(current_dir, "part1")
dir2 = os.path.join(current_dir, "part2")

os.makedirs(dir1, exist_ok=True)
os.makedirs(dir2, exist_ok=True)

# Get all files in the current directory, excluding the script itself
files = [
    f for f in os.listdir(current_dir)
    if os.path.isfile(os.path.join(current_dir, f)) and f != script_name
]
files.sort()

half = math.ceil(len(files) / 2)

for i, file_name in enumerate(files):
    src_path = os.path.join(current_dir, file_name)
    if i < half:
        shutil.move(src_path, os.path.join(dir1, file_name))
    else:
        shutil.move(src_path, os.path.join(dir2, file_name))

print(f"Moved {len(files)} files into 'part1' and 'part2' inside {current_dir}.")
