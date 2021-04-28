#!/bin/sh

echo "Building..."
make
if [ -f falcon-swr-client ]; then
    sudo cp falcon-swr-client bridge-docs.tgz /client-source
    sudo chown node:node /client-source/falcon-swr-client
else
    echo "Build failed"
fi
