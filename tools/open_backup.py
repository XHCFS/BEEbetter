# opens a BEEbetter backup without the app
#   python3 tools/open_backup.py backup.beebackup out.zip    a file saved with a password
#   python3 tools/open_backup.py folder out                  a copy of the folder on your own server
import getpass
import hashlib
import hmac
import pathlib
import struct
import sys
import unicodedata

from cryptography.exceptions import InvalidTag
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

PIECE = 65536 + 16
source, target = map(pathlib.Path, sys.argv[1:3])
password = unicodedata.normalize('NFKC', getpass.getpass('Password: ')).encode()
keys = {}


def pieces(path):
    with open(path, 'rb') as f:
        head = f.read(60)
        mark, salt, rounds, check, own = head[:8], head[8:24], head[24:28], head[28:44], head[44:]
        if mark != b'BEEBAK1\n':
            sys.exit(f'{path} has no password, or is no BEEbetter backup.')
        if (salt, rounds) not in keys:
            keys[salt, rounds] = hashlib.pbkdf2_hmac('sha256', password, salt, struct.unpack('>I', rounds)[0])
        main = keys[salt, rounds]
        if not hmac.compare_digest(hmac.digest(main, b'check', 'sha256')[:16], check):
            sys.exit('That is not the password of this backup.')
        seal = AESGCM(hmac.digest(main, b'seal' + own, 'sha256'))
        number, piece = 0, f.read(PIECE)
        while True:
            after = f.read(PIECE)
            yield seal.decrypt(struct.pack('>QxxxB', number, not after), piece, head)
            if not after:
                return
            number, piece = number + 1, after


def unseal(path, to):
    with open(to, 'xb') as out:
        out.writelines(pieces(path))


if source.is_dir():
    try:
        names = b''.join(pieces(source / 'beebetter.list'))
    except (OSError, InvalidTag, SystemExit, struct.error):
        # the app may have been cut off while it sent the list, and this one is sent first
        names = b''.join(pieces(source / 'beebetter.list.new'))
    for line in names.decode().split('\n')[1:-1]:
        name, _, _, place = line.split(' ', 3)
        to = target / place
        if not to.resolve().is_relative_to(target.resolve()):
            sys.exit(f'{place} points outside the folder.')
        to.parent.mkdir(parents=True, exist_ok=True)
        unseal(source / name, to)
else:
    unseal(source, target)
