"""Exercise the production video exporter with synthetic picture and sound."""
from pathlib import Path
import subprocess
import tempfile
import os
from test_tree_operations import run_tree_operations

def run_edit_workflow(viewer, ffmpeg):
    with tempfile.TemporaryDirectory(prefix="FotoSort-video-test-") as directory:
        root=Path(directory)
        source=root/"source.mp4"
        subprocess.run([str(ffmpeg),"-v","error","-nostdin","-f","lavfi","-i","color=c=red:s=654x980:r=30:d=4",
                        "-f","lavfi","-i","color=c=blue:s=654x980:r=30:d=4","-f","lavfi","-i","sine=frequency=440:duration=4",
                        "-filter_complex","[0:v][1:v]hstack=inputs=2[v]","-map","[v]","-map","2:a","-c:v","h264_videotoolbox","-b:v","1000k","-c:a","aac",str(source)],check=True,capture_output=True,timeout=60)
        results=[]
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
