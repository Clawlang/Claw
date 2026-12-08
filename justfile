build target='native' optimize="Debug":
  @[ -d bin/ ] || mkdir bin/
  @cp zig-out/bin/claw.exe bin/
  @cp -r std/ bin/
  @cp LICENSE bin/
  zig build -Dtarget={{target}} -Doptimize={{optimize}}

test *args='': build
  ./zig-out/bin/claw.exe {{args}}

# you might need to use git reset
# before running this task
update-std:
  git subtree pull --prefix="std/" std main --squash