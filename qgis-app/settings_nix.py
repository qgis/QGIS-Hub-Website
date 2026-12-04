"""Settings for the Nix development environment.

settings_docker.py already reads the database connection and the paths from the
environment, which the dev shell exports. This module only owns the database
role and tells db-restore where to look, then lets settings_local.py win.
"""

import getpass
import os

from settings_docker import *  # noqa: F401,F403
from settings_docker import DATABASES, SITE_ROOT, apply_local_settings_override

# initdb makes whoever created the cluster its only role, so connect as them.
DATABASES["default"]["USER"] = os.environ.get("DB_USER") or getpass.getuser()

# Where db-restore looks for latest-gis.dmp. Point it at a copy of the live
# backups in settings_local.py.
QGISHUB_BACKUP_DIR = os.path.join(os.path.dirname(SITE_ROOT), "backups")

# Applied again so settings_local.py keeps the last word over the lines above.
apply_local_settings_override(globals())
