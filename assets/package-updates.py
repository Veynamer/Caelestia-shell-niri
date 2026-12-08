#!/usr/bin/env python3
"""Query AUR/Flatpak updates and apply explicitly selected Flatpak updates."""
import argparse
import json
import os
import re
import subprocess
import sys

ENV = dict(os.environ, LC_ALL='C', LANG='C', TERM='dumb', NO_COLOR='1')
REF = re.compile(r'^(app|runtime)/[A-Za-z0-9_.-]+/[A-Za-z0-9_-]+/[A-Za-z0-9_.-]+$')


def run(args, timeout=120, allowed=(0,)):
    result = subprocess.run(args, env=ENV, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=timeout)
    if result.returncode not in allowed:
        raise RuntimeError(f'{args[0]}: ' + (result.stderr or result.stdout or f'exit {result.returncode}').strip()[-6000:])
    return result


def aur_updates():
    result = run(['paru', '-Qua', '--color', 'never'], allowed=(0, 1))
    # pacman/paru may return 1 for an empty query. Network errors must remain errors.
    if result.returncode and (result.stderr.strip() or result.stdout.strip()):
        raise RuntimeError((result.stderr or result.stdout).strip())
    updates = []
    for line in result.stdout.splitlines():
        match = re.fullmatch(r'([A-Za-z0-9@_.+:-]+)\s+(\S+)\s+->\s+(\S+)', line.strip())
        if not match:
            raise ValueError('Unexpected paru response: ' + line[:250])
        updates.append(dict(name=match[1], current=match[2], available=match[3]))
    return dict(updates=updates, warning=result.stderr.strip())


def scope_args(scope):
    if scope == 'user':
        return ['--user']
    if scope == 'system':
        return ['--system']
    if not re.fullmatch(r'[A-Za-z0-9_][A-Za-z0-9_.-]*', scope):
        raise ValueError('Invalid Flatpak installation')
    return ['--installation=' + scope]


def table(text, columns):
    for line in text.splitlines():
        if not line.strip():
            continue
        row = line.split('\t')
        if len(row) != columns:
            raise ValueError('Unexpected Flatpak response: ' + line[:250])
        yield row


def flatpak_updates():
    installed = {}
    for kind in ('app', 'runtime'):
        output = run(['flatpak', 'list', '--' + kind,
                      '--columns=ref,version,active,origin,installation,name']).stdout
        for ref, version, commit, origin, scope, name in table(output, 6):
            # flatpak list prints ID/arch/branch; remote-ls prints kind/ID/arch/branch.
            ref = ref if ref.startswith(kind + '/') else kind + '/' + ref
            if not REF.fullmatch(ref):
                raise ValueError('Invalid installed Flatpak ref')
            scope_args(scope)
            installed[scope, ref] = dict(version=version, commit=commit, origin=origin, name=name)
    updates, warnings, errors = [], [], []
    for scope in sorted({key[0] for key in installed}):
        try:
            result = run(['flatpak', 'remote-ls', *scope_args(scope), '--updates',
                          '--columns=ref,name,version,origin,commit'])
            if result.stderr.strip():
                warnings.append(result.stderr.strip())
            for ref, name, version, origin, commit in table(result.stdout, 5):
                local = installed.get((scope, ref))
                if not local or local['origin'] != origin:
                    continue
                updates.append(dict(ref=ref, scope=scope, origin=origin, name=name or local['name'] or ref,
                                    current=local['version'] or local['commit'][:12] or '—',
                                    available=version or commit[:12] or '—',
                                    currentCommit=local['commit'][:12], availableCommit=commit[:12]))
        except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
            errors.append(f'{scope}: {error}')
    return dict(updates=updates, warning='\n'.join(warnings), error='\n'.join(errors))


def update_flatpaks(request):
    if not isinstance(request, list) or not request:
        raise ValueError('Select at least one Flatpak update')
    keys = set()
    for item in request:
        if not isinstance(item, dict) or set(item) != {'ref', 'scope'} or not isinstance(item['ref'], str) or not REF.fullmatch(item['ref']):
            raise ValueError('Invalid Flatpak update selection')
        if not isinstance(item['scope'], str):
            raise ValueError('Invalid installation')
        scope_args(item['scope'])
        keys.add((item['scope'], item['ref']))
    fresh = flatpak_updates()
    # Incomplete checks cannot silently turn into successful updates.
    if fresh['error']:
        raise RuntimeError(fresh['error'])
    pending = {(item['scope'], item['ref']) for item in fresh['updates']}
    selected = keys & pending
    completed, failures = [], []
    for scope in sorted({scope for scope, ref in selected}):
        refs = sorted(ref for owner, ref in selected if owner == scope)
        try:
            run(['flatpak', 'update', *scope_args(scope), '--noninteractive', '--assumeyes', *refs], timeout=1800)
            completed.extend(refs)
        except (OSError, RuntimeError, subprocess.SubprocessError) as error:
            failures.append(f'{scope}: {error}')
    # Re-query even after a partial failure: some transactions may have completed.
    result = flatpak_updates()
    return result | dict(completed=len(completed), skipped=len(keys - pending),
                         error='\n'.join(filter(None, [*failures, result['error']])))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['aur', 'flatpak', 'update-flatpak'])
    parser.add_argument('selection', nargs='?', default='[]')
    args = parser.parse_args()
    try:
        if args.action == 'aur':
            result = aur_updates()
        elif args.action == 'flatpak':
            result = flatpak_updates()
        else:
            result = update_flatpaks(json.loads(args.selection))
        print(json.dumps(result))
        return 1 if result.get('error') else 0
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        print(json.dumps(dict(error=str(error))))
        return 1


if __name__ == '__main__':
    sys.exit(main())
