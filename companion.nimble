# Package
version       = "0.1.0"
author        = "Thomas Valbret"
description   = "Companion agent: communication analysis, hypotheses, drafts — consumes NimAgentLibrary"
license       = "Proprietary"
srcDir        = "src"
binDir        = "build"

# Dependencies
requires "nim >= 2.4.0"
# Pin: see SOURCE_REVISION (NimAgentLibrary 5ac86c1a215ccf2a3c3332ca6873d15dc2f903e5)
requires "nimagent >= 0.3.0"

task test, "Run Companion unit and pipeline tests":
  exec "nim c -r --hints:off -d:release --path:src tests/test_companion.nim"
  exec "nim c -r --hints:off -d:release --path:src tests/test_pipeline.nim"
  exec "nim c -r --hints:off -d:release --path:src tests/test_personal.nim"

task fixture, "Run fictional entry → hypotheses → options/draft fixture":
  exec "nim c -r --hints:off -d:release --path:src examples/run_fixture.nim"

task demo, "Run companion demo (offline)":
  exec "nim c -r --hints:off -d:release --path:src examples/companion_demo.nim"

task agent, "Build offline Companion agent (SDK consumer)":
  exec "nim c -r --hints:off -d:release --path:src examples/companion_agent.nim"
