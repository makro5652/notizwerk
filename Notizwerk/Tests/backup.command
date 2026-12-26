#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p ../../work
swiftc -swift-version 5 -parse-as-library -module-cache-path ../../work/notizcache Sources/Notizwerk/{Model,Tree,School,SyncModel,BookSync,CourseModel,CourseSync,CourseTasks,LibraryWriter,Formula,Brushes,BrushTexture,Laser,Canvas,Mac,Import,Render,Lesson,Extras,Transform,Study,Drawing,Media,Content,Polygons,Editing,Inline,Helpers,Heading,TextBlock,Stickers,Crop,Handwriting,Speech,Backup,Storage}.swift Tests/BackupTest.swift -o ../../work/BackupTest
../../work/BackupTest
