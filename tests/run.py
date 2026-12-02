HERE = __import__("os").path.dirname(__import__("os").path.abspath(__file__))
import sys, os, re
from lupa import LuaRuntime
addon = sys.argv[1]
toc = open(os.path.join(addon, "StealthCombatUI_Forever.toc"), encoding="utf-8").read()
files = [l.strip() for l in toc.splitlines() if l.strip().endswith(".lua")]
lua = LuaRuntime(unpack_returned_tuples=True)
compile_ = lua.eval('function(s, n) local f, e = load(s, n); return f ~= nil, e end')
srcs = {}
for f in files:
    s = open(os.path.join(addon, f), encoding="utf-8").read()
    ok, err = compile_(s, f)
    print("compile", f, "OK" if ok else err)
    if not ok: sys.exit(1)
    srcs[f] = s
mocks = open(os.path.join(HERE, "mocks.lua")).read()
klass = sys.argv[2] if len(sys.argv) > 2 else "ROGUE"
mocks = 'MOCK_CLASS = "%s"\n' % klass + mocks
tests = open(os.path.join(HERE, "tests.lua" if klass == "ROGUE" else "tests_class.lua")).read()
load_files = lua.eval('''function(names, srcs, mocks, tests)
  local env = assert(load(mocks, "mocks"))()
  local ns = {}
  for i = 1, #names do
    local n = names[i]
    local chunk = assert(load(srcs[n], n))
    chunk("StealthCombatUI", ns)
  end
  return assert(load(tests, "tests"))(ns)
end''')
names = lua.table(*files)
st = lua.table_from(srcs)
print(load_files(names, st, mocks, tests))
