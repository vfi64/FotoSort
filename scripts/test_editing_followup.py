"""Run native editing/layout regressions with isolated preferences and synthetic media."""
from pathlib import Path
import argparse
import hashlib
import importlib.util
import json
import os
import plistlib
import re
import subprocess
import uuid

ROOT = Path(__file__).resolve().parents[1]

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("model", type=Path)
    mode=parser.add_mutually_exclusive_group()
    mode.add_argument("--smudge", action="store_true")
    mode.add_argument("--fullscreen", action="store_true")
    args = parser.parse_args()
    folder = args.output.resolve()
    if folder.exists():
        parser.error("Choose a fresh output directory; previous evidence is retained")
    folder.mkdir(parents=True)
    spec = importlib.util.spec_from_file_location("builder", ROOT/"Prototypes/Integration/build-dmg.py")
    builder = importlib.util.module_from_spec(spec); spec.loader.exec_module(builder)
    _, sources = builder.navigation_sources()
    entry = ROOT/"Prototypes/Integration"/("SmudgeTests.swift" if args.smudge else "FullScreenTests.swift" if args.fullscreen else "EditingFollowupTests.swift")
    sources = [p for p in sources if p != ROOT/"Prototypes/Integration/Viewer/main.swift"]+[entry]
    files = []; domains = set(); prefix = "local.fotosort.editingtest."+uuid.uuid4().hex
    report = {"status":"FAIL", "target":builder.TARGET,
              "scope":"Production sources; temporary preference/log isolation; synthetic media",
              "source_sha256":{str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in sources}}
    registered_app = None
    try:
        for source in sources:
            text = source.read_text()
            def suite(match):
                domain = prefix+"."+match[1].split(".")[-1]; domains.add(domain)
                return 'UserDefaults(suiteName:"'+domain+'")'
            text = re.sub(r'UserDefaults\(suiteName:"([^"]+)"\)', suite, text)
            domain = prefix+".standard"; domains.add(domain)
            text = text.replace("UserDefaults.standard", 'UserDefaults(suiteName:"'+domain+'")!')
            text = text.replace('appendingPathComponent("Library/Logs/FotoSort")', 'appendingPathComponent("'+str(folder/"logs")+'")')
            path = folder/source.name; path.write_text(text); files.append(path)
        application = folder/"NativeEditingTest.app"
        mac = application/"Contents/MacOS"; mac.mkdir(parents=True)
        executable = mac/"EditingTest"
        (application/"Contents/Info.plist").write_bytes(plistlib.dumps({"CFBundleExecutable":"EditingTest","CFBundleIdentifier":prefix,"CFBundlePackageType":"APPL","CFBundleName":"FotoSort Native Editing Test"}))
        compiled = subprocess.run(["xcrun","swiftc","-target",builder.TARGET,"-swift-version","5","-O",*map(str,files),"-o",str(executable)],capture_output=True,text=True)
        (folder/"compile.log").write_text(compiled.stdout+compiled.stderr); compiled.check_returncode()
        argv = [str(executable),str(folder)] if args.smudge or args.fullscreen else [str(executable),str(args.model.resolve()),str(folder)]
        if args.smudge or args.fullscreen:
            stdout = folder/"app.stdout"; stderr = folder/"app.stderr"
            registered_app = application
            launched = subprocess.run(["/usr/bin/open","-n","-W","--stdout",str(stdout),"--stderr",str(stderr),str(application),"--args",*argv[1:]],capture_output=True,text=True,timeout=180)
            result = subprocess.CompletedProcess(argv,launched.returncode,stdout.read_text() if stdout.exists() else launched.stdout,stderr.read_text() if stderr.exists() else launched.stderr)
        else:
            result = subprocess.run(argv,capture_output=True,text=True,timeout=180,env=dict(os.environ))
        (folder/"result.log").write_text(result.stdout+result.stderr); print(result.stdout+result.stderr,flush=True)
        result.check_returncode()
        lines = result.stdout.splitlines()
        passes = [line for line in lines if line.startswith("PASS:")]
        expected = 31 if args.smudge else 89 if args.fullscreen else 41
        marker = "SMUDGE_REGRESSION_PASS 31" if args.smudge else "FULLSCREEN_REGRESSION_PASS 89" if args.fullscreen else "EDITING_FOLLOWUP_PASS"
        if len(passes)!=expected or len(set(passes))!=expected or not lines or lines[-1]!=marker or any(line.startswith("FAIL:") for line in lines):
            raise RuntimeError("Incomplete or invalid native test results")
        report.update(status="PASS",cases=expected,binary_sha256=hashlib.sha256(executable.read_bytes()).hexdigest())
    finally:
        (folder/"report.json").write_text(json.dumps(report,indent=2)+"\n")
        if registered_app is not None:
            lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
            cleaned = subprocess.run([lsregister, "-u", registered_app], capture_output=True, text=True, timeout=30)
            (folder/"launchservices-cleanup.log").write_text(
                f"lsregister -u exit {cleaned.returncode}\n" + cleaned.stdout + cleaned.stderr)
        for domain in domains:
            subprocess.run(["/usr/bin/defaults","delete",domain],capture_output=True)

if __name__ == "__main__":
    main()
