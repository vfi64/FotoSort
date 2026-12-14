#!/usr/bin/env python3
"""Exercise the actual importer and controller in a disposable workspace."""
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

binary = Path(sys.argv[1]).resolve()
with tempfile.TemporaryDirectory(prefix='FotoSort-period-test-') as scratch:
    scratch = Path(scratch).resolve()
    source, target = scratch/'source', scratch/'target'
    source.mkdir(); target.mkdir()
    begin, end = '2020-07-14', '2021-07-14'
    files = ('20200713.jpg','20200714.jpg','20210714.jpg','20210715.jpg','undated.jpg')
    for i, name in enumerate(files):
        file = source / name
        file.write_text(f'FotoSort date fixture {i}')
        os.utime(file, (946684800, 946684800))
    original = {x.name: x.read_bytes() for x in source.iterdir()}
    selection = {'name':'Reise','start':begin,'end':end}
    plan_path = scratch/'plan.json'
    def run(*cmd, success=True):
        process = subprocess.run([binary, *map(str, cmd)], capture_output=True, text=True)
        if (process.returncode == 0) != success:
            raise AssertionError(process.stderr or process.stdout)
        return process
    folder = target / selection['name']
    folder.mkdir()
    already = folder / '2020/07-14/Bestand.jpg'
    already.parent.mkdir(parents=True)
    already.write_text('existing workspace media')
    outside = folder / '2021/07-15/Ausserhalb.jpg'
    outside.parent.mkdir(parents=True)
    outside.write_text('out-of-range workspace media')
    before = sorted(path.relative_to(folder) for path in folder.rglob('*'))
    run('analyze-period',source,folder,json.dumps(selection),plan_path)
    plan = json.loads(plan_path.read_text())
    assert plan['period'] == selection and plan['outside'] == 3
    assert [x['day'] for x in plan['entries']] == [begin, end]
    assert sorted(path.relative_to(folder) for path in folder.rglob('*')) == before
    invalid = scratch/'stale-plan.json'
    broken = dict(plan)
    broken['entries'] = [dict(plan['entries'][0], day='2021-07-15')]
    invalid.write_text(json.dumps(broken))
    run('execute',invalid,success=False)
    assert sorted(path.relative_to(folder) for path in folder.rglob('*')) == before, 'invalid plan must not create a project'
    run('execute',plan_path)
    run('execute',plan_path)
    assert sorted(str(x.relative_to(folder)) for x in folder.rglob('*.jpg')) == [
        '2020/07-14/20200714.jpg', '2020/07-14/Bestand.jpg', '2021/07-14/20210714.jpg', '2021/07-15/Ausserhalb.jpg']
    assert already.read_text() == 'existing workspace media' and outside.read_text() == 'out-of-range workspace media'
    run('analyze-period',source,folder,json.dumps(dict(selection,end='2021-07-15')),plan_path)
    run('execute',plan_path,success=False)
    assert json.loads((folder/'.fotosort-period.json').read_text()) == selection
    assert {x.name: x.read_bytes() for x in source.iterdir()} == original
    run('analyze-period',source,target,json.dumps(dict(selection,end='2019-01-01')),plan_path,success=False)
    run('analyze-period',source,target,json.dumps(dict(selection,name='../fremd')),plan_path,success=False)
    run('analyze-period',source,target,json.dumps(dict(selection,start='2021-02-29')),plan_path,success=False)
    vacation = target / 'Sommerurlaub'
    vacation.mkdir()
    summer = {'name': vacation.name, 'start': '2021-07-14', 'end': '2021-07-15'}
    run('analyze-period', source, vacation, json.dumps(summer), plan_path)
    run('execute', plan_path)
    assert sorted(str(file.relative_to(vacation)) for file in vacation.rglob('*.jpg')) == [
        '2021/07-14/20210714.jpg', '2021/07-15/20210715.jpg',
    ]
    run('analyze',source,target,'2020',plan_path)
    run('execute',plan_path)
    assert (target/'2020/07-14/20200714.jpg').is_file() and (target/'2020/Andere-Jahre/20210714.jpg').is_file()
    # Keep adding photos to the physical day after moving it into a named folder.
    vacation_group = vacation / '2021/Sommerferien'
    vacation_group.mkdir()
    (vacation / '2021/07-14').rename(vacation_group / '07-14')
    additional = source / '20210714-zusaetzlich.jpg'
    additional.write_text('a new photo for the moved day')
    run('analyze-period', source, vacation, json.dumps(summer), plan_path)
    run('execute', plan_path)
    run('execute', plan_path)
    assert (vacation_group / '07-14' / additional.name).is_file()
    assert not (vacation / '2021/07-14').exists()
    interrupted = source / '20210715-unterbrochen.jpg'
    interrupted.write_text('a photo from a stopped import')
    run('analyze-period', source, vacation, json.dumps(summer), plan_path)
    result = subprocess.run([binary, 'execute', plan_path], capture_output=True,
                            env=dict(os.environ, FOTOSORT_TEST_CRASH='partial'), timeout=30)
    assert result.returncode == 77, result.stderr
    (vacation / '2021/07-15').rename(vacation_group / '07-15')
    run('execute', plan_path)
    assert (vacation_group / '07-15' / interrupted.name).is_file()
    assert not list(vacation.rglob('*.part')), 'recovery must clean the temporary file in the relocated day'
    another_group = vacation / '2021/Reise/07-14'
    another_group.mkdir(parents=True)
    no_destination = source / '20210714-weitere.jpg'
    no_destination.write_text('needs an unambiguous date folder')
    run('analyze-period', source, vacation, json.dumps(summer), plan_path)
    run('execute', plan_path, success=False)
    assert not list(vacation.rglob(no_destination.name))
    group = folder / '2021/Region'
    group.mkdir()
    (folder / '2021/07-14').rename(group / '07-14-Reisetag')
    direct_renamed = folder / '2020/07-14-Wanderung'
    (folder / '2020/07-14').rename(direct_renamed)
    additional.unlink()
    no_destination.unlink()
    tagged = source / '20200714-neu.jpg'
    tagged.write_text('a new photo for a renamed direct date')
    run('analyze-period', source, folder, json.dumps(selection), plan_path)
    run('execute', plan_path)
    assert (direct_renamed / tagged.name).is_file()
    assert not (folder / '2020/07-14').exists()
    (direct_renamed / tagged.name).unlink()

    if len(sys.argv) > 2:
        controller = Path(sys.argv[2]).resolve()
        export = scratch / 'export'
        export.mkdir()
        result = subprocess.run([controller, '--period-project-selftest', folder, source, target, export],
                                capture_output=True, text=True, timeout=30)
        assert result.returncode == 0, result.stderr or result.stdout
        assert 'PERIOD CONTROLLER PASS' in result.stdout, result.stdout
        exported = export / ('FotoSort-' + folder.name)
        assert sorted(str(x.relative_to(exported)) for x in exported.rglob('*.jpg')) == ['2020/07-14-Wanderung/20200714.jpg','2020/07-14-Wanderung/Bestand.jpg','2021/07-14-Region/07-14-Reisetag/20210714.jpg']
        print(result.stdout.strip())
    print('PERIOD IMPORT PASS: inclusive dates, separation, preflight, collision, original bytes, legacy year')
