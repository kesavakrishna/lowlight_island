"""Turns every WAV in the game's sounds into an OGG a tenth of its size, and removes the WAV.

Run it from the game folder after process.mjs has cut new recordings:  python audio/tools/compress.py     (needs ffmpeg)
Then open the project once, so that Godot imports the new files.
"""
import os
import subprocess

AUDIO = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
LONG = 20   # seconds: from here on it is a bed of wind or rain, where nobody can hear the difference


def compress(wav):
    ogg = wav[:-4] + '.ogg'
    seconds = float(subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', wav], capture_output=True, check=True).stdout)
    quality = 4 if seconds > LONG else 6
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', wav, '-c:a', 'libvorbis', '-q:a', str(quality), '-map_metadata', '-1',
                    '-fflags', '+bitexact', '-flags:a', '+bitexact', ogg], check=True)
    for old in (wav, wav + '.import'):
        if os.path.exists(old):
            os.remove(old)
    return os.path.getsize(ogg)


if __name__ == '__main__':
    before = after = count = 0
    for folder, folders, files in os.walk(AUDIO):
        folders[:] = [name for name in folders if name not in ('raw', 'tools')]   # raw/ holds the originals
        for name in files:
            if name.endswith('.wav'):
                wav = os.path.join(folder, name)
                before += os.path.getsize(wav)
                after += compress(wav)
                count += 1
    print(f'{count} sounds: {before / 1e6:.0f} MB became {after / 1e6:.0f} MB')
