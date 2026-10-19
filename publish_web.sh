#!/bin/sh

cd server || exit
nest build
cp ../server/dist ../build
cd ../client || exit
flutter build web -t ./lib/main.dart --output-dir=../server/dist/static