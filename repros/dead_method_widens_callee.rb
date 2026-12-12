# Spinel gap: a method that is never called still widens the methods it calls.
# `unused` has no caller, so `n` has no type; `n + 1` is then untyped, and
# passing it to `sq` widens sq's parameter and return to untyped (boxed poly
# slow path), so the live call `sq(3)` pays for dead code. Passing `n` itself
# (`sq(n)`) does not trigger it; deriving a value from it does.
#
#   spinel dead_method_widens_callee.rb -c -o /tmp/d.c
#   grep 'sp_sq(' /tmp/d.c   # -> sp_RbVal sp_sq(sp_RbVal lv_x)   (sp_int without `unused`)
#
# Seen at matz/spinel ed262c00 (2026-12-09, RubyOS's pin). Not with the build of
# 2ee6ba09 (2026-10-07) in /root/workspace/spinel, so it looks like a regression.
# In RUBY//SCENE: `-D WEB` pruned the only call of `bench` but not its
# definition, and the page's wasm grew from 142 KB to 255 KB gzip with every
# effect on the poly path. Workaround: wrap the whole def in the pruned branch.
def sq(x)
  x * x
end

def unused(n)
  y = n + 1
  sq(y)
end

puts sq(3)
