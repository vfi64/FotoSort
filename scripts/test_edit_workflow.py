"""Exercise the production video exporter with synthetic picture and sound."""
from pathlib import Path
import subprocess
import tempfile
import os
from test_tree_operations import run_tree_operations

def check_conversion_audio(viewer, ffmpeg, root):
    normal = root / "readable-audio.mov"
    subprocess.run([str(ffmpeg), "-v", "error", "-f", "lavfi", "-i", "testsrc2=s=128x96:r=25:d=1",
                    "-f", "lavfi", "-i", "sine=f=440:d=1", "-f", "lavfi", "-i", "sine=f=880:d=1",
                    "-map", "0:v", "-map", "1:a", "-map", "2:a", "-c:v", "h264_videotoolbox",
                    "-c:a:0", "aac", "-c:a:1", "pcm_s16le", str(normal)], check=True, timeout=30)
    raw = normal.read_bytes()
    if raw.count(b"sowt") != 1:
        raise RuntimeError("Expected one synthetic PCM sample description")
    mixed = root / "mixed-audio.mov"
    mixed.write_bytes(raw.replace(b"sowt", b"apac"))
    unreadable = root / "unreadable-audio.mov"
    subprocess.run([str(ffmpeg), "-v", "error", "-i", str(normal), "-map", "0:v", "-map", "0:a:1",
                    "-c", "copy", str(unreadable)], check=True, timeout=30)
    raw = unreadable.read_bytes()
    if raw.count(b"sowt") != 1:
        raise RuntimeError("Expected one PCM sample description in single-track fixture")
    unreadable.write_bytes(raw.replace(b"sowt", b"apac"))

    for clip, count, skipped in ((normal, 2, ""), (mixed, 1, "SKIPPED AUDIO: 0:2 (apac)"),
                                 (unreadable, 0, "")):
        original = clip.read_bytes()
        destination = root / clip.stem
        destination.mkdir()
        result = subprocess.run([str(viewer), "--conversion-selftest", str(clip), str(destination)],
                                capture_output=True, text=True, timeout=30)
        files = list(destination.glob("*.mp4"))
        if clip.read_bytes() != original:
            raise RuntimeError("The conversion modified its source")
        if count == 0:
            message = result.stdout + result.stderr
            if result.returncode == 0 or files or not any(
                text in message for text in ("Keine Tonspur ist lesbar", "No audio track can be read")
            ):
                raise RuntimeError(message)
            continue
        notices = [line for line in result.stdout.splitlines() if line.startswith("SKIPPED AUDIO:")]
        if result.returncode or len(files) != 1 or notices != ([skipped] if skipped else []):
            raise RuntimeError(result.stdout + result.stderr)
        base = [str(ffmpeg), "-v", "error", "-i", str(files[0])]
        subprocess.run(base + ["-map", "0:v:0", "-map", f"0:a:{count - 1}", "-f", "null", "-"],
                       check=True, capture_output=True, timeout=30)
        extra = subprocess.run(base + ["-map", f"0:a:{count}", "-f", "null", "-"],
                               capture_output=True, timeout=30)
        if extra.returncode == 0:
            raise RuntimeError(f"Expected exactly {count} audio tracks in {files[0].name}")
    return "MP4 AUDIO FALLBACK PASS: intact multitrack export, one omitted track, all audio unreadable\n"


def run_edit_workflow(viewer, ffmpeg):
    with tempfile.TemporaryDirectory(prefix="FotoSort-video-test-") as directory:
        root=Path(directory)
        source=root/"source.mp4"
        subprocess.run([str(ffmpeg),"-v","error","-nostdin","-f","lavfi","-i","color=c=red:s=654x980:r=30:d=4",
                        "-f","lavfi","-i","color=c=blue:s=654x980:r=30:d=4","-f","lavfi","-i","sine=frequency=440:duration=4",
                        "-filter_complex","[0:v][1:v]hstack=inputs=2[v]","-map","[v]","-map","2:a","-c:v","h264_videotoolbox","-b:v","1000k","-c:a","aac",str(source)],check=True,capture_output=True,timeout=60)
        results=[check_conversion_audio(viewer, ffmpeg, root)]
        for suffix, turns in (("mp4", "0"),("mov", "0"),("mp4", "1")):
            output=root/("cut-"+turns+"."+suffix)
            result=subprocess.run([str(viewer),"--video-edit-selftest",str(source),str(output)],capture_output=True,text=True,timeout=90,env={**os.environ,"FOTOSORT_VIDEO_TEST_TURNS":turns})
            if result.returncode or result.stdout.splitlines().count("VIDEO EDIT SELFTEST PASS") != 1 or "FAIL" in result.stdout+result.stderr:
                raise RuntimeError(result.stdout+result.stderr)
            subprocess.run([str(ffmpeg),"-v","error","-nostdin","-i",str(output),"-map","0:v:0","-map","0:a:0","-f","null","-"],check=True,capture_output=True,timeout=60)
            results.append(result.stdout)
        short_mp4 = root / "short-mp4.mp4"
        unrotated = root / "short-base.mp4"
        short_mov = root / "short-mov.mov"
        for encoder, output in (("h264_videotoolbox", short_mp4), ("hevc_videotoolbox", unrotated)):
            subprocess.run([str(ffmpeg), "-v", "error", "-nostdin", "-f", "lavfi", "-i",
                            "testsrc2=size=128x96:rate=30:duration=1.44", "-c:v", encoder,
                            "-b:v", "400k", "-metadata", "creation_time=2025-01-02T10:00:00Z",
                            str(output)], check=True, capture_output=True, timeout=60)
        subprocess.run([str(ffmpeg), "-v", "error", "-nostdin", "-display_rotation", "90", "-i", str(unrotated),
                        "-c", "copy", "-tag:v", "hvc1", str(short_mov)], check=True, capture_output=True, timeout=60)
        orientation = run_tree_operations(viewer, "--photo-orientation-selftest", str(short_mov))
        if "VIDEO ORIENTATION PASS" not in orientation.splitlines():
            raise RuntimeError(orientation)
        results.append(orientation)
        for clip in (short_mp4, short_mov):
            test = subprocess.run([str(viewer), "--video-still-selftest", str(clip), str(root), str(ffmpeg)],
                                  capture_output=True, text=True, timeout=60)
            if test.returncode or test.stdout.splitlines().count("VIDEO STILL SELFTEST PASS") != 1:
                raise RuntimeError(test.stdout + test.stderr)
            results.append(test.stdout)

        hdr = subprocess.run([str(viewer), "--video-hdr-selftest", str(source), str(root)],
                             capture_output=True, text=True, timeout=180)
        if hdr.returncode or hdr.stdout.splitlines().count("HDR VIDEO SELFTEST PASS") != 1:
            raise RuntimeError(hdr.stdout + hdr.stderr)
        results.append(hdr.stdout)
        return "\n".join(results)+"VIDEO EDIT INTEGRATION PASS\n"

if __name__ == "__main__":
    import sys
    print(run_edit_workflow(Path(sys.argv[1]).resolve(),Path(sys.argv[2]).resolve()))
