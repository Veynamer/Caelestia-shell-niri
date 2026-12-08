#!/usr/bin/env python3
"""Nexus niri appearance overrides. No compositor root configuration is rewritten."""
import argparse
from contextlib import contextmanager
from dataclasses import dataclass
import fcntl
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

DEFAULTS = dict(borderEnabled=True, borderWidth=1, opacity=100, cornerRadius=15,
                animationSpeed=100, blurEnabled=False, blurPasses=3, blurOffset=3,
                overviewWallpaper=False, overviewBlur=False)
RANGES = dict(borderWidth=(0, 12), opacity=(20, 100), cornerRadius=(0, 60),
              animationSpeed=(25, 300), blurPasses=(1, 5), blurOffset=(1, 10))


@dataclass
class Token:
    value: str
    start: int
    end: int
    quoted: bool = False


@dataclass
class Node:
    name: str
    args: list
    props: dict
    children: list


def tokens(text):
    """Read KDL tokens without interpreting application values or rewriting nodes."""
    result, i = [], 0
    while i < len(text):
        start = i
        if text[i] in ' \t\r\ufeff':
            i += 1
        elif text.startswith('//', i):
            i = text.find('\n', i)
            if i < 0:
                break
        elif text.startswith('/*', i):
            i += 2
            depth = 1
            while depth:
                if i >= len(text):
                    raise ValueError('Unterminated KDL comment')
                if text.startswith('/*', i):
                    depth += 1
                    i += 2
                elif text.startswith('*/', i):
                    depth -= 1
                    i += 2
                else:
                    i += 1
        elif text[i] == '\\':
            # KDL line continuation (including a trailing comment).
            end = text.find('\n', i)
            if end < 0:
                raise ValueError('Unterminated KDL continuation')
            i = end + 1
        elif text.startswith('/-', i):
            result.append(Token('/-', i, i + 2))
            i += 2
        elif text[i] in '{};\n=':
            result.append(Token(text[i], i, i + 1))
            i += 1
        elif text[i] == '"':
            i += 1
            while i < len(text):
                if text[i] == '\\':
                    i += 2
                elif text[i] == '"':
                    i += 1
                    break
                else:
                    i += 1
            # KDL supports \\u{...}, unlike JSON strings.
            encoded = re.sub(r'\\u\{([0-9a-fA-F]+)\}', lambda m: json.dumps(chr(int(m[1], 16)))[1:-1], text[start:i])
            value = json.loads(encoded.replace('\\/', '/'))
            result.append(Token(value, start, i, True))
        else:
            raw = re.match(r'r(#+)?"', text[i:])
            if raw:
                begin = i + raw.end()
                ending = '"' + (raw[1] or '')
                end = text.find(ending, begin)
                if end < 0:
                    raise ValueError('Unterminated KDL raw string')
                i = end + len(ending)
                result.append(Token(text[begin:end], start, i, True))
            else:
                while i < len(text) and text[i] not in ' \t\r\n{};=':
                    if text.startswith('//', i) or text.startswith('/*', i):
                        break
                    i += 1
                if i == start:
                    raise ValueError('Unsupported KDL syntax')
                result.append(Token(text[start:i], start, i))
    return result


def nodes(text):
    items = tokens(text)
    index = 0

    def block(nested=False):
        nonlocal index
        output = []
        while index < len(items):
            tok = items[index]
            if not tok.quoted and tok.value in ('\n', ';'):
                index += 1
                continue
            if not tok.quoted and tok.value == '}':
                if not nested:
                    raise ValueError('Unexpected closing KDL brace')
                index += 1
                return output
            disabled = not tok.quoted and tok.value == '/-'
            if disabled:
                index += 1
            if index >= len(items):
                raise ValueError('Missing KDL node')
            name = items[index].value
            index += 1
            args, props, children = [], {}, []
            while index < len(items):
                tok = items[index]
                if not tok.quoted and tok.value in ('\n', ';', '}'):
                    break
                if not tok.quoted and tok.value == '{':
                    index += 1
                    children = block(True)
                    break
                omit = not tok.quoted and tok.value == '/-'
                if omit:
                    index += 1
                    if index >= len(items):
                        raise ValueError('Missing disabled KDL value')
                    tok = items[index]
                index += 1
                if index < len(items) and not items[index].quoted and items[index].value == '=':
                    index += 1
                    if index >= len(items):
                        raise ValueError('Missing KDL property value')
                    if not omit:
                        props[tok.value] = items[index].value
                    index += 1
                elif not omit:
                    args.append(tok)
            if not disabled:
                output.append(Node(name, args, props, children))
        if nested:
            raise ValueError('Unterminated KDL block')
        return output
    return block()


def atomic_write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, name = tempfile.mkstemp(dir=path.parent, prefix='.' + path.name + '.')
    try:
        with os.fdopen(fd, 'w') as handle:
            handle.write(text)
        os.replace(name, path)
    finally:
        Path(name).unlink(missing_ok=True)


def validate_values(data):
    if not isinstance(data, dict) or set(data) - set(DEFAULTS):
        raise ValueError('Unknown preference keys')
    for key, value in data.items():
        if key in RANGES:
            low, high = RANGES[key]
            if isinstance(value, bool) or not isinstance(value, (float, int)) or not math.isfinite(value) or not low <= value <= high or int(value) != value:
                raise ValueError(f'{key}: expected an integer from {low} to {high}')
        elif not isinstance(value, bool):
            raise ValueError(f'{key}: expected a boolean')
    return data


def render(data):
    """Only touched settings become overrides; preserve other user rules."""
    lines = ['// Managed by Nexus Niri preferences. Personal config is preserved.']
    if 'borderEnabled' in data or 'borderWidth' in data:
        lines += ['layout {', '    border {']
        if 'borderEnabled' in data:
            lines += ['        on' if data['borderEnabled'] else '        off']
        if 'borderWidth' in data:
            lines += [f"        width {data['borderWidth']}"]
        lines += ['    }', '}']
    window = []
    if 'opacity' in data:
        window += [f"    opacity {data['opacity'] / 100:.2f}"]
    if 'cornerRadius' in data:
        window += [f"    geometry-corner-radius {data['cornerRadius']}", '    clip-to-geometry true']
    if 'blurEnabled' in data:
        window += ['    background-effect {', f"        blur {str(data['blurEnabled']).lower()}", '    }']
    if window:
        lines += ['window-rule {', *window, '}']
    if any(key in data for key in ('blurEnabled', 'blurPasses', 'blurOffset')):
        lines += ['blur {']
        if data.get('blurEnabled'):
            lines += ['    on']
        if 'blurPasses' in data:
            lines += [f"    passes {data['blurPasses']}"]
        if 'blurOffset' in data:
            lines += [f"    offset {data['blurOffset']}"]
        lines += ['}']
    if 'animationSpeed' in data:
        lines += ['animations {', f"    slowdown {100 / data['animationSpeed']:.6f}", '}']
    # A dedicated background surface is moved into the overview by niri.
    lines += ['layer-rule {', '    match namespace="^caelestia-overview-wallpaper$"',
              '    place-within-backdrop true', '}']
    return '\n'.join(lines) + '\n'


class Preferences:
    def __init__(self):
        self.config = Path(os.environ.get('XDG_CONFIG_HOME') or Path.home() / '.config')
        self.directory = self.config / 'caelestia'
        self.root = Path(os.environ.get('NIRI_CONFIG') or self.config / 'niri/config.kdl').expanduser().resolve()
        self.kdl = self.directory / 'niri-preferences.kdl'
        self.state = self.directory / 'niri-preferences.json'
        self.user = self.directory / 'niri-user.kdl'

    def graph(self, replacements=None):
        replacements = replacements or {}
        files, visiting = {}, set()

        def visit(path):
            path = path.resolve()
            if path in visiting:
                raise ValueError(f'Cyclic niri include: {path}')
            if path in files:
                return
            if len(files) > 128:
                raise ValueError('Too many niri includes')
            visiting.add(path)
            source = replacements.get(path)
            if source is None:
                source = path.read_text()
            tree = nodes(source)
            includes = []
            files[path] = source, tree, includes
            for node in tree:
                if node.name != 'include':
                    continue
                if len(node.args) != 1:
                    raise ValueError(f'Unsupported include in {path}')
                arg = node.args[0]
                target = Path(os.path.expanduser(arg.value))
                if not target.is_absolute():
                    target = path.parent / target
                target = target.resolve()
                includes.append((arg, target))
                if target in replacements or target.exists():
                    visit(target)
                elif node.props.get('optional') != 'true':
                    raise ValueError(f'Missing niri include: {target}')
            visiting.remove(path)
        visit(self.root)
        return files

    def saved(self):
        if not self.state.exists():
            return {}
        return validate_values(json.loads(self.state.read_text()))

    def inspect(self):
        files = self.graph()
        # Stock niri defaults apply when the user's config omits these nodes.
        values = DEFAULTS | dict(borderEnabled=False, borderWidth=4, cornerRadius=0)
        blur_requested = False
        blur_off = False
        # Infer common global settings; matched app-specific rules stay separate.
        def apply(tree):
            nonlocal blur_requested, blur_off
            for node in tree:
                if node.name == 'layout':
                    for border in node.children:
                        if border.name == 'border':
                            for child in border.children:
                                if child.name in ('on', 'off'):
                                    values['borderEnabled'] = child.name == 'on'
                                if child.name == 'width' and child.args:
                                    values['borderWidth'] = float(child.args[0].value)
                if node.name == 'window-rule' and not any(n.name in ('match', 'exclude') for n in node.children):
                    for child in node.children:
                        if child.args and child.name == 'opacity':
                            values['opacity'] = round(float(child.args[0].value) * 100)
                        if child.args and child.name == 'geometry-corner-radius':
                            values['cornerRadius'] = float(child.args[0].value)
                        if child.name == 'background-effect':
                            for effect in child.children:
                                if effect.name == 'blur' and effect.args:
                                    blur_requested = effect.args[0].value == 'true'
                if node.name == 'animations':
                    for child in node.children:
                        if child.name == 'slowdown' and child.args:
                            speed = float(child.args[0].value)
                            values['animationSpeed'] = round(100 / speed) if speed else 300
                if node.name == 'blur':
                    for child in node.children:
                        if child.name in ('off', 'on'):
                            blur_off = child.name == 'off'
                        if child.name in ('passes', 'offset') and child.args:
                            values['blurPasses' if child.name == 'passes' else 'blurOffset'] = float(child.args[0].value)

        def walk(path):
            _, tree, includes = files[path]
            for node in tree:
                if node.name == 'include':
                    for arg, target in includes:
                        if arg is node.args[0] and target in files:
                            walk(target)
                else:
                    apply([node])
        walk(self.root)
        values['blurEnabled'] = blur_requested and not blur_off
        saved = self.saved()
        for key in ('overviewWallpaper', 'overviewBlur'):
            if key in saved:
                values[key] = saved[key]
        return dict(values=values, overrides=saved, configPath=str(self.root),
                    integrated=self.kdl.resolve() in files,
                    overridden=any(values[key] != value for key, value in saved.items()),
                    message='')

    def check(self, files):
        # Validate a complete snapshot on disk BEFORE changing any watched file.
        with tempfile.TemporaryDirectory(dir=self.directory, prefix='.niri-validate-') as temp:
            paths = {path: Path(temp) / f'{index}.kdl' for index, path in enumerate(files)}
            for path, (text, _, includes) in files.items():
                for arg, target in reversed(includes):
                    replacement = paths.get(target, Path(temp) / 'optional-missing.kdl')
                    text = text[:arg.start] + json.dumps(str(replacement)) + text[arg.end:]
                paths[path].write_text(text)
            result = subprocess.run(['niri', 'validate', '-c', str(paths[self.root])], text=True, capture_output=True, timeout=15)
            if result.returncode:
                raise ValueError('niri rejected settings: ' + (result.stderr or result.stdout).strip())

    def apply(self, patch, reset=False):
        validate_values(patch)
        data = {} if reset else self.saved() | patch
        files = self.graph()
        changes = {self.kdl.resolve(): render(data)}
        linked = any(target == self.kdl.resolve() for _, _, includes in files.values() for _, target in includes)
        if not linked:
            # Existing installs already include the personal override file. Add
            # one reversible include there, never modify the compositor root.
            user_linked = any(target == self.user.resolve() for _, _, includes in files.values() for _, target in includes)
            if not user_linked:
                raise ValueError('Add this top-level include to your active niri config first: include optional=true ' + json.dumps(str(self.kdl)))
            original = files.get(self.user.resolve(), ('', [], []))[0]
            changes[self.user.resolve()] = original + ('\n' if original and not original.endswith('\n') else '') + '\n// Nexus appearance overrides\ninclude optional=true ' + json.dumps(str(self.kdl)) + '\n'
        backups = {path: path.read_bytes() if path.exists() else None for path in changes}
        proposed = self.graph(changes)
        self.check(proposed)
        # Refuse to overwrite a concurrently edited config.
        for path, (text, _, _) in files.items():
            if path.read_text() != text:
                raise ValueError(f'Configuration changed while validating: {path}. Try again.')
        for path, previous in backups.items():
            current = path.read_bytes() if path.exists() else None
            if current != previous:
                raise ValueError(f'Configuration changed while validating: {path}. Try again.')
        for path, original in backups.items():
            backup = path.with_name(path.name + '.before-nexus')
            if original is not None and not backup.exists():
                backup.write_bytes(original)
        try:
            for path, text in changes.items():
                atomic_write(path, text)
            result = subprocess.run(['niri', 'msg', 'action', 'load-config-file'], text=True, capture_output=True, timeout=15)
            if result.returncode:
                raise ValueError('niri reload failed: ' + (result.stderr or result.stdout).strip())
            atomic_write(self.state, json.dumps(data, indent=2) + '\n')
        except Exception:
            for path, previous in backups.items():
                if previous is None:
                    path.unlink(missing_ok=True)
                else:
                    atomic_write(path, previous.decode())
            # Included files auto-reload; explicitly request the restored config too.
            subprocess.run(['niri', 'msg', 'action', 'load-config-file'], capture_output=True, timeout=15)
            raise
        return self.inspect() | dict(message='Preferences applied' if not reset else 'Using personal config defaults')


@contextmanager
def lock(directory):
    directory.mkdir(parents=True, exist_ok=True)
    with (directory / '.niri-preferences.lock').open('w') as handle:
        fcntl.flock(handle, fcntl.LOCK_EX)
        yield


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['read', 'apply', 'reset'])
    parser.add_argument('payload', nargs='?', default='{}')
    args = parser.parse_args()
    try:
        preferences = Preferences()
        if args.action == 'read':
            result = preferences.inspect()
        else:
            with lock(preferences.directory):
                patch = json.loads(args.payload) if args.action == 'apply' else {}
                result = preferences.apply(patch, args.action == 'reset')
        print(json.dumps(result))
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(json.dumps(dict(error=str(error))))
        sys.exit(1)


if __name__ == '__main__':
    main()
