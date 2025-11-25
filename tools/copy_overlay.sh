#!/bin/bash

echo "copy overlay script"

if [ -d "overlay" ]
then
    scp -r overlay/* root@10.41.1.1:/
else
    echo "overlay doesn't exist, exit"
fi