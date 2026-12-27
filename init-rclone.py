#!/usr/bin/env python3
"""Restore runtime credentials without printing their contents."""
import base64
import os
import pathlib
import pwd
import tempfile


def set_owner(path, uid, gid):
    # Volumes may refuse chown or report another owner; access is what matters.
    status = os.stat(path)
    if (status.st_uid, status.st_gid) != (uid, gid):
        try:
            os.chown(path, uid, gid)
        except PermissionError:
            if not os.access(path, os.R_OK | os.W_OK):
                raise


def restrict(path, mode):
    if path.stat().st_mode & 0o777 != mode:
        try:
            path.chmod(mode)
        except PermissionError:
            print('WARNING: this volume does not allow restricting access to', path)


def restore(home, workspace, uid, gid, encoded):
    # Fail closed on symlinks instead of following paths on an attached volume.
    directory = workspace / '.private'
    config_dir = directory / 'rclone'
    home_config = home / '.config'
    for path in (directory, config_dir, home_config):
        if path.is_symlink():
            raise ValueError('unsafe configuration directory')
        path.mkdir(mode=0o700, exist_ok=True)
        set_owner(path, uid, gid)
        if path != home_config:
            restrict(path, 0o700)
    target = config_dir / 'rclone.conf'
    link = home_config / 'rclone'
    if target.is_symlink() or (target.exists() and not target.is_file()):
        raise ValueError('unsafe configuration file')
    if link.is_symlink():
        if link.resolve() != config_dir.resolve():
            raise ValueError('unexpected rclone symlink')
    elif link.exists():
        # Preserve a pre-existing home config; migrate explicitly rather than overwrite.
        raise ValueError('existing home rclone directory; migrate it before startup')
    if not target.exists() and encoded:
        data = base64.b64decode(encoded, validate=True)
        if not data:
            raise ValueError('empty configuration')
        fd, temporary = tempfile.mkstemp(dir=config_dir, prefix='.restore-')
        try:
            with os.fdopen(fd, 'wb') as output:
                output.write(data)
                set_owner(output.fileno(), uid, gid)
            os.replace(temporary, target)
        finally:
            if os.path.exists(temporary):
                os.unlink(temporary)
    if target.exists():
        set_owner(target, uid, gid)
        restrict(target, 0o600)
    if not link.is_symlink():
        link.symlink_to(config_dir, target_is_directory=True)


if __name__ == '__main__':
    try:
        user = pwd.getpwnam('studio')
        restore(pathlib.Path(user.pw_dir), pathlib.Path('/workspace'),
                user.pw_uid, user.pw_gid, os.environ.get('RCLONE_CONF_B64', ''))
    except OSError as error:
        # Path and errno only; neither can contain the credentials.
        raise SystemExit(f'rclone setup failed: {error.strerror}: {error.filename}')
    except Exception as error:
        # Exceptions from parsers can contain input: print only their type.
        raise SystemExit(f'rclone setup failed: {type(error).__name__}; '
                         'check RCLONE_CONF_B64 and existing rclone settings')
