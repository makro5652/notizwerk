#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p ../../work
swiftc -module-cache-path ../../work/notizcache Sources/Notizwerk/{Model,Tree,School,SyncModel,BookSync,CourseModel,CourseSync,CourseTasks,LibraryWriter,Formula,Brushes,BrushTexture,Laser,Canvas,Mac,Import,Render,Lesson,Extras,Transform,Study,Drawing,Media,Content,Polygons,Editing,Inline,Helpers,Heading,TextBlock,Backup,Stickers,Crop,Handwriting,Speech}.swift Tests/TreeTest.swift -o ../../work/TreeTest
../../work/TreeTest
