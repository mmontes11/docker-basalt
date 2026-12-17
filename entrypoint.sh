#!/bin/bash
# Runs the mounted init script — /config/init.sh, when the /config mount carries
# one — and then serves the config from the same mount. The init script is where
# the model packs get downloaded, with the image's hf CLI; see the Dockerfile's
# mount notes. Arguments given after the image name follow through to
# `basalt serve`, e.g. --api-key KEY.
set -e

if [ -f /config/init.sh ]; then
    bash /config/init.sh
fi

exec basalt serve --config /config/basalt_config.json --host 0.0.0.0 "$@"